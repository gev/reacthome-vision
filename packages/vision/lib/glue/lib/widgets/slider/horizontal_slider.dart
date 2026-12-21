import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:vision/widgets/slider/horizontal_slider.dart';
import 'package:vision/widgets/value_control.dart';

/// HorizontalSlider widget function
final Ir horizontalSlider = IrNativeFunc(horizontalSliderImpl);

/// HorizontalSlider implementation
Eval<Ir> horizontalSliderImpl(Ir props) =>
    _createHorizontalSlider(WidgetProperties(props));

/// Create HorizontalSlider widget from properties
Eval<Ir> _createHorizontalSlider(WidgetProperties properties) {
  return getRuntime().bind((runtime) {
    final sliderWidget = HorizontalSlider(
      referenceValue: properties.getDouble('reference-value'),
      value: properties.getDouble('value') ?? 0,
      thickness: properties.getDouble('thickness'),
      focusedThickness: properties.getDouble('focused-thickness'),
      touchHoldDuration:
          properties.getValue<Duration>('touch-hold-duration') ??
          sliderTouchHoldDuration,
      min: properties.getDouble('min') ?? 0,
      max: properties.getDouble('max') ?? 1,
      onChanged: properties.getCallback<double>('on-changed')?.call(runtime),
      activeColor: properties.getColor('active-color'),
      inactiveColor: properties.getColor('inactive-color'),
      showMinimumMarker: properties.getBool('show-minimum-marker') ?? false,
      width: properties.getDouble('width'),
      height: properties.getDouble('height'),
      focusedHeight: properties.getDouble('focused-height'),
      borderRadius: properties.getDouble('border-radius') ?? 0.0,
      jumpToTap: properties.getBool('jump-to-tap') ?? true,
      enableHapticOnTap: properties.getBool('enable-haptic-on-tap') ?? true,
      enableHapticOnBounds:
          properties.getBool('enable-haptic-on-bounds') ?? true,
    );

    return Eval.pure(IrNativeValue(Value(sliderWidget)));
  });
}
