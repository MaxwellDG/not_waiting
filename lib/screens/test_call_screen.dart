import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/agent_voice.dart';
import '../services/api_service.dart';
import 'home_screen.dart';
import '../services/phone_number.dart';
import '../theme/app_theme.dart';
import '../widgets/error_snackbar.dart';
import '../widgets/typewriter_text.dart';

/// "Let's test this out": asks for the user's phone number and lets them pick
/// a test conversation for the selected agent.
///
/// Entrance animation, in order: "Let's test this out" types out, then
/// "What's your phone number? <Agent> is going to give you a call!", then the
/// phone input fades/slides in, then "Pick a test conversation:" types out,
/// then the three options fade/slide in one after another.
///
/// Nothing entered here is saved yet.
class TestCallScreen extends StatefulWidget {
  /// The agent the user selected.
  final AgentVoice? agent;

  /// Places the call. Defaults to [ApiService.initiateTestCall]; tests inject
  /// a fake.
  final TestCallPlacer? placeCall;

  const TestCallScreen({super.key, this.agent, this.placeCall});

  @override
  State<TestCallScreen> createState() => _TestCallScreenState();
}

/// Signature of the function that asks the backend to place the test call.
typedef TestCallPlacer = Future<void> Function({
  required String phoneNumber,
  required String scenario,
  String? voiceId,
  String? agentName,
});

/// Backend scenario key for each entry of [kTestConversations].
const List<String> kTestScenarioKeys = ['restaurant', 'flight', 'bank'];

/// Test conversations offered on this screen.
const List<String> kTestConversations = [
  'Scheduling a restaurant reservation',
  'Getting information for their flight',
  'Unblocking their frozen bank card',
];

const String _titleText = "Let's test this out";
const String _pickText = 'Pick a test conversation:';
const int _betweenMs = 300; // pause between sequential elements
const int _optionStaggerMs = 120;

class _Timeline {
  final String phoneLine;
  _Timeline(this.phoneLine);

  final int titleStart = kTypewriterStartDelayMs;
  int get titleEnd => titleStart + _titleText.length * kTypewriterCharMs;

  int get phoneLineStart => titleEnd + _betweenMs;
  int get phoneLineEnd => phoneLineStart + phoneLine.length * kTypewriterCharMs;

  int get fieldStart => phoneLineEnd + _betweenMs;
  int get fieldEnd => fieldStart + kEntranceAnimMs;

  int get pickStart => fieldEnd + _betweenMs;
  int get pickEnd => pickStart + _pickText.length * kTypewriterCharMs;

  // Subtext fades in right after the heading finishes typing.
  int get hintStart => pickEnd;
  int get hintEnd => hintStart + kEntranceAnimMs;

  int get optionsStart => hintEnd + _betweenMs ~/ 2;
  int optionStart(int i) => optionsStart + i * _optionStaggerMs;
  int get buttonStart =>
      optionStart(kTestConversations.length - 1) + _optionStaggerMs;
  int get total => buttonStart + kEntranceAnimMs;
}

