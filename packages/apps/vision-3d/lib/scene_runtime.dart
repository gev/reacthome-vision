import 'dart:io';

import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/lib/canvas_module.dart';
import 'package:vision/glue/runtime/local/dynamic/dynamic_local_orchestrator.dart';
import 'package:vision_3d/scene_module.dart';

DynamicLocalOrchestrator createSceneOrchestrator({
  required Directory path,
  required String codePath,
  required DiscoveryStore discoveryStore,
}) {
  // Vision snapshots native definitions synchronously into its immutable env.
  // Limit the extension to this constructor, including on failure.
  final definitions = canvasModule.definitions;
  definitions.addAll(sceneModule.definitions);
  return DynamicLocalOrchestrator(
    path: path,
    codePath: codePath,
    discoveryStore: discoveryStore,
  );
}
