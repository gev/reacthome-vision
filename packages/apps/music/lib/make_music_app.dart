import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:music/parser.dart';
import 'package:music_app/glue/env.dart';
import 'package:vision/glue/runtime/local/dynamic/dynamic_local_app.dart';
import 'package:vision/glue/runtime/local/static/static_local_app.dart';

Future<Widget> makeMusicApp() async {
  final base = musicEnv();
  final path = Platform.environment['GLUE_PATH'];
  if (path == null || path.isEmpty) {
    return makeStaticLocalApp(
      title: 'Music Glue',
      base: base,
      package: 'music_app/glue',
      parser: musicParser,
    );
  }
  return makeDynamicLocalApp(
    title: 'Music Glue',
    base: base,
    codePath: await Directory(path).resolveSymbolicLinks(),
    parser: musicParser,
  );
}