class _TestCallScreenState extends State<TestCallScreen>
    with TickerProviderStateMixin {
  late final AnimationController _intro;
  late final AnimationController _cursor;
  final TextEditingController _phoneController = TextEditingController();
  bool _introConfigured = false;
  bool _reduceMotion = false;

  /// Index of the chosen test conversation, or null if none.
  int? _selectedConversation = 0; // first option preselected

  bool _calling = false;

  /// True once at least one call request has succeeded.
  bool _callPlaced = false;
  String? _phoneError;

  String get _agentName => widget.agent?.name ?? 'Your agent';
  String get _phoneLine =>
      "What's your phone number? $_agentName is going to give you a call!";

  late final _Timeline _timeline = _Timeline(_phoneLine);

  double get _elapsedMs => _reduceMotion
      ? _timeline.total.toDouble()
      : _intro.value * _timeline.total;

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _timeline.total),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _cursor.stop();
      });
    _cursor = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: kCursorBlinkMs),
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
    _intro.dispose();
    _cursor.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _onCallMe() async {
    if (_calling) return;
    FocusScope.of(context).unfocus();
    final phone = normalizePhoneNumber(_phoneController.text);
    if (phone == null) {
      setState(() => _phoneError = _phoneController.text.trim().isEmpty
          ? 'Enter your phone number first'
          : 'Enter a valid phone number, e.g. +1 555 123 4567');
      return;
    }
    final index = _selectedConversation ?? 0;
    final place = widget.placeCall ?? ApiService.initiateTestCall;
    final messenger = ScaffoldMessenger.of(context);

    setState(() {
      _phoneError = null;
      _calling = true;
    });
    try {
      await place(
        phoneNumber: phone,
        scenario: kTestScenarioKeys[index],
        voiceId: widget.agent?.id,
        agentName: widget.agent?.name,
      );
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      setState(() => _callPlaced = true);
      messenger.showSnackBar(SnackBar(
        key: const ValueKey('call-success'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppTheme.primaryColor,
        content: Text('$_agentName is calling you now'),
      ));
    } catch (e) {
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      showErrorSnackBar(
        context,
        e is ApiException
            ? e.message
            : "Couldn't place the call. Please try again.",
      );
    } finally {
      if (mounted) setState(() => _calling = false);
    }
  }

  void _continueToDashboard() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (route) => false,
    );
  }

  double _progress(double t, int start) =>
      _reduceMotion ? 1 : ((t - start) / kEntranceAnimMs).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final titleStyle = theme.textTheme.displaySmall?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.5,
    );
    final lineStyle = theme.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w600,
      height: 1.3,
    );
    final tl = _timeline;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: AnimatedBuilder(
              animation: Listenable.merge([_intro, _cursor]),
              builder: (context, _) {
                final t = _elapsedMs;

                // The cursor follows whichever line is being typed.
                int? activeLine;
                if (!_reduceMotion) {
                  if (t < tl.titleEnd) {
                    activeLine = 0;
                  } else if (t >= tl.phoneLineStart && t < tl.phoneLineEnd) {
                    activeLine = 1;
                  } else if (t >= tl.pickStart && t < tl.pickEnd) {
                    activeLine = 2;
                  }
                }

                return Column(children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                      children: [
                        TypewriterText(
                          key: const ValueKey('typed-test-title'),
                          text: _titleText,
                          visibleCount:
                              typedCount(_titleText, tl.titleStart, t),
                          style: titleStyle,
                          showCursor: activeLine == 0,
                          cursorOpacity: _cursor.value,
                        ),
                        const SizedBox(height: 24),
                        TypewriterText(
                          key: const ValueKey('typed-test-phone'),
                          text: _phoneLine,
                          visibleCount:
                              typedCount(_phoneLine, tl.phoneLineStart, t),
                          style: lineStyle,
                          showCursor: activeLine == 1,
                          cursorOpacity: _cursor.value,
                        ),
                        const SizedBox(height: 16),
                        EntranceTransition(
                          key: const ValueKey('test-phone-entrance'),
                          progress: _progress(t, tl.fieldStart),
                          child: TextField(
                            key: const ValueKey('test-phone-field'),
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            autofillHints: const [
                              AutofillHints.telephoneNumber
                            ],
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9+\-\s()]'),
                              ),
                            ],
                            style: theme.textTheme.bodyLarge,
                            enabled: !_calling,
                            onChanged: (_) {
                              if (_phoneError != null) {
                                setState(() => _phoneError = null);
                              }
                            },
                            decoration: InputDecoration(
                              hintText: '+1 555 123 4567',
                              prefixIcon: const Icon(Icons.phone_outlined),
                              errorText: _phoneError,
                            ),
                          ),
                        ),
                        const SizedBox(height: 32),
                        TypewriterText(
                          key: const ValueKey('typed-test-pick'),
                          text: _pickText,
                          visibleCount: typedCount(_pickText, tl.pickStart, t),
                          style: lineStyle,
                          showCursor: activeLine == 2,
                          cursorOpacity: _cursor.value,
                        ),
                        const SizedBox(height: 6),
                        AnimatedOpacity(
                          key: const ValueKey('test-hint-fade'),
                          opacity: _reduceMotion || t >= tl.hintStart ? 1 : 0,
                          duration: _reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: kEntranceAnimMs),
                          curve: Curves.easeOut,
                          child: Text(
                            'Play along on the phone call for best results',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant
                                  .withValues(alpha: 0.75),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        for (var i = 0; i < kTestConversations.length; i++) ...[
                          EntranceTransition(
                            key: ValueKey('test-option-entrance-$i'),
                            progress: _progress(t, tl.optionStart(i)),
                            child: _ConversationOption(
                              index: i,
                              label: kTestConversations[i],
                              selected: _selectedConversation == i,
                              onTap: _calling
                                  ? () {}
                                  : () =>
                                      setState(() => _selectedConversation = i),
                              borderColor: scheme.outlineVariant,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ],
                    ),
                  ),
                  EntranceTransition(
                    key: const ValueKey('call-me-entrance'),
                    progress: _progress(t, tl.buttonStart),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ElevatedButton(
                            key: const ValueKey('call-me-button'),
                            onPressed: _calling ? null : _onCallMe,
                            child: _calling
                                ? const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          key: ValueKey('call-me-spinner'),
                                          strokeWidth: 2.5,
                                          color: Colors.white,
                                        ),
                                      ),
                                      SizedBox(width: 12),
                                      Text('Calling…'),
                                    ],
                                  )
                                : Text(
                                    _callPlaced ? 'Call me again' : 'Call me'),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            key: const ValueKey('continue-dashboard-button'),
                            onPressed: _continueToDashboard,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.primaryColor,
                              minimumSize: const Size(double.infinity, 56),
                              side: const BorderSide(
                                color: AppTheme.primaryColor,
                                width: 1.5,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              textStyle: theme.textTheme.labelLarge?.copyWith(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.3,
                              ),
                            ),
                            child: Text(_callPlaced
                                ? 'Continue to Dashboard'
                                : 'Skip to Dashboard'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ]);
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ConversationOption extends StatelessWidget {
  final int index;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color borderColor;

  const _ConversationOption({
    required this.index,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryColor.withValues(alpha: 0.06)
              : theme.cardTheme.color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppTheme.primaryColor : borderColor,
            width: selected ? 2 : 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            key: ValueKey('test-option-$index'),
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
              child: Row(
                children: [
                  Radio<int>(
                    value: index,
                    // ignore: deprecated_member_use
                    groupValue: selected ? index : null,
                    // ignore: deprecated_member_use
                    onChanged: (_) => onTap(),
                    activeColor: AppTheme.primaryColor,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w500),
                    ),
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
