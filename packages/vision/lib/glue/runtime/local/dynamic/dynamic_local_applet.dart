import 'package:flutter/widgets.dart';
import 'package:glue/env.dart';
import 'package:glue/ir.dart';
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/runtime/app.dart';
import 'package:vision/glue/runtime/applet_registry.dart';
import 'package:vision/glue/runtime/local/dynamic/dynamic_local_scope.dart';
import 'package:vision/widgets/vision_applet.dart';

Widget makeDynamicLocalApplet({
  required Env base,
  required String id,
  required String title,
  required String codePath,
  required DiscoveryStore discoveryStore,
  required Ir args,
  Key? key,
}) => AppletRegistry.registerApplet(
  id,
  () => makeDynamicLocalScope(
    key: key,
    base: base,
    path: App.appletRoot(id),
    codePath: codePath,
    discoveryStore: discoveryStore,
    child: VisionApplet(title: title, args: args),
  ),
);
