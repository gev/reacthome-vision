import 'package:material_ui/material_ui.dart';

import 'closure_control.dart';

class LeftCurtain extends ClosureControl {
  const LeftCurtain({
    super.key,
    required super.value,
    super.onChanged,
    super.translucent,
    super.jumpToTap,
    super.enableHapticOnTap,
    super.enableHapticOnBounds,
    super.activeColor,
    super.inactiveColor,
    super.width = 250.0,
    super.height = 160.0,
    super.frameRadius,
    super.edgeRadius,
    super.focusedRadius,
    super.animationDuration,
    super.animationCurve,
  });

  @override
  ClosureDirection get direction => ClosureDirection.left;

  @override
  CustomPainter createPainter(
    double value,
    double radius,
    Color active,
    Color inactive,
  ) => _LeftCurtainPainter(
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

class _LeftCurtainPainter extends CustomPainter {
  final double val;
  final Color active, inactive;
  final double height, width, frameRadius, edgeRadius;
  final bool translucent;

  _LeftCurtainPainter(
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
      bottomLeft: Radius.circular(frameRadius),
      topRight: Radius.circular(frameRadius),
      bottomRight: Radius.circular(edgeRadius),
    );

    if (!translucent) {
      canvas.drawRRect(bgRRect, Paint()..color = inactive);
    }

    final minWidth = frameRadius + edgeRadius;
    final activeWidth = minWidth + (size.width - minWidth) * val;

    final activeRRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(0, 0, activeWidth, size.height),
      topLeft: Radius.circular(frameRadius),
      bottomLeft: Radius.circular(frameRadius),
      topRight: Radius.circular(frameRadius),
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

    final minWidth = frameRadius + edgeRadius;
    final activeWidth = minWidth + (width - minWidth) * val;
    return localPosition.dx <= activeWidth && localPosition.dy <= height;
  }

  @override
  bool shouldRepaint(covariant _LeftCurtainPainter old) => true;
}
