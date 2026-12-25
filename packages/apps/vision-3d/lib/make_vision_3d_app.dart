import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:glue/module.dart';
import 'package:vision/glue/env.dart';
import 'package:vision/glue/runtime/local/dynamic/dynamic_local_app.dart';
import 'package:vision_3d/scene_module.dart';

Future<Widget> makeVision3dApp() async {
  final path = Platform.environment['GLUE_PATH'] ?? '';
  return makeDynamicLocalApp(
    title: 'Vision 3D',
    base: envFromModules([sceneModule]).addAll(visionEnv),
    codePath: path,
  );
}
