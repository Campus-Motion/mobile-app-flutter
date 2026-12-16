import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/constants/typography.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/widgets/tab_field.dart';

/// The week's figures shown on the Home field.
class HomeWeekFigures {
  final int events;
  final int signUps;
  final double km;

  /// True when the request hit its limit, so the figures are lower bounds.
  final bool capped;

  const HomeWeekFigures({
    required this.events,
    required this.signUps,
    required this.km,
    this.capped = false,
  });

  /// Totals of [events]; pass [capped] when the list is a truncated page.
  factory HomeWeekFigures.of(List<Event> events, {bool capped = false}) {
    return HomeWeekFigures(
      events: events.length,
      signUps: events.fold(0, (sum, e) => sum + e.participantCount),
      km: events.fold<double>(0, (sum, e) => sum + (e.distanceM ?? 0)) / 1000,
      capped: capped,
    );
  }
}

/// The terracotta field at the top of Home: logo, heading and the week's
/// [figures]. The figures' height is kept while they are null (loading or
/// unavailable), so nothing jumps and no made-up zeroes show.
class HomeField extends StatelessWidget {
  final HomeWeekFigures? figures;

  /// Height of the field colour continuing behind the next event card.
  static const double overlap = 56;

  const HomeField({super.key, required this.figures});

  @override
  Widget build(BuildContext context) {
    final f = figures;
    final suffix = f != null && f.capped ? '+' : '';
    return TabField(
      leading: Semantics(
        label: 'Campus Motion',
        image: true,
        child: Image.asset(
          'assets/images/logo_peach.png',
          width: 140,
          color: AppColors.onPrimary,
          colorBlendMode: BlendMode.srcIn,
          excludeFromSemantics: true,
        ),
      ),
      title: 'This week on campus',
      child: SizedBox(
        height: 72,
        child: f == null
            ? null
            : Row(
                spacing: 16,
                children: [
                  _FieldFigure(
                    value: f.events.toDouble(),
                    suffix: suffix,
                    label: f.events == 1 && suffix.isEmpty ? 'event' : 'events',
                  ),
                  _FieldFigure(
                    value: f.signUps.toDouble(),
                    suffix: suffix,
                    label: f.signUps == 1 && suffix.isEmpty
                        ? 'sign-up'
                        : 'sign-ups',
                  ),
                  _FieldFigure(
                    value: f.km,
                    suffix: suffix,
                    format: NumberFormat('0.#'),
                    label: 'km of routes',
                  ),
                ],
              ),
      ),
    );
  }
}

class _FieldFigure extends StatelessWidget {
  final double value;
  final NumberFormat? format;
  final String suffix;
  final String label;

  const _FieldFigure({
    required this.value,
    required this.label,
    this.suffix = '',
    this.format,
  });

  String _text(double v) => '${format?.format(v) ?? v.round()}$suffix';

  @override
  Widget build(BuildContext context) {
    // Each figure takes an equal share of the row and scales down to fit
    // long values or large text sizes.
    return Expanded(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topLeft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Counts up from zero when it first appears, then animates
            // between values, unless the user reduced motion.
            TweenAnimationBuilder<double>(
              tween: Tween(
                begin: MediaQuery.disableAnimationsOf(context) ? value : 0,
                end: value,
              ),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => Text(
                // The final value is what assistive technology reads.
                _text(v),
                semanticsLabel: _text(value),
                style: AppType.display(
                  46,
                  color: AppColors.onPrimary,
                  weight: FontWeight.w900,
                  height: 1.0,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                color: AppColors.onPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
