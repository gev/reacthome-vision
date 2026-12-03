import 'package:material_ui/material_ui.dart';

import 'closure_control.dart';

class Shutter extends ClosureControl {
  const Shutter({
    super.key,
    required super.value,
    super.onChanged,
    super.translucent,
    super.jumpToTap,
    super.enableHapticOnTap,
    super.enableHapticOnBounds,
    super.activeColor,
    super.inactiveColor,
    super.width = 160.0,
    super.height = 250.0,
    super.frameRadius,
    super.edgeRadius,
    super.focusedRadius,
    super.animationDuration,
    super.animationCurve,
  });

  @override
  ClosureDirection get direction => ClosureDirection.down;

  @override
  CustomPainter createPainter(
    double value,
    double radius,
    Color active,
    Color inactive,
  ) => _VerticalCurtainPainter(
    value,
    active,
    inactive,
    height,
    width,
    frameRadius,
    radius,
    translucent,
  );
}

class _VerticalCurtainPainter extends CustomPainter {
  final double val;
  final Color active, inactive;
  final double height, width, frameRadius, edgeRadius;
  final bool translucent;

  _VerticalCurtainPainter(
    this.val,
    this.active,
    this.inactive,
    this.height,
    this.width,
    this.frameRadius,
    this.edgeRadius,
    this.translucent,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final bgRRect = RRect.fromRectAndCorners(
      Offset.zero & size,
      topLeft: Radius.circular(frameRadius),
      topRight: Radius.circular(frameRadius),
      bottomLeft: Radius.circular(edgeRadius),
      bottomRight: Radius.circular(edgeRadius),
    );

    if (!translucent) {
      canvas.drawRRect(bgRRect, Paint()..color = inactive);
    }

    final minHeight = frameRadius + edgeRadius;
    final activeHeight = minHeight + (size.height - minHeight) * val;

    final activeRRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(0, 0, size.width, activeHeight),
      topLeft: Radius.circular(frameRadius),
      topRight: Radius.circular(frameRadius),
      bottomLeft: Radius.circular(edgeRadius),
      bottomRight: Radius.circular(edgeRadius),
    );

    canvas.save();
    canvas.clipRRect(bgRRect);
    canvas.drawRRect(activeRRect, Paint()..color = active);
    canvas.restore();

    final corniceRRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(0, 0, size.width, frameRadius),
      topLeft: Radius.circular(frameRadius),
      topRight: Radius.circular(frameRadius),
    );

    canvas.drawRRect(corniceRRect, Paint()..color = active);
  }

  @override
  bool hitTest(Offset localPosition) {
    if (!translucent) return true;

    final minHeight = frameRadius + edgeRadius;
    final activeHeight = minHeight + (height - minHeight) * val;
    return localPosition.dy <= activeHeight && localPosition.dx <= width;
  }

  @override
  bool shouldRepaint(covariant _VerticalCurtainPainter old) => true;
}
