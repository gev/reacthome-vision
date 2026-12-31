import 'package:glue/module.dart';
import 'package:music_app/glue/lib/widgets/piano_roll_track.dart';

final ModuleInfo widgetsModule = nativeModule('ui.music', [
  ('piano-roll-track', pianoRollTrack),
]);
