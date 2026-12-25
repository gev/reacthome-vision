import 'dart:typed_data';

import 'package:glue/env.dart';
import 'package:glue/module.dart';
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/lib/applets_module.dart';
import 'package:vision/glue/lib/media_module.dart';
import 'package:vision/glue/lib/module_module.dart';
import 'package:vision/glue/lib/pub_sub_module.dart';
import 'package:vision/glue/lib/rate_limit_module.dart';
import 'package:vision/glue/lib/rpc_module.dart';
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
  required Env base,
  required Sink<Uint8List> sink,
  required GlueSubscriber subscriber,
  required LiveReactiveRuntime runtime,
  required LiveStorage storage,
  required DiscoveryStore discoveryStore,
  required ModuleInfo connectivityModule,
  required Logger log,
}) {
  return envFromModules([
    appletsModule(base, discoveryStore),
    rateLimitModule(log),
    liveStateModule(storage),
    widgetsModule(image: liveImage(storage.assets)),
    mediaModule(media: liveMedia(storage.assets)),
    moduleModule(import: liveImport(subscriber, runtime)),
    pubSubModule(subscriber),
    rpcModule(sink),
    connectivityModule,
  ]).addAll(base);
}
