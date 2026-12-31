import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:glue/env.dart';
import 'package:glue/parse.dart';
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/runtime/local/dynamic/dynamic_local_orchestrator.dart';
import 'package:vision/glue/runtime/scope.dart';

Widget makeDynamicLocalScope({
  required Env base,
  GlueParser? parser,
  required Directory path,
  required String codePath,
  required DiscoveryStore discoveryStore,
  required Widget child,
  Key? key,
}) {
  final orchestrator = DynamicLocalOrchestrator(
    base: base,
    parser: parser,
    path: path,
    codePath: codePath,
    discoveryStore: discoveryStore,
  );
  return Scope(
    key: key,
    log: orchestrator.log,
    reactiveRuntime: orchestrator.reactiveRuntime,
    child: child,
  );
}
