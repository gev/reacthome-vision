import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/env.dart';
import 'package:vision/glue/runtime/local/dynamic/dynamic_local_app.dart';
import 'package:vision/glue/runtime/local/static/static_local_app.dart';
import 'package:vision/persistent/raw_db.dart';

Future<void> closeFlowDatabases() => RawDb.closeAll();

Future<Widget> makeFlowApp({
  Color? seedColor,
  DynamicSchemeVariant? dynamicSchemeVariant,
  VisualDensity? visualDensity,
}) {
  final codePath = Platform.environment['GLUE_PATH'];
  return codePath != null
      ? makeDynamicLocalApp(
          title: 'Flow',
          base: visionEnv,
          seedColor: seedColor,
          dynamicSchemeVariant: dynamicSchemeVariant,
          visualDensity: visualDensity,
          codePath: codePath,
        )
      : makeStaticLocalApp(
          title: 'Flow',
          base: visionEnv,
          seedColor: seedColor,
          dynamicSchemeVariant: dynamicSchemeVariant,
          visualDensity: visualDensity,
          package: 'flow/glue',
        );
}
