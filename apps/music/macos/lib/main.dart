import 'package:flutter/widgets.dart';
import 'package:music_app/make_music_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(await makeMusicApp());
}
