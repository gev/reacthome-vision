import 'package:flutter/widgets.dart';
import 'package:vision_3d/make_vision_3d_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(await makeVision3dApp());
}
