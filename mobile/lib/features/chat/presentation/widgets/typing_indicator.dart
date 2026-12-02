import 'package:flutter/material.dart';

/// Animated "typing…" indicator: three dots that bounce in sequence.
class TypingIndicator extends StatefulWidget {
  const TypingIndicator({required this.usernames, super.key});

  /// Display names of the users currently typing. Empty means nobody.
  final List<String> usernames;

  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.usernames.isEmpty) return const SizedBox.shrink();
    final bool isArabic =
        Localizations.localeOf(context).languageCode == 'ar';
    final String label;
    if (widget.usernames.length == 1) {
      label = isArabic
          ? '${widget.usernames.first} يكتب الآن…'
          : '${widget.usernames.first} is typing…';
    } else {
      label = isArabic
          ? '${widget.usernames.join('، ')} يكتبون الآن…'
          : '${widget.usernames.join(', ')} are typing…';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _Dots(controller: _controller),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.controller});

  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, Widget? child) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List<Widget>.generate(3, (int i) {
            final double phase = (controller.value * 3 - i).clamp(0.0, 1.0);
            final double dy = -4 * (phase < 0.5 ? phase * 2 : (1 - phase) * 2);
            return Transform.translate(
              offset: Offset(0, dy),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            );
          }),
        );
      },
    );
  }
}
