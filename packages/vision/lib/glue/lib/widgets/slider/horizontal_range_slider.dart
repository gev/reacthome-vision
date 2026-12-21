import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:vision/widgets/slider/horizontal_range_slider.dart';
import 'package:vision/widgets/value_control.dart';

/// Creates a two-handle slider whose `on-changed` receives `[start end]`.
final Ir horizontalRangeSlider = IrNativeFunc((Ir props) {
  final properties = WidgetProperties(props);
  final min = properties.getDouble('min') ?? 0.0;
  final max = properties.getDouble('max') ?? 1.0;
  final start = properties.getDouble('start') ?? min;
  final end = properties.getDouble('end') ?? max;
  if (!(max - min).isFinite || !(min <= start && start <= end && end <= max)) {
    return throwError(
      wrongArgumentType([
        'Expected finite values with min <= start <= end <= max',
      ]),
    );
  }

  return getRuntime().bind((runtime) {
    final onChanged = properties
        .getCallback<IrList>('on-changed')
        ?.call(runtime);
    final slider = HorizontalRangeSlider(
      referenceValue: properties.getDouble('reference-value'),
      key: properties.key,
      values: (start: start, end: end),
      min: min,
      max: max,
      width: properties.width,
      height: properties.height,
      thickness: properties.getDouble('thickness'),
      focusedThickness: properties.getDouble('focused-thickness'),
      focusedHeight: properties.getDouble('focused-height'),
      activeColor: properties.getColor('active-color'),
      inactiveColor: properties.getColor('inactive-color'),
      borderRadius: properties.getDouble('border-radius') ?? 0,
      jumpToTap: properties.getBool('jump-to-tap') ?? true,
      enableHapticOnTap: properties.getBool('enable-haptic-on-tap') ?? true,
      enableHapticOnBounds:
          properties.getBool('enable-haptic-on-bounds') ?? true,
      touchHoldDuration:
          properties.getValue<Duration>('touch-hold-duration') ??
          sliderTouchHoldDuration,
      onChanged: onChanged == null
          ? null
          : (values) =>
                onChanged(IrList([IrFloat(values.start), IrFloat(values.end)])),
    );
    return Eval.pure(IrNativeValue(Value(slider)));
  });
});
