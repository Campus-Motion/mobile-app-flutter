import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/constants/typography.dart';

/// Terracotta field at the top of the four tab screens (Home, Sport, Social,
/// Profile).
///
/// It draws behind the status bar, so the screen's [MasterContainer] must use
/// `useSafeArea: false`. Content stacks top to bottom: [leading] (the logo on
/// Home, the actions row on Profile), [title] in large white type, [child]
/// (figures or a subtitle) and [bottom], usually a [TabBar] styled with
/// [TabField.tabBarLabelColor] and [TabField.tabBarIndicatorColor], which spans
/// the field's full width, flush with its lower edge.
class TabField extends StatelessWidget {
  final String? title;
  final Widget? leading;
  final Widget? child;
  final Widget? bottom;

  /// Colours a [TabBar] uses inside the field.
  static const Color tabBarLabelColor = AppColors.onPrimary;
  static const Color tabBarIndicatorColor = AppColors.onPrimary;

  const TabField({
    super.key,
    this.title,
    this.leading,
    this.child,
    this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    final hasBody = leading != null || title != null || child != null;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Light status bar icons over the terracotta field.
      value: SystemUiOverlayStyle.light,
      child: CustomPaint(
        // The logo's oval track lines, faint in the top right corner.
        painter: const TrackLanesPainter(ground: AppColors.primaryDark),
        child: Padding(
          padding: EdgeInsets.only(
            top: MediaQuery.paddingOf(context).top + (hasBody ? 20 : 8),
            bottom: bottom == null ? 24 : 0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasBody)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ?leading,
                      if (leading != null && title != null)
                        const SizedBox(height: 24),
                      if (title != null)
                        Text(
                          title!,
                          style: AppType.display(
                            30,
                            color: AppColors.onPrimary,
                          ),
                        ),
                      if (child != null) ...[
                        const SizedBox(height: 12),
                        child!,
                      ],
                    ],
                  ),
                ),
              if (bottom != null) ...[
                if (hasBody) const SizedBox(height: 8),
                bottom!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Four concentric ovals echoing the logo's track, centred near the top
/// right corner, over an optional [ground] fill. Clipped to its own box.
class TrackLanesPainter extends CustomPainter {
  final Color? ground;

  const TrackLanesPainter({this.ground});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (ground != null) {
      canvas.drawRect(Offset.zero & size, Paint()..color = ground!);
    }
    final lane = Paint()
      ..color = AppColors.onPrimary.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    final center = Offset(size.width - 20, 70);
    for (var i = 0; i < 4; i++) {
      canvas.drawOval(
        Rect.fromCenter(
          center: center,
          width: 400 - i * 60.0,
          height: 270 - i * 50.0,
        ),
        lane,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(TrackLanesPainter oldDelegate) =>
      oldDelegate.ground != ground;
}
