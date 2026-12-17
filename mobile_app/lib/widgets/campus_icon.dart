import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';

/// The four tab icons of the Campus Motion bottom bar.
enum CampusIconType { home, sport, social, profile }

/// Campus Motion tab icon, drawn on a 24 unit grid with 2 unit round strokes.
///
/// At rest the icon is an outline in [color]. When [active], its main shapes
/// fill with [color] and its inner details (the door, the face) are cut out in
/// [knockoutColor], which should match the background behind the icon.
class CampusIcon extends StatelessWidget {
  final CampusIconType type;
  final Color color;
  final Color knockoutColor;
  final bool active;
  final double size;

  const CampusIcon(
    this.type, {
    super.key,
    required this.color,
    this.knockoutColor = AppColors.cardBackground,
    this.active = false,
    this.size = 26,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _CampusIconPainter(type, color, knockoutColor, active),
      ),
    );
  }
}

class _CampusIconPainter extends CustomPainter {
  final CampusIconType type;
  final Color color;
  final Color knockoutColor;
  final bool active;

  _CampusIconPainter(this.type, this.color, this.knockoutColor, this.active);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final knockout = Paint()
      ..color = active ? knockoutColor : color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // A main shape: always outlined, filled when active.
    void shape(Path path) {
      if (active) canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);
    }

    switch (type) {
      case CampusIconType.home:
        shape(
          Path()
            ..moveTo(4, 10.2)
            ..lineTo(12, 4)
            ..lineTo(20, 10.2)
            ..lineTo(20, 19)
            ..arcToPoint(
              const Offset(18.5, 20.5),
              radius: const Radius.circular(1.5),
            )
            ..lineTo(5.5, 20.5)
            ..arcToPoint(
              const Offset(4, 19),
              radius: const Radius.circular(1.5),
            )
            ..close(),
        );
        canvas.drawPath(
          Path()
            ..moveTo(9.5, 20.5)
            ..lineTo(9.5, 15.5)
            ..lineTo(14.5, 15.5)
            ..lineTo(14.5, 20.5),
          knockout,
        );
      case CampusIconType.sport:
        shape(
          Path()..addOval(
            Rect.fromCircle(center: const Offset(15.5, 4.5), radius: 2),
          ),
        );
        final runner = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = active ? 2.6 : 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(
          Path()
            ..moveTo(6, 12.5)
            ..lineTo(9.2, 8.9)
            ..lineTo(13.5, 9.3)
            ..lineTo(15.8, 12.7)
            ..lineTo(19, 13.5)
            ..moveTo(13.5, 9.3)
            ..lineTo(10.9, 14.5)
            ..lineTo(14.5, 17.1)
            ..lineTo(15.1, 21.5)
            ..moveTo(10.9, 14.5)
            ..lineTo(9, 18.5)
            ..lineTo(4.5, 18.5),
          runner,
        );
      case CampusIconType.social:
        shape(
          Path()
            ..addOval(Rect.fromCircle(center: const Offset(9, 8), radius: 3.2)),
        );
        shape(
          Path()
            ..moveTo(2.8, 19.5)
            ..cubicTo(2.8, 16.1, 5.6, 13.5, 9, 13.5)
            ..cubicTo(12.4, 13.5, 15.2, 16.1, 15.2, 19.5)
            ..close(),
        );
        canvas.drawPath(
          Path()
            ..addOval(
              Rect.fromCircle(center: const Offset(17, 8.8), radius: 2.6),
            )
            ..moveTo(16.2, 13.6)
            ..cubicTo(19.1, 13.9, 21.2, 16.2, 21.2, 19.5),
          stroke,
        );
      case CampusIconType.profile:
        shape(
          Path()
            ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 9)),
        );
        canvas.drawPath(
          Path()
            ..addOval(
              Rect.fromCircle(center: const Offset(12, 10), radius: 3.2),
            )
            ..moveTo(6.6, 18.2)
            ..cubicTo(7.9, 16.2, 9.8, 15.1, 12, 15.1)
            ..cubicTo(14.2, 15.1, 16.1, 16.2, 17.4, 18.2),
          knockout,
        );
    }
  }

  @override
  bool shouldRepaint(_CampusIconPainter old) =>
      old.type != type ||
      old.color != color ||
      old.knockoutColor != knockoutColor ||
      old.active != active;
}
