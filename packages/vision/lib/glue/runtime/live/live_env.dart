import 'dart:typed_data';

import 'package:glue/env.dart';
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
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/lib/applets_module.dart';
import 'package:vision/glue/lib/canvas_module.dart';
import 'package:vision/glue/lib/media_module.dart';
import 'package:vision/glue/lib/module_module.dart';
import 'package:vision/glue/lib/navigation_module.dart';
import 'package:vision/glue/lib/pub_sub_module.dart';
import 'package:vision/glue/lib/rate_limit_module.dart';
import 'package:vision/glue/lib/routes_module.dart';
import 'package:vision/glue/lib/rpc_module.dart';
import 'package:vision/glue/lib/rtsp_module.dart';
import 'package:vision/glue/lib/then_module.dart';
import 'package:vision/glue/lib/util_module.dart';
import 'package:vision/glue/lib/weather_module.dart';
import 'package:vision/glue/lib/webrtc_module.dart';
import 'package:vision/glue/lib/widgets_module.dart';
import 'package:vision/glue/pub_sub/glue_subscriber.dart';
import 'package:vision/glue/runtime/live/lib/live_state_module.dart';
import 'package:vision/glue/runtime/live/lib/module/live_import.dart';
import 'package:vision/glue/runtime/live/lib/widgets/live_image.dart';
import 'package:vision/glue/runtime/live/lib/widgets/live_media.dart';
import 'package:vision/glue/runtime/live/live_reactive_runtime.dart';
import 'package:vision/glue/runtime/live/live_storage.dart';
import 'package:vision/util/logger.dart';

Env makeLiveEnv({
  required Sink<Uint8List> sink,
  required GlueSubscriber subscriber,
  required LiveReactiveRuntime runtime,
  required LiveStorage storage,
  required DiscoveryStore discoveryStore,
  required ModuleInfo connectivityModule,
  required Logger log,
}) {
  return envFromModules([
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
    appletsModule(discoveryStore),
    rateLimitModule(log),
    liveStateModule(storage),
    widgetsModule(image: liveImage(storage.assets)),
    mediaModule(media: liveMedia(storage.assets)),
    weatherModule,
    webrtcModule,
    rtspModule,
    moduleModule(import: liveImport(subscriber, runtime)),
    pubSubModule(subscriber),
    rpcModule(sink),
    connectivityModule,
  ]);
}
