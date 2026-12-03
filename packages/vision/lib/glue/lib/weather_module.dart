import 'package:glue/module.dart';
import 'package:vision/glue/lib/widgets/weather/weather_background.dart';
import 'package:vision/glue/lib/widgets/weather/weather_type.dart';

final ModuleInfo weatherModule = nativeModule('ffi.vision.weather', [
  ('weather-type', weatherType),
  ('weather-background', weatherBackground),
]);
