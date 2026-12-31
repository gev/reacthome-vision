import 'package:flutter/widgets.dart';
import 'package:glue/module.dart';
import 'package:music/module.dart';
import 'package:music/parser.dart';
import 'package:vision/glue/env.dart';
import 'package:vision/glue/runtime/local/dynamic/dynamic_local_app.dart';
import 'package:vision/glue/runtime/local/static/static_local_app.dart';

import 'src/editor.dart';
import 'src/player.dart';

Future<Widget> makeMusicApp({Future<String?> Function()? pickMidi}) async {
  final base = envFromModules([scoreModule, playerModule(pickMidi: pickMidi)])
      .addAll(visionEnv);
  final path = await editorRoot;
  if (path == null) {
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
    codePath: path,
    parser: musicParser,
  );
}
