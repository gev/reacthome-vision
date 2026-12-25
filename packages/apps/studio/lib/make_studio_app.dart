import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/env.dart';
import 'package:vision/glue/runtime/live/direct/direct_live_app.dart';

Future<Widget> makeStudioApp() =>
    makeDirectLiveApp(title: 'Studio', base: visionEnv, url: 'ws://127.0.0.1');
