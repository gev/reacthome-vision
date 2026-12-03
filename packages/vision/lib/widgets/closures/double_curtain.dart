import 'package:material_ui/material_ui.dart';

import 'closure_control.dart';

class DoubleCurtain extends ClosureControl {
  const DoubleCurtain({
    super.key,
    required super.value,
    super.onChanged,
    super.translucent,
    super.jumpToTap,
    super.enableHapticOnTap,
    super.enableHapticOnBounds,
    super.activeColor,
    super.inactiveColor,
    super.width = 320.0,
    super.height = 160.0,
    super.frameRadius, // Ширина нашего зазора по центру
    super.edgeRadius,
    super.focusedRadius,
    super.animationDuration,
    super.animationCurve,
  });

  @override
  ClosureDirection get direction => ClosureDirection.both;

  @override
  CustomPainter createPainter(
    double value,
    double radius,
    Color active,
    Color inactive,
  ) => _DoubleCurtainPainter(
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

class _DoubleCurtainPainter extends CustomPainter {
  final double val;
  final Color active, inactive;
  final double height, width, frameRadius, edgeRadius;
  final bool translucent;

  _DoubleCurtainPainter(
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
      bottomLeft: Radius.circular(frameRadius),
      bottomRight: Radius.circular(frameRadius),
    );

    if (!translucent) {
      canvas.drawRRect(bgRRect, Paint()..color = inactive);
    }

    double gap = frameRadius;
    double maxActiveWidth = (size.width - gap) / 2;

    final minWidth = frameRadius + edgeRadius;
    final activeWidth = minWidth + (maxActiveWidth - minWidth) * val;

    final leftActiveRRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(0, 0, activeWidth, size.height),
      topLeft: Radius.circular(frameRadius),
      bottomLeft: Radius.circular(frameRadius),
      topRight: Radius.circular(frameRadius),
      bottomRight: Radius.circular(edgeRadius),
    );

    final rightActiveRRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(size.width - activeWidth, 0, activeWidth, size.height),
      topRight: Radius.circular(frameRadius),
      bottomRight: Radius.circular(frameRadius),
      topLeft: Radius.circular(frameRadius),
      bottomLeft: Radius.circular(edgeRadius),
    );

    canvas.save();
    canvas.clipRRect(bgRRect);
    canvas.drawRRect(leftActiveRRect, Paint()..color = active);
    canvas.drawRRect(rightActiveRRect, Paint()..color = active);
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

    double gap = frameRadius;
    double maxActiveWidth = (width - gap) / 2;
    double minWidth = frameRadius + edgeRadius;
    double activeWidth = minWidth + (maxActiveWidth - minWidth) * val;

    bool leftHit = localPosition.dx <= activeWidth;
    bool rightHit = localPosition.dx >= (width - activeWidth);

    return (leftHit || rightHit) && localPosition.dy <= height;
  }

  @override
  bool shouldRepaint(covariant _DoubleCurtainPainter old) => true;
}
