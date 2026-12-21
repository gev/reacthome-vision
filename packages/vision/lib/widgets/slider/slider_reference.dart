import 'package:material_ui/material_ui.dart';

({double marker, double? haptic})? normalizeSliderReference(
  double? value,
  double min,
  double max,
) {
  final span = max - min;
  if (value == null || !value.isFinite || !span.isFinite || span <= 0) {
    return null;
  }
  final marker = (value.clamp(min, max) - min) / span;
  return (marker: marker, haptic: value >= min && value <= max ? marker : null);
}

void paintSliderReference(
  Canvas canvas,
  Offset center,
  double radius,
  ColorScheme colors,
) {
  canvas.drawCircle(center, radius, Paint()..color = colors.surface);
  canvas.drawCircle(center, radius * 0.6, Paint()..color = colors.onSurface);
}
