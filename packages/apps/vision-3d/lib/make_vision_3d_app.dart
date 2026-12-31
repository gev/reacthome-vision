import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:glue/module.dart';
import 'package:vision/glue/env.dart';
import 'package:vision/glue/runtime/local/dynamic/dynamic_local_app.dart';
import 'package:vision_3d/scene_module.dart';
import 'package:vision_3d/sections/assets.dart';
import 'package:vision_3d/sections/module.dart';

Future<Widget> makeVision3dApp() async {
  final path = Platform.environment['GLUE_PATH'] ?? '';
  // Resolve the root link once so the watcher sees edits in the shared library.
  final root = path.isEmpty ? path : await Directory(path).resolveSymbolicLinks();
  return makeDynamicLocalApp(
    title: 'Vision 3D',
    base: envFromModules([
      sceneModule,
      await loadImageModule(root),
      sectionModule,
      drawingModule,
    ]).addAll(visionEnv),
    codePath: root,
  );
}
