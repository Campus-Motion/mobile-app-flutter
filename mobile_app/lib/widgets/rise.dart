import 'package:flutter/material.dart';

/// Lifts its child into place on first build, later [order]s a little later.
/// It only moves: the content stays fully visible, and stays still when the
/// user reduced motion.
class Rise extends StatelessWidget {
  final int order;
  final Widget child;

  const Rise({super.key, required this.order, required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final delay = order * 90;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1, end: 0),
      duration: Duration(milliseconds: 520 + delay),
      curve: Interval(delay / (520 + delay), 1, curve: Curves.easeOutCubic),
      builder: (context, t, child) =>
          Transform.translate(offset: Offset(0, 18 * t), child: child),
      child: child,
    );
  }
}
