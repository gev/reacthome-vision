import 'package:flutter/foundation.dart';
import 'package:glue/either.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/lib/builtin.dart';
import 'package:glue/module.dart';
import 'package:glue/module/import.dart';
import 'package:glue/module/registration.dart';
import 'package:glue/module/registry.dart';
import 'package:glue/runtime.dart';
import 'package:vision/util/logger.dart';

typedef ModuleExpr = ({String name, Ir expr});

abstract class ReactiveRuntime extends ChangeNotifier {
  final Logger log;

  ReactiveRuntime({required this.log}) {
    _preloadModules();
  }

  void _preloadModules() async {
    var registered = false;
    final modules = await preloadModules();
    for (final module in modules) {
      final registeredModule = registerDeclaration(module.expr);
      if (registeredModule != null) {
        registered = true;
      }
    }
    if (registered) {
      _notifyListeners();
    }
  }

  Runtime get runtime;

  void loadModule(String name);

  Future<Iterable<ModuleExpr>> preloadModules();

  bool tryRegisterModule(ModuleExpr module) {
    final registeredModule = registerDeclaration(module.expr);
    if (registeredModule == null) return false;
    return refreshModule(registeredModule);
  }

  @protected
  bool refreshModule(RegisteredModule module) {
    if (!_cacheModule(module)) return false;
    _notifyListeners();
    return true;
  }

  bool _isDisposed = false;

  void _notifyListeners() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @protected
  RegisteredModule? registerDeclaration(Ir expr, {String? expectedName}) {
    switch (parseModule(expr)) {
      case Left(value: final error):
        log.error(error);
        return null;
      case Right(value: final module):
        if (expectedName != null && module.name != expectedName) {
          log.error('Expected module $expectedName, received ${module.name}');
          return null;
        }
        reregisterModule(runtime.registry, module);
        return module;
    }
  }

  bool _cacheModule(RegisteredModule module) {
    final res = runEval(
      cacheImportedModule(module),
      runtime.copyWith(env: envFromModule(builtinModule)),
    );

    switch (res) {
      case Left(value: final error):
        log.error(error);
        return false;
      default:
        return true;
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
