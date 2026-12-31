import 'package:glue/compile.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/lib/bool.dart';
import 'package:glue/lib/builtin.dart';
import 'package:glue/lib/list.dart';
import 'package:glue/lib/math/arithmetic.dart';
import 'package:glue/module.dart';
import 'package:glue/module/import.dart';
import 'package:glue/module/registration.dart';
import 'package:glue/module/registry.dart';
import 'package:glue/runtime.dart';
import 'package:music/module.dart';
import 'package:music/music.dart';
import 'package:music/parser.dart';

/// Evaluate a standalone Glue module with a single export, or an explicit `piece`.
Score readComposition(String source) {
  final expression = musicParser
      .parse(source)
      .match((e) => throw FormatException(e.message), compile);
  final module = parseModule(expression)
      .match((message) => throw FormatException(message), (value) => value);
  final runtime = Runtime.initial(
    envFromModules([
      builtinModule,
      boolModule,
      listModule,
      arithmeticModule,
      scoreModule,
    ]),
  );
  reregisterModule(runtime.registry, module);
  final name = module.exports.length == 1 ? module.exports.single : 'piece';
  return runEval(
    importModule(module.name).bind((_) => eval(IrSymbol(name))),
    runtime,
  ).match(
    (e) => throw FormatException(e.toString()),
    (pair) =>
        to<Score>(pair.$1) ??
        (throw const FormatException(
          'Export a single score or a score named piece',
        )),
  );
}
