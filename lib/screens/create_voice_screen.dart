import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';
import '../models/voice_profile.dart';
import '../services/voice_storage_service.dart';
import '../services/secure_local_store.dart';
import '../services/api_service.dart';
import '../widgets/error_snackbar.dart';
import '../theme/app_theme.dart';

class CreateVoiceScreen extends StatefulWidget {
  const CreateVoiceScreen({super.key});

  @override
  State<CreateVoiceScreen> createState() => _CreateVoiceScreenState();
}

class _CreateVoiceScreenState extends State<CreateVoiceScreen> {
  final _nameController = TextEditingController();
  final _uuid = const Uuid();
  final _recorder = AudioRecorder();

  final List<AudioClip> _clips = [];
  bool _isRecording = false;
  String? _currentRecordingPath;
  bool _isSaving = false;
  String _saveStatus = 'Cloning voice...';

  @override
  void dispose() {
    _nameController.dispose();
    _recorder.dispose();
    super.dispose();
  }

  // ── Upload ───────────────────────────────────────────────

  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      allowMultiple: true,
    );
    if (result == null || result.files.isEmpty) return;

    setState(() {
      for (final file in result.files) {
        if (file.path != null) {
          _clips.add(AudioClip(
            path: file.path!,
            fileName: file.name,
            source: 'upload',
          ));
        }
      }
    });
  }

  // ── Record ───────────────────────────────────────────────

  Future<void> _startRecording() async {
    final hasPermission = await _recorder.hasPermission();
    if (!hasPermission) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Microphone permission denied')),
      );
      return;
    }

    final dir = await getApplicationDocumentsDirectory();
    final fileName = 'recording_${_uuid.v4()}.m4a';
    final path = p.join(dir.path, 'not_waiting_voices', fileName);
    await Directory(p.dirname(path)).create(recursive: true);

    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: path,
    );

    setState(() {
      _isRecording = true;
      _currentRecordingPath = path;
    });
  }

  Future<void> _stopRecording() async {
    final path = await _recorder.stop();
    if (path == null) return;

    final fileName = p.basename(path);
    setState(() {
      _isRecording = false;
      _currentRecordingPath = null;
      _clips.add(AudioClip(
        path: path,
        fileName: fileName,
        source: 'recording',
      ));
    });
  }

  void _removeClip(int index) {
    setState(() => _clips.removeAt(index));
  }

  // ── Save ─────────────────────────────────────────────────

  Future<void> _handleSave() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a name for this voice')),
      );
      return;
    }
    if (_clips.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Add at least one audio clip before saving')),
      );
      return;
    }

    setState(() {
      _isSaving = true;
      _saveStatus = 'Cloning voice…';
    });

    String? elevenLabsVoiceId;
    try {
      elevenLabsVoiceId = await ApiService.cloneVoice(
        name: name,
        audioPaths: _clips.map((c) => c.path).toList(),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      showErrorSnackBar(context, 'Voice cloning failed: $e');
      return;
    }

    setState(() => _saveStatus = 'Saving…');

    final profile = VoiceProfile(
      id: _uuid.v4(),
      name: name,
      clips: List.of(_clips),
      createdAt: DateTime.now(),
      elevenLabsVoiceId: elevenLabsVoiceId,
    );

    final voiceStorage = context.read<VoiceStorageService>();
    try {
      await voiceStorage.save(profile);
    } on SecureStorageException catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      showErrorSnackBar(context, e.message);
      return;
    }

    if (!mounted) return;
    setState(() => _isSaving = false);
    Navigator.pop(context);
  }

  // ── UI ───────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create a voice'),
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
          children: [
            // Explainer
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withOpacity(0.06),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 16,
                      color: AppTheme.primaryColor.withOpacity(0.7)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Upload or record at least 1 minute of clear speech for the best voice clone quality.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.primaryColor.withOpacity(0.8),
                        height: 1.5,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // ── Name ──
            _SectionHeader(label: 'Voice name'),
            const SizedBox(height: 10),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                hintText: 'e.g. My voice',
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 28),

            // ── Upload files ──
            _SectionHeader(
              label: 'Upload files',
              trailing: Text(
                'MP3, WAV, M4A, FLAC',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.35),
                  fontSize: 11,
                ),
              ),
            ),
            const SizedBox(height: 10),
            _UploadDropzone(onTap: _pickFiles),
            const SizedBox(height: 28),

            // ── Record a clip ──
            _SectionHeader(label: 'Record a clip'),
            const SizedBox(height: 10),
            _RecordPanel(
              isRecording: _isRecording,
              onStart: _startRecording,
              onStop: _stopRecording,
            ),
            const SizedBox(height: 28),

            // ── Clips list ──
            if (_clips.isNotEmpty) ...[
              _SectionHeader(
                label: 'Added clips',
                trailing: Text(
                  '${_clips.length} clip${_clips.length == 1 ? '' : 's'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withOpacity(0.4),
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                child: Column(
                  children: List.generate(_clips.length, (i) {
                    final clip = _clips[i];
                    return Column(
                      children: [
                        _ClipRow(
                          clip: clip,
                          onRemove: () => _removeClip(i),
                        ),
                        if (i < _clips.length - 1)
                          Divider(
                            height: 1,
                            indent: 16,
                            endIndent: 16,
                            color: theme.colorScheme.outlineVariant
                                .withOpacity(0.4),
                          ),
                      ],
                    );
                  }),
                ),
              ),
              const SizedBox(height: 28),
            ],

            // ── Save button ──
            ElevatedButton.icon(
              onPressed: _isSaving ? null : _handleSave,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check_rounded, size: 20),
              label: Text(_isSaving ? _saveStatus : 'Save voice'),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Sub-widgets ─────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String label;
  final Widget? trailing;
  const _SectionHeader({required this.label, this.trailing});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _UploadDropzone extends StatelessWidget {
  final VoidCallback onTap;
  const _UploadDropzone({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 28),
          decoration: BoxDecoration(
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withOpacity(0.6),
              width: 1.5,
              strokeAlign: BorderSide.strokeAlignInside,
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Icon(
                Icons.upload_file_rounded,
                size: 32,
                color: theme.colorScheme.onSurface.withOpacity(0.3),
              ),
              const SizedBox(height: 10),
              Text(
                'Click to browse audio files',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface.withOpacity(0.55),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'MP3, WAV, M4A, FLAC supported',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.3),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordPanel extends StatelessWidget {
  final bool isRecording;
  final VoidCallback onStart;
  final VoidCallback onStop;

  const _RecordPanel({
    required this.isRecording,
    required this.onStart,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Waveform placeholder / recording indicator
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              height: 56,
              decoration: BoxDecoration(
                color: isRecording
                    ? Colors.red.withOpacity(0.07)
                    : theme.colorScheme.onSurface.withOpacity(0.04),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: isRecording
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Recording...',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: Colors.red,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      )
                    : Icon(
                        Icons.graphic_eq_rounded,
                        size: 28,
                        color: theme.colorScheme.onSurface.withOpacity(0.18),
                      ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: isRecording
                        ? OutlinedButton.icon(
                            key: const ValueKey('stop'),
                            onPressed: onStop,
                            icon: const Icon(Icons.stop_rounded,
                                size: 18, color: Colors.red),
                            label: const Text('Stop recording',
                                style: TextStyle(color: Colors.red)),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(double.infinity, 46),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                              side: const BorderSide(color: Colors.red),
                            ),
                          )
                        : OutlinedButton.icon(
                            key: const ValueKey('start'),
                            onPressed: onStart,
                            icon: const Icon(Icons.mic_rounded, size: 18),
                            label: const Text('Start recording'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(double.infinity, 46),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Speak naturally — read aloud, tell a story, or have a conversation.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withOpacity(0.35),
                fontSize: 11,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClipRow extends StatelessWidget {
  final AudioClip clip;
  final VoidCallback onRemove;
  const _ClipRow({required this.clip, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isRecording = clip.source == 'recording';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: isRecording
                  ? Colors.red.withOpacity(0.08)
                  : AppTheme.primaryColor.withOpacity(0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              isRecording ? Icons.mic_rounded : Icons.audio_file_rounded,
              size: 16,
              color: isRecording
                  ? Colors.red.withOpacity(0.7)
                  : AppTheme.primaryColor.withOpacity(0.7),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  clip.fileName,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                    fontSize: 13,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  isRecording ? 'Recorded clip' : 'Uploaded file',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withOpacity(0.4),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: theme.colorScheme.onSurface.withOpacity(0.35),
            ),
            onPressed: onRemove,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
        ],
      ),
    );
  }
}
