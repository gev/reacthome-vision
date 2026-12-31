import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:music_app/make_music_app.dart';

const _files = MethodChannel('net.reacthome.music/files');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    await makeMusicApp(pickMidi: () => _files.invokeMethod<String>('openMidi')),
  );
}
