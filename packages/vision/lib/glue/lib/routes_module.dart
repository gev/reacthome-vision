import 'package:glue/module.dart';
import 'package:vision/glue/lib/routes/overlay_dismissible_route.dart';
import 'package:vision/glue/lib/routes/overlay_hero_route.dart';
import 'package:vision/glue/lib/routes/route.dart';

/// Navigation module providing navigation functions
final routesModule = nativeModule('ffi.vision.routes', [
  ('route', route),
  ('overlay-hero-route', overlayHeroRoute),
  ('overlay-dismissible-route', overlayDismissibleRoute),
]);
