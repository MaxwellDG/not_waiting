import 'dart:async';

import 'package:flutter/material.dart';

import '../models/agent_voice.dart';
import '../services/agent_selection_store.dart';
import '../services/sample_player.dart';
import 'test_call_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/error_snackbar.dart';
import '../widgets/typewriter_text.dart';

/// First-launch screen: "Welcome" / "Pick an agent:" with a card per default
/// ElevenLabs voice and a play button for a very short sample.
///
/// Entrance animation: "Welcome" types out, then "Pick an agent:", then the
/// agent cards fade/slide in one after another. With reduced motion
/// (MediaQuery.disableAnimations) everything is shown immediately.
///
/// The selection is kept in memory only for now; nothing is written to
/// secure storage (that would change what the launch check sees).
class WelcomeScreen extends StatefulWidget {
  final SamplePlayer Function() playerFactory;
  final AgentSelectionStore agentStore;

  const WelcomeScreen({
    super.key,
    this.playerFactory = AudioplayersSamplePlayer.new,
    this.agentStore = const AgentSelectionStore(),
  });

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

// Entrance timeline (milliseconds from the start of the animation).
const String _welcomeText = 'Welcome';
const String _pickText = 'Pick an agent:';
const int _charMs = kTypewriterCharMs;
const int _startDelayMs = kTypewriterStartDelayMs;
const int _betweenHeadingsMs = 350; // pause between the two headings
const int _beforeCardsMs = 250; // pause after the second heading
const int _cardStaggerMs = 120; // between consecutive card starts
const int _cardAnimMs = kEntranceAnimMs;
const int _cursorBlinkMs = kCursorBlinkMs;

const int _welcomeStartMs = _startDelayMs;
const int _welcomeEndMs = _welcomeStartMs + _welcomeText.length * _charMs;
const int _pickStartMs = _welcomeEndMs + _betweenHeadingsMs;
const int _pickEndMs = _pickStartMs + _pickText.length * _charMs;
const int _cardsStartMs = _pickEndMs + _beforeCardsMs;

int _cardsEndMs(int count) =>
    _cardsStartMs + (count - 1) * _cardStaggerMs + _cardAnimMs;

class _WelcomeScreenState extends State<WelcomeScreen>
    with TickerProviderStateMixin {
  late final SamplePlayer _player;
  StreamSubscription<void>? _completeSub;

  late final AnimationController _intro;
  late final AnimationController _cursor;
  bool _introConfigured = false;
  bool _reduceMotion = false;

  /// Voice whose sample is currently playing, if any.
  String? _playingId;

  /// Voice the user tapped, if any.
  String? _selectedId;

  int get _totalMs => _cardsEndMs(kAgentVoices.length);

  /// Milliseconds elapsed on the intro timeline.
  double get _elapsedMs =>
      _reduceMotion ? _totalMs.toDouble() : _intro.value * _totalMs;

  @override
  void initState() {
    super.initState();
    _player = widget.playerFactory();
    _completeSub = _player.onComplete.listen((_) {
      if (mounted) setState(() => _playingId = null);
    });
    _intro = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _totalMs),
    )..addStatusListener((status) {
        // Typing is done: stop the blinking cursor.
        if (status == AnimationStatus.completed) _cursor.stop();
      });
    _cursor = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _cursorBlinkMs),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (_introConfigured && reduce == _reduceMotion) return;
    _introConfigured = true;
    _reduceMotion = reduce;
    if (reduce) {
      _intro.stop();
      _cursor.stop();
      _intro.value = 1;
    } else if (!_intro.isCompleted) {
      _intro.forward();
      _cursor.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _completeSub?.cancel();
    _player.dispose();
    _intro.dispose();
    _cursor.dispose();
    super.dispose();
  }

  Future<void> _toggleSample(AgentVoice voice) async {
    final wasPlaying = _playingId == voice.id;
    // Only one sample plays at a time.
    setState(() => _playingId = wasPlaying ? null : voice.id);
    try {
      await _player.stop();
      if (!wasPlaying) await _player.play(voice.sampleAsset);
    } catch (e) {
      if (!mounted) return;
      setState(() => _playingId = null);
      showErrorSnackBar(context, "Couldn't play the sample: $e");
    }
  }

  bool _committing = false;

  /// "Select": save the agent in plain local storage, stop any sample and
  /// go to the mission screen.
  Future<void> _commitSelection(AgentVoice voice) async {
    if (_committing) return;
    _committing = true;
    try {
      await widget.agentStore.save(voice.id);
    } catch (e) {
      _committing = false;
      if (mounted) showErrorSnackBar(context, "Couldn't save your agent: $e");
      return;
    }
    try {
      await _player.stop();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _playingId = null;
      _selectedId = voice.id;
    });
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TestCallScreen(agent: voice)),
    );
    _committing = false;
  }

  void _select(AgentVoice voice) {
    setState(() => _selectedId = voice.id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final welcomeStyle = theme.textTheme.displaySmall?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.5,
    );
    final pickStyle = theme.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w600,
    );

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: AnimatedBuilder(
              animation: Listenable.merge([_intro, _cursor]),
              builder: (context, _) {
                final t = _elapsedMs;
                final welcomeCount =
                    typedCount(_welcomeText, _welcomeStartMs, t);
                final pickCount = typedCount(_pickText, _pickStartMs, t);
                final typingDone = _reduceMotion || t >= _pickEndMs;

                // Cursor sits on whichever heading is currently being typed
                // (or waiting to start), and disappears once typing is done.
                final cursorOnWelcome = !typingDone && t < _pickStartMs;
                final cursorOnPick =
                    !typingDone && t >= _pickStartMs && t < _pickEndMs;
                final blink = _cursor.value;

                return ListView(
                  padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
                  children: [
                    TypewriterText(
                      key: const ValueKey('typed-welcome'),
                      text: _welcomeText,
                      visibleCount: welcomeCount,
                      style: welcomeStyle,
                      showCursor: cursorOnWelcome,
                      cursorOpacity: blink,
                    ),
                    const SizedBox(height: 24),
                    TypewriterText(
                      key: const ValueKey('typed-pick'),
                      text: _pickText,
                      visibleCount: pickCount,
                      style: pickStyle,
                      showCursor: cursorOnPick,
                      cursorOpacity: blink,
                    ),
                    const SizedBox(height: 6),
                    // Subtext fades in right after "Pick an agent:" finishes.
                    AnimatedOpacity(
                      key: const ValueKey('welcome-hint-fade'),
                      opacity: _reduceMotion || t >= _pickEndMs ? 1 : 0,
                      duration: _reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: kEntranceAnimMs),
                      curve: Curves.easeOut,
                      child: Text(
                        "We'll get to cloning your personal voice later",
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant
                                  .withValues(alpha: 0.75),
                            ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    for (var i = 0; i < kAgentVoices.length; i++) ...[
                      EntranceTransition(
                        key: ValueKey('agent-entrance-${kAgentVoices[i].id}'),
                        progress: _reduceMotion
                            ? 1
                            : ((t - (_cardsStartMs + i * _cardStaggerMs)) /
                                    _cardAnimMs)
                                .clamp(0.0, 1.0),
                        child: _AgentCard(
                          voice: kAgentVoices[i],
                          selected: _selectedId == kAgentVoices[i].id,
                          playing: _playingId == kAgentVoices[i].id,
                          onTap: () => _select(kAgentVoices[i]),
                          onPlay: () => _toggleSample(kAgentVoices[i]),
                          onSelect: () => _commitSelection(kAgentVoices[i]),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _AgentCard extends StatelessWidget {
  final AgentVoice voice;
  final bool selected;
  final bool playing;
  final VoidCallback onTap;
  final VoidCallback onPlay;
  final VoidCallback onSelect;

  const _AgentCard({
    required this.voice,
    required this.selected,
    required this.playing,
    required this.onTap,
    required this.onPlay,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cardShape = theme.cardTheme.shape;
    final defaultBorder = cardShape is RoundedRectangleBorder
        ? cardShape.side.color
        : scheme.outlineVariant;
    final borderColor = selected ? AppTheme.primaryColor : defaultBorder;

    return Semantics(
      selected: selected,
      button: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryColor.withValues(alpha: 0.06)
              : theme.cardTheme.color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: borderColor,
            width: selected ? 2 : 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            key: ValueKey('agent-card-${voice.id}'),
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor:
                        AppTheme.primaryColor.withValues(alpha: 0.12),
                    child: Text(
                      voice.name.substring(0, 1),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppTheme.primaryColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          voice.name,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          voice.description,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    const Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: Icon(
                        Icons.check_circle_rounded,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  IconButton.filledTonal(
                    key: ValueKey('agent-play-${voice.id}'),
                    tooltip: playing
                        ? 'Stop ${voice.name} sample'
                        : 'Play ${voice.name} sample',
                    onPressed: onPlay,
                    style: IconButton.styleFrom(
                      backgroundColor: playing
                          ? AppTheme.primaryColor
                          : AppTheme.primaryColor.withValues(alpha: 0.10),
                      foregroundColor:
                          playing ? Colors.white : AppTheme.primaryColor,
                    ),
                    icon: Icon(
                      playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: ValueKey('agent-select-${voice.id}'),
                    onPressed: onSelect,
                    style: FilledButton.styleFrom(
                      backgroundColor: selected
                          ? AppTheme.primaryColor
                          : AppTheme.primaryColor.withValues(alpha: 0.10),
                      foregroundColor:
                          selected ? Colors.white : AppTheme.primaryColor,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      minimumSize: const Size(0, 40),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: theme.textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    child: const Text('Select'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
