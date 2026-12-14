import 'dart:io';

// The public Flutter barrel imports dart:ui, unavailable in build hooks.
// ignore: implementation_imports
import 'package:flutter3d_impeller/src/shader_bundle_build.dart';
import 'package:flutter3d_shaders/flutter3d_shaders.dart'
    show EngineBundleStamp;
import 'package:hooks/hooks.dart';

Future<void> main(List<String> args) => build(args, (input, output) async {
  final project = Directory.fromUri(input.packageRoot);
  final files = await compileShaders(project);
  for (final file in files) {
    output.dependencies.add(file);
  }
});

Future<List<Uri>> compileShaders(Directory project) async {
  // Build with this Flutter SDK, leaving the shared pub cache untouched.
  final scratch = Directory.fromUri(project.uri.resolve('.dart_tool/vision3d/'))
    ..createSync(recursive: true);
  final files = await buildShaderBundle(packageRoot: scratch);
  final target = File.fromUri(
    project.uri.resolve(EngineBundleStamp.projectAsset),
  );
  target.parent.createSync(recursive: true);
  await File.fromUri(scratch.uri.resolve(bundlePath)).copy(target.path);
  return files;
}
