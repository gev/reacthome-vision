import 'dart:io';
import 'dart:ui' as ui;

import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/module.dart';

/// Resolve the root link once. A Glue program can only select local images
/// indexed under this directory, never an arbitrary path passed to File.
Future<ModuleInfo> loadImageModule(String root) async {
  final images = <String, ui.Image>{};
  if (root.isNotEmpty) {
    final path = await Directory(root).resolveSymbolicLinks();
    final files = Directory(path).list(recursive: true, followLinks: false);
    final supported = RegExp(r'\.(jpe?g|png)$', caseSensitive: false);
    await for (final entity in files) {
      if (entity is! File || !supported.hasMatch(entity.path)) continue;
      final key = entity.path.substring(path.length + 1).replaceAll(
        Platform.pathSeparator, '/',
      );
      final codec = await ui.instantiateImageCodec(await entity.readAsBytes());
      try {
        images[key] = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    }
  }
  return nativeModule('vision.images', [
    (
      'texture-asset',
      IrNativeFunc((arg) {
        final image = arg is IrString ? images[arg.value] : null;
        if (image == null) {
          return throwError(wrongArgumentType(['Expected a local JPEG or PNG asset path']));
        }
        return Eval.pure(IrNativeValue(Value(image)));
      }),
    ),
  ]);
}
