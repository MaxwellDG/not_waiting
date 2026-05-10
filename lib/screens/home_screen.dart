import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../models/call_config.dart';
import '../models/saved_task.dart';
import '../services/storage_service.dart';
import '../services/voice_storage_service.dart';
import '../services/api_service.dart';
import '../widgets/error_snackbar.dart';
import '../widgets/info_field_editor.dart';
import '../theme/app_theme.dart';
import 'saved_tasks_screen.dart';
import 'voices_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _phoneController = TextEditingController();
  final _taskController = TextEditingController();
  final _scrollController = ScrollController();
  final _formKey = GlobalKey<FormState>();
  final _uuid = const Uuid();

  @override
  void dispose() {
    _phoneController.dispose();
    _taskController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // Called when a saved task is loaded — sync text controllers to model
  void _syncControllers() {
    final config = context.read<CallConfig>();
    _phoneController.text = config.phoneNumber;
    _taskController.text = config.taskInstructions;
  }

  Future<void> _handleStartCall() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final config = context.read<CallConfig>();
    if (!config.isValid) return;

    // Get active voice's ElevenLabs voice ID (if any)
    final voiceService = context.read<VoiceStorageService>();
    final activeVoice = voiceService.selectedProfile;
    final voiceId = activeVoice?.elevenLabsVoiceId;

    config.setLoading(true);

    try {
      await ApiService.initiateCall(
        phoneNumber: config.phoneNumber,
        task: config.taskInstructions,
        info: {
          for (final f in config.infoFields)
            if (f.key.isNotEmpty && f.value.isNotEmpty) f.key: f.value,
        },
        voiceId: voiceId,
      );

      if (!mounted) return;
      config.setLoading(false);
      _showCallInitiatedSheet();
    } catch (e) {
      if (!mounted) return;
      config.setLoading(false);
      showErrorSnackBar(context, 'Failed to start call: $e');
    }
  }

  Future<void> _handleSave() async {
    final config = context.read<CallConfig>();
    final storage = context.read<StorageService>();

    // If a saved task is loaded, offer to update it or save as new
    if (config.hasLoadedTask) {
      await _showSaveOptions(config, storage);
    } else {
      await _saveAsNew(config, storage);
    }
  }

  Future<void> _showSaveOptions(CallConfig config, StorageService storage) async {
    final action = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Save task'),
        content: Text(
          'You opened "${config.loadedTaskName}". Would you like to update it or save as a new task?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'new'),
            child: const Text('Save as new'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'update'),
            child: const Text('Update'),
          ),
        ],
      ),
    );

    if (action == null) return;
    if (action == 'update') {
      await _updateExisting(config, storage);
    } else {
      await _saveAsNew(config, storage);
    }
  }

  Future<void> _updateExisting(CallConfig config, StorageService storage) async {
    final task = SavedTask(
      id: config.loadedTaskId!,
      name: config.loadedTaskName!,
      phoneNumber: config.phoneNumber,
      taskInstructions: config.taskInstructions,
      infoFields: config.infoFields.toList(),
      createdAt: DateTime.now(),
    );

    await storage.save(task);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('"${task.name}" updated'),
        behavior: SnackBarBehavior.floating,
        width: 280,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _saveAsNew(CallConfig config, StorageService storage) async {
    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Save as new task'),
        content: TextField(
          controller: nameController,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g. Change United flight',
          ),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, nameController.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (name == null || name.trim().isEmpty) return;

    final task = SavedTask(
      id: _uuid.v4(),
      name: name.trim(),
      phoneNumber: config.phoneNumber,
      taskInstructions: config.taskInstructions,
      infoFields: config.infoFields.toList(),
      createdAt: DateTime.now(),
    );

    await storage.save(task);

    // Track this new task as the currently loaded one
    config.loadFromSavedTask(task);
    _syncControllers();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('"${task.name}" saved'),
        behavior: SnackBarBehavior.floating,
        width: 280,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _openSavedTasks() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: context.read<CallConfig>()),
            ChangeNotifierProvider.value(value: context.read<StorageService>()),
          ],
          child: const SavedTasksScreen(),
        ),
      ),
    ).then((_) => _syncControllers());
  }

  void _openVoices() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: context.read<VoiceStorageService>(),
          child: const VoicesScreen(),
        ),
      ),
    );
  }

  void _showCallInitiatedSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _CallInitiatedSheet(
        phoneNumber: context.read<CallConfig>().phoneNumber,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          controller: _scrollController,
          slivers: [
            SliverAppBar(
              floating: true,
              backgroundColor: theme.scaffoldBackgroundColor,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              title: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.phone_forwarded_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Not Waiting',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.graphic_eq_rounded, size: 22),
                  onPressed: _openVoices,
                  tooltip: 'Voices',
                ),
                IconButton(
                  icon: const Icon(Icons.bookmark_outline_rounded, size: 22),
                  onPressed: _openSavedTasks,
                  tooltip: 'Saved tasks',
                ),
                const SizedBox(width: 4),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Hero text
                        Text(
                          'Make the call for you.',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.5,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Enter a number, describe your goal, and Claude handles it.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface.withOpacity(0.5),
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 28),

                        // ── Phone Number Card ──
                        _SectionCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _SectionLabel(
                                icon: Icons.phone_rounded,
                                label: 'Phone number',
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _phoneController,
                                onChanged:
                                    context.read<CallConfig>().setPhoneNumber,
                                keyboardType: TextInputType.phone,
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'[\d\s\+\-\(\)]'),
                                  ),
                                ],
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  fontWeight: FontWeight.w500,
                                  fontSize: 18,
                                  letterSpacing: 0.5,
                                ),
                                decoration: const InputDecoration(
                                  hintText: '+1 (555) 000-0000',
                                  prefixIcon: Icon(
                                    Icons.dialpad_rounded,
                                    size: 20,
                                  ),
                                ),
                                validator: (v) {
                                  if (v == null || v.trim().length < 10) {
                                    return 'Please enter a valid phone number';
                                  }
                                  return null;
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // ── Task Instructions Card ──
                        _SectionCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _SectionLabel(
                                icon: Icons.assignment_outlined,
                                label: 'Task instructions',
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _taskController,
                                onChanged: context
                                    .read<CallConfig>()
                                    .setTaskInstructions,
                                minLines: 4,
                                maxLines: 8,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  height: 1.6,
                                ),
                                decoration: const InputDecoration(
                                  hintText:
                                      'Describe what you need done. e.g.\n"Change my flight on March 15th from LAX to JFK to a 6pm departure. My confirmation number is in the fields below."',
                                  alignLabelWithHint: true,
                                ),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty) {
                                    return 'Please describe the task';
                                  }
                                  return null;
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // ── Info Fields Card ──
                        _SectionCard(
                          child: const InfoFieldEditor(),
                        ),
                        const SizedBox(height: 28),

                        // ── Action Buttons ──
                        Consumer<CallConfig>(
                          builder: (context, config, _) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Start Call
                                AnimatedOpacity(
                                  opacity: config.isValid ? 1.0 : 0.5,
                                  duration: const Duration(milliseconds: 200),
                                  child: ElevatedButton.icon(
                                    onPressed: config.isLoading
                                        ? null
                                        : _handleStartCall,
                                    icon: config.isLoading
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.phone_in_talk_rounded,
                                            size: 20,
                                          ),
                                    label: Text(
                                      config.isLoading
                                          ? 'Initiating call...'
                                          : 'Start call',
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                // Save Task
                                OutlinedButton.icon(
                                  onPressed: _handleSave,
                                  icon: const Icon(
                                    Icons.bookmark_outline_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Save task'),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(double.infinity, 48),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    side: BorderSide(
                                      color: theme.colorScheme.onSurface
                                          .withOpacity(0.2),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),

                        const SizedBox(height: 12),

                        // Disclaimer
                        Center(
                          child: Text(
                            'Claude will speak on your behalf using your voice.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface.withOpacity(0.35),
                              fontSize: 11,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Helper widgets ──────────────────────────────────────────

class _SectionCard extends StatelessWidget {
  final Widget child;
  const _SectionCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: child,
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final IconData icon;
  final String label;
  const _SectionLabel({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(
          icon,
          size: 15,
          color: AppTheme.primaryColor.withOpacity(0.8),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: AppTheme.primaryColor.withOpacity(0.8),
            letterSpacing: 0.2,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _CallInitiatedSheet extends StatelessWidget {
  final String phoneNumber;
  const _CallInitiatedSheet({required this.phoneNumber});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppTheme.accentGreen.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.phone_in_talk_rounded,
              color: AppTheme.accentGreen,
              size: 26,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Call initiated',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Claude is calling $phoneNumber',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withOpacity(0.55),
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}
