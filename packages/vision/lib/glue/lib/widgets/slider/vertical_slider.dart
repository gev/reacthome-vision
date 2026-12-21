import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:vision/widgets/slider/vertical_slider.dart';
import 'package:vision/widgets/value_control.dart';

/// VerticalSlider widget function
final Ir verticalSlider = IrNativeFunc(verticalSliderImpl);

/// VerticalSlider implementation
Eval<Ir> verticalSliderImpl(Ir props) =>
    _createVerticalSlider(WidgetProperties(props));

/// Create VerticalSlider widget from properties
Eval<Ir> _createVerticalSlider(WidgetProperties properties) {
  return getRuntime().bind((runtime) {
    final sliderWidget = VerticalSlider(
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
      height: properties.getDouble('height'),
      width: properties.getDouble('width'),
      focusedWidth: properties.getDouble('focused-width'),
      borderRadius: properties.getDouble('border-radius') ?? 0.0,
      jumpToTap: properties.getBool('jump-to-tap') ?? true,
      enableHapticOnTap: properties.getBool('enable-haptic-on-tap') ?? true,
      enableHapticOnBounds:
          properties.getBool('enable-haptic-on-bounds') ?? true,
    );

    return Eval.pure(IrNativeValue(Value(sliderWidget)));
  });
}
