import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:glue/env.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/runtime.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/lib/state_module.dart';
import 'package:vision/glue/lib/then_module.dart';
import 'package:vision/glue/runtime/local/local_storage.dart';
import 'package:vision/glue/runtime/reactive_runtime.dart';
import 'package:vision/glue/runtime/scope.dart';
import 'package:vision/glue/stores/local_persistent_store.dart';
import 'package:vision/util/logger.dart';

class _Logger extends Logger {
  @override
  void log<M>(M message, {required String tag}) {}
}

class _Runtime extends ReactiveRuntime {
  _Runtime() : super(log: _Logger());

  @override
  final runtime = Runtime.initial(emptyEnv());

  @override
  void loadModule(String name) {}

  @override
  Future<Iterable<ModuleExpr>> preloadModules() async => [];
}

class _State extends ValueNotifier<Ir> {
  _State(super.value);
  bool get subscribed => hasListeners;
}

class _Store extends Fake implements LocalPersistentStore {}

class _Storage extends Fake implements LocalStorage {
  @override
  final localPersistentStore = _Store();
}

Ir _call(String name, Ir callback, Ir input) {
  final module = name == 'then' ? thenModule : localStateModule(_Storage());
  final function = module.definitions.singleWhere((e) => e.$1 == name).$2.value;
  return runEval(
    apply(function, [callback, input]),
    Runtime.initial(emptyEnv()),
  ).match((error) => throw error, (result) => result.$1);
}

void main() {
  test(
    'then calls back once after all futures resolve in input order',
    () async {
      final first = Completer<int>();
      final second = Completer<int>();
      final calls = <Ir>[];
      final callback = IrNativeFunc((value) {
        calls.add(value);
        return Eval.pure(IrVoid());
      });
      final result = _call(
        'then',
        callback,
        toIr([first.future, second.future]),
      );
      expect(result, isA<IrVoid>());
      second.complete(2);
      await Future<void>.delayed(Duration.zero);
      expect(calls, isEmpty);
      first.complete(1);
      await Future<void>.delayed(Duration.zero);
      expect(calls, [
        toIr([1, 2]),
      ]);
    },
  );

  testWidgets('await freezes the first available value before the frame', (
    tester,
  ) async {
    final runtime = _Runtime();
    addTearDown(runtime.dispose);
    final state = _State(IrVoid());
    final calls = <Ir>[];
    final builder = IrNativeFunc((value) {
      calls.add(value);
      return Eval.pure(toIr(const SizedBox()));
    });
    await tester.pumpWidget(
      Scope(
        log: runtime.log,
        reactiveRuntime: runtime,
        child: to<Widget>(_call('await', builder, toIr(state)))!,
      ),
    );
    state.value = IrInteger(0);
    expect(state.subscribed, isFalse);
    state.value = IrInteger(1);
    await tester.pump();
    expect(calls, [IrInteger(0)]);
  });

  testWidgets('await handles warm, pending, replaced and disposed inputs', (
    tester,
  ) async {
    final runtime = _Runtime();
    addTearDown(runtime.dispose);
    final calls = <Ir>[];
    final builder = IrNativeFunc((value) {
      calls.add(value);
      return Eval.pure(toIr(const SizedBox(key: ValueKey('ready'))));
    });
    Future<void> show(List<_State> states, {bool once = true}) =>
        tester.pumpWidget(
          Scope(
            log: runtime.log,
            reactiveRuntime: runtime,
            child: to<Widget>(
              _call(once ? 'await' : 'listen', builder, toIr(states)),
            )!,
          ),
        );
    final a = _State(IrString('cached'));
    final b = _State(IrVoid());
    await show([a]);
    expect(calls, hasLength(1));
    expect(a.subscribed, isFalse);
    await show([a, b]);
    expect(find.byKey(const ValueKey('ready')), findsNothing);
    b.value = IrString('');
    await tester.pump();
    expect(calls, hasLength(1));
    b.value = IrString('loaded');
    await tester.pump();
    expect(calls.last, IrList([a.value, b.value]));
    expect(a.subscribed || b.subscribed, isFalse);
    a.value = IrString('changed');
    await show([a, b]);
    await tester.pump();
    expect(calls, hasLength(2));
    await show([a, b], once: false);
    await tester.pump();
    expect(a.subscribed, isTrue);
    expect(calls, hasLength(3));
    b.value = IrVoid();
    await show([b]);
    expect(b.subscribed, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(b.subscribed, isFalse);
  });
}
