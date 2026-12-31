import 'package:glue/env.dart';
import 'package:glue/module.dart';
import 'package:music/audio.dart';
import 'package:music/module.dart';
import 'package:music_app/glue/lib/widgets_module.dart';
import 'package:vision/glue/env.dart';

Env musicEnv({OpenOutput open = SoundFontOutput.open}) =>
    envFromModules([scoreModule, audioModule(open: open), widgetsModule])
        .addAll(visionEnv);
