import 'package:glue/env.dart';
import 'package:glue/parse.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/runtime/app.dart';
import 'package:vision/glue/runtime/local/static/static_local_scope.dart';
import 'package:vision/widgets/vision_app.dart';

Future<Widget> makeStaticLocalApp({
  required Env base,
  GlueParser? parser,
  required String title,
  required String package,
  Color? seedColor,
  DynamicSchemeVariant? dynamicSchemeVariant,
  VisualDensity? visualDensity,
}) async {
  final discoveryStore = DiscoveryStore();
  await App.init(discoveryStore);
  return makeStaticLocalScope(
    base: base,
    parser: parser,
    path: App.appRoot,
    package: package,
    discoveryStore: discoveryStore,
    child: VisionApp(
      title: title,
      seedColor: seedColor,
      dynamicSchemeVariant: dynamicSchemeVariant,
      visualDensity: visualDensity,
    ),
  );
}
