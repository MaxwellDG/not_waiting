import 'package:flutter/material.dart';

/// Shared timing for the typewriter-style entrance animations.
const int kTypewriterCharMs = 30; // per typed character
const int kTypewriterStartDelayMs = 250; // before the first character
const int kEntranceAnimMs = 420; // duration of one fade/slide entrance
const int kCursorBlinkMs = 500; // half period of the cursor blink

/// Number of characters of [text] typed at [elapsedMs] if typing starts at
/// [startMs].
int typedCount(String text, int startMs, double elapsedMs) {
  if (elapsedMs < startMs) return 0;
  final n = ((elapsedMs - startMs) / kTypewriterCharMs).floor();
  return n.clamp(0, text.length);
}

/// Text that is revealed left to right. The full [text] is laid out
/// invisibly underneath so the space is reserved and nothing jumps.
/// Long headings wrap onto more lines.
///
/// The visible part is a RichText keyed 'typed-visible'; tests read its
/// plain text.
class TypewriterText extends StatelessWidget {
  final String text;
  final int visibleCount;
  final TextStyle? style;
  final bool showCursor;
  final double cursorOpacity;

  const TypewriterText({
    super.key,
    required this.text,
    required this.visibleCount,
    required this.style,
    required this.showCursor,
    required this.cursorOpacity,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
    final fontSize = effectiveStyle.fontSize ?? 16;
    final visible = text.substring(0, visibleCount.clamp(0, text.length));

    Widget cursor(double opacity) => Opacity(
          opacity: opacity,
          child: Container(
            width: 3,
            height: fontSize * 0.95,
            margin: const EdgeInsets.only(left: 3),
            decoration: BoxDecoration(
              color: effectiveStyle.color ??
                  Theme.of(context).colorScheme.onSurface,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
        );

    TextSpan span(String shown, bool withCursor, double opacity) => TextSpan(
          style: style,
          children: [
            TextSpan(text: shown),
            if (withCursor)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: cursor(opacity),
              ),
          ],
        );

    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          // Reserve the final size (including room for the cursor). The
          // cursor slot is always reserved so removing it doesn't reflow.
          Opacity(
            opacity: 0,
            child: Text.rich(span(text, true, 0)),
          ),
          Text.rich(
            span(visible, showCursor, cursorOpacity),
            key: const ValueKey('typed-visible'),
          ),
        ],
      ),
    );
  }
}

/// Fades [child] in while sliding it up slightly. Keeps its layout space and
/// ignores taps until it has started appearing.
class EntranceTransition extends StatelessWidget {
  final double progress;
  final Widget child;

  const EntranceTransition({
    super.key,
    required this.progress,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final eased = Curves.easeOutCubic.transform(progress.clamp(0.0, 1.0));
    return IgnorePointer(
      ignoring: progress <= 0,
      child: Opacity(
        opacity: eased,
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - eased)),
          child: child,
        ),
      ),
    );
  }
}
