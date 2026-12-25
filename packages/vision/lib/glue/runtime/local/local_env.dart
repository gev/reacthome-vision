import 'package:glue/env.dart';
import 'package:glue/module.dart';
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/lib/applets_module.dart';
import 'package:vision/glue/lib/media_module.dart';
import 'package:vision/glue/lib/module_module.dart';
import 'package:vision/glue/lib/rate_limit_module.dart';
import 'package:vision/glue/lib/state_module.dart';
import 'package:vision/glue/lib/widgets_module.dart';
import 'package:vision/glue/runtime/local/lib/local_discovery_module.dart';
import 'package:vision/glue/runtime/local/lib/module/local_import.dart';
import 'package:vision/glue/runtime/local/lib/widgets/local_image.dart';
import 'package:vision/glue/runtime/local/lib/widgets/local_media.dart';
import 'package:vision/glue/runtime/local/local_reactive_runtime.dart';
import 'package:vision/glue/runtime/local/local_storage.dart';
import 'package:vision/util/logger.dart';

Env makeLocalEnv({
  required Env base,
  required LocalReactiveRuntime runtime,
  required LocalStorage storage,
  required DiscoveryStore discoveryStore,
  required Logger log,
}) {
  return envFromModules([
    appletsModule(base, discoveryStore),
    localDiscoveryModule(discoveryStore),
    rateLimitModule(log),
    localStateModule(storage),
    widgetsModule(image: localImage),
    mediaModule(media: localMedia),
    moduleModule(import: localImport(runtime)),
  ]).addAll(base);
}
