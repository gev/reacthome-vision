import 'package:glue/lib/bool.dart';
import 'package:glue/lib/builtin.dart';
import 'package:glue/lib/collections.dart';
import 'package:glue/lib/data.dart';
import 'package:glue/lib/io.dart';
import 'package:glue/lib/list.dart';
import 'package:glue/lib/math/arithmetic.dart';
import 'package:glue/lib/math/const.dart';
import 'package:glue/lib/math/utility.dart';
import 'package:glue/module.dart';
import 'package:glue_flutter_material_ui/material_ui.dart';
import 'package:glue_flutter_ui/ui.dart';
import 'package:vision/glue/lib/canvas_module.dart';
import 'package:vision/glue/lib/navigation_module.dart';
import 'package:vision/glue/lib/routes_module.dart';
import 'package:vision/glue/lib/rtsp_module.dart';
import 'package:vision/glue/lib/then_module.dart';
import 'package:vision/glue/lib/util_module.dart';
import 'package:vision/glue/lib/weather_module.dart';
import 'package:vision/glue/lib/webrtc_module.dart';

final visionEnv = envFromModules([
  builtinModule,
  boolModule,
  dataModule,
  arithmeticModule,
  utilityModule,
  constModule,
  collectionsModule,
  listModule,
  uiCoreModule,
  uiMaterialModule,
  navigationModule,
  routesModule,
  canvasModule,
  ioModule,
  thenModule,
  utilModule,
  weatherModule,
  webrtcModule,
  rtspModule,
]);
