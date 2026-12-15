import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/runtime/app.dart';
import 'package:vision/glue/runtime/scope.dart';
import 'package:vision/widgets/vision_app.dart';
import 'package:vision_3d/scene_runtime.dart';

Future<Widget> makeVision3dApp() async {
  final path = Platform.environment['GLUE_PATH'] ?? '';
  if (path.isEmpty || !await Directory(path).exists()) {
    return const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: Text('Set GLUE_PATH to an existing Glue directory')),
    );
  }
  final store = DiscoveryStore();
  await App.init(store);
  return _SceneApp(store, path);
}

class _SceneApp extends StatefulWidget {
  const _SceneApp(this.store, this.path);
  final DiscoveryStore store;
  final String path;

  @override
  State<_SceneApp> createState() => _SceneAppState();
}

class _SceneAppState extends State<_SceneApp> {
  late final driver = createSceneOrchestrator(
    path: App.appRoot,
    codePath: Directory(widget.path).absolute.path,
    discoveryStore: widget.store,
  );

  @override
  Widget build(BuildContext context) => Scope(
    log: driver.log,
    reactiveRuntime: driver.reactiveRuntime,
    child: const VisionApp(title: 'Vision 3D'),
  );

  @override
  void dispose() {
    driver.dispose();
    widget.store.dispose();
    super.dispose();
  }
}
