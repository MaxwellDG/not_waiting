import 'dart:async';
import 'dart:convert';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/error_snackbar.dart';

class LiveCallScreen extends StatefulWidget {
  final String sessionKey;
  final String phoneNumber;      // Number that was called (for display)
  final String monitorPhone;     // User's own phone to call on Take Over

  const LiveCallScreen({
    super.key,
    required this.sessionKey,
    required this.phoneNumber,
    required this.monitorPhone,
  });

  @override
  State<LiveCallScreen> createState() => _LiveCallScreenState();
}

class _LiveCallScreenState extends State<LiveCallScreen> {
  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  final AudioPlayer _player = AudioPlayer();

  // ── State ──────────────────────────────────────────────────────────────────
  final List<_ChatEntry> _entries = [];
  bool _takenOver = false;
  bool _callEnded = false;
  bool _takingOver = false;
  bool _connected = false;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    final url = ApiService.monitorWsUrl(widget.sessionKey);
    _channel = WebSocketChannel.connect(Uri.parse(url));
    setState(() => _connected = true);

    _sub = _channel!.stream.listen(
      (raw) {
        final event = jsonDecode(raw as String) as Map<String, dynamic>;
        _handleEvent(event);
      },
      onError: (_) => setState(() => _connected = false),
      onDone: () => setState(() => _connected = false),
    );
  }

  void _handleEvent(Map<String, dynamic> event) {
    final type = event['type'] as String?;
    switch (type) {
      case 'transcript':
        final text = event['text'] as String? ?? '';
        if (text.trim().isEmpty) return;
        setState(() {
          _entries.add(_ChatEntry(speaker: Speaker.recipient, text: text));
        });

      case 'ai_speak':
        final text = event['text'] as String? ?? '';
        final urls = (event['urls'] as List<dynamic>?)
                ?.map((u) => u as String)
                .toList() ??
            [];
        if (text.trim().isNotEmpty) {
          setState(() {
            _entries.add(_ChatEntry(speaker: Speaker.ai, text: text));
          });
        }
        // Play the first URL (they're sequential segments; playing first is
        // enough to hear the AI's voice — full sequential playback is v2).
        if (urls.isNotEmpty) {
          _player.play(UrlSource(urls.first));
        }

      case 'call_ended':
        setState(() => _callEnded = true);

      case 'taken_over':
        setState(() => _takenOver = true);
    }
  }

  Future<void> _handleTakeOver() async {
    if (widget.monitorPhone.isEmpty) {
      showErrorSnackBar(context, 'No monitor phone number set. Go back and add it in settings.');
      return;
    }

    setState(() => _takingOver = true);
    try {
      await ApiService.takeOver(
        sessionKey: widget.sessionKey,
        phoneNumber: widget.monitorPhone,
      );
      // Twilio will now call the user's phone — the UI updates via the
      // "taken_over" event from the monitor WebSocket.
    } catch (e) {
      if (!mounted) return;
      showErrorSnackBar(context, 'Could not take over: $e');
    } finally {
      if (mounted) setState(() => _takingOver = false);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _channel?.sink.close();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Live call', style: TextStyle(fontWeight: FontWeight.w700)),
            Text(
              widget.phoneNumber,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withOpacity(0.5),
              ),
            ),
          ],
        ),
        actions: [
          // Connection indicator
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: _StatusDot(
              connected: _connected,
              takenOver: _takenOver,
              callEnded: _callEnded,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Transcript feed ───────────────────────────────────────────────
          Expanded(
            child: _entries.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Waiting for the call to connect…',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface.withOpacity(0.45),
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    itemCount: _entries.length,
                    itemBuilder: (_, i) => _BubbleRow(entry: _entries[i]),
                  ),
          ),

          // ── Status banner (taken over / ended) ───────────────────────────
          if (_takenOver || _callEnded)
            _StatusBanner(takenOver: _takenOver, callEnded: _callEnded),

          // ── Take Over button ──────────────────────────────────────────────
          if (!_takenOver && !_callEnded)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.red.shade600,
                      minimumSize: const Size(double.infinity, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _takingOver ? null : _handleTakeOver,
                    icon: _takingOver
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.person_rounded, size: 20),
                    label: Text(
                      _takingOver ? 'Connecting your phone…' : 'Take over call',
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Data model ────────────────────────────────────────────────────────────────

enum Speaker { ai, recipient }

class _ChatEntry {
  final Speaker speaker;
  final String text;
  const _ChatEntry({required this.speaker, required this.text});
}

// ── Sub-widgets ───────────────────────────────────────────────────────────────

class _BubbleRow extends StatelessWidget {
  final _ChatEntry entry;
  const _BubbleRow({super.key, required this.entry});

  @override
  Widget build(BuildContext context) {
    final isAi = entry.speaker == Speaker.ai;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment:
            isAi ? MainAxisAlignment.flexStart : MainAxisAlignment.flexEnd,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (isAi) ...[
            CircleAvatar(
              radius: 14,
              backgroundColor: AppTheme.primaryColor.withOpacity(0.15),
              child: Icon(Icons.smart_toy_rounded,
                  size: 14, color: AppTheme.primaryColor),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isAi
                    ? AppTheme.primaryColor.withOpacity(0.1)
                    : theme.colorScheme.surfaceVariant,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isAi ? 4 : 16),
                  bottomRight: Radius.circular(isAi ? 16 : 4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isAi ? 'AI' : 'Them',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isAi
                          ? AppTheme.primaryColor
                          : theme.colorScheme.onSurface.withOpacity(0.5),
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(entry.text,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(height: 1.4)),
                ],
              ),
            ),
          ),
          if (!isAi) ...[
            const SizedBox(width: 8),
            CircleAvatar(
              radius: 14,
              backgroundColor: theme.colorScheme.surfaceVariant,
              child: Icon(Icons.person_rounded,
                  size: 14,
                  color: theme.colorScheme.onSurface.withOpacity(0.5)),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  final bool connected;
  final bool takenOver;
  final bool callEnded;
  const _StatusDot(
      {required this.connected,
      required this.takenOver,
      required this.callEnded});

  @override
  Widget build(BuildContext context) {
    Color color;
    String label;
    if (callEnded) {
      color = Colors.grey;
      label = 'Ended';
    } else if (takenOver) {
      color = Colors.orange;
      label = 'You';
    } else if (connected) {
      color = AppTheme.accentGreen;
      label = 'Live';
    } else {
      color = Colors.red;
      label = 'Disconnected';
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color)),
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final bool takenOver;
  final bool callEnded;
  const _StatusBanner({required this.takenOver, required this.callEnded});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isOver = callEnded;
    final bg = isOver
        ? theme.colorScheme.surfaceVariant
        : Colors.orange.withOpacity(0.12);
    final icon = isOver ? Icons.call_end_rounded : Icons.person_rounded;
    final iconColor = isOver ? Colors.grey : Colors.orange;
    final text = isOver
        ? 'Call ended'
        : 'You have taken over. Talk directly on your phone.';

    return Container(
      width: double.infinity,
      color: bg,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          Icon(icon, size: 18, color: iconColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }
}
