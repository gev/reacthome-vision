import 'package:flutter_test/flutter_test.dart';
import 'package:glue/env.dart';
import 'package:glue/ir.dart';
import 'package:glue/runtime.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/runtime/reactive_runtime.dart';
import 'package:vision/glue/runtime/scope.dart';
import 'package:vision/routes/overlay_dismissible_route.dart';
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

void main() {
  for (final direction in [-1.0, 1.0]) {
    testWidgets('dismisses at the vertical threshold in direction $direction', (
      tester,
    ) async {
      final navigator = await _openRoute(tester);
      final gesture = await tester.startGesture(const Offset(400, 300));
      await gesture.moveBy(Offset(0, direction * 30));
      await tester.pump();
      expect(navigator.canPop(), isTrue);
      await gesture.moveBy(Offset(0, direction * 80));
      await tester.pump();
      final card = tester.getCenter(find.byType(Card));
      expect((card.dy - 300) * direction, greaterThan(0));
      expect(navigator.canPop(), isTrue);
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(navigator.canPop(), isFalse);
    });
  }

  testWidgets('foreground taps and background swipes stay open', (
    tester,
  ) async {
    final navigator = await _openRoute(tester);
    expect(find.byType(Hero), findsNothing);
    await tester.tapAt(const Offset(400, 300));
    await tester.pumpAndSettle();
    expect(navigator.canPop(), isTrue);
    await tester.dragFrom(const Offset(20, 20), const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(navigator.canPop(), isTrue);
    await tester.dragFrom(const Offset(400, 300), const Offset(100, 0));
    await tester.pumpAndSettle();
    expect(navigator.canPop(), isTrue);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(navigator.canPop(), isFalse);
  });

  testWidgets('separate short drags do not accumulate', (tester) async {
    final navigator = await _openRoute(tester);
    for (var i = 0; i < 3; i++) {
      await tester.dragFrom(const Offset(400, 300), const Offset(0, 30));
      await tester.pumpAndSettle();
      expect(navigator.canPop(), isTrue);
      expect(tester.getCenter(find.byType(Card)), const Offset(400, 300));
    }
  });
}

Future<NavigatorState> _openRoute(WidgetTester tester) async {
  final runtime = _Runtime();
  addTearDown(runtime.dispose);
  final navigatorKey = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    Scope(
      log: runtime.log,
      reactiveRuntime: runtime,
      child: MaterialApp(
        navigatorKey: navigatorKey,
        home: const SizedBox.expand(),
      ),
    ),
  );
  final navigator = navigatorKey.currentState!;
  navigator.push(
    makeOverlayDismissibleRouteBuilder(
      key: GlobalKey(),
      screen: IrNativeValue(Value(const SizedBox(width: 200, height: 200))),
      opacity: 0.5,
      elevation: 24,
      duration: const Duration(milliseconds: 300),
      threshold: 80,
      env: runtime.runtime.env,
      settings: const RouteSettings(),
    ),
  );
  await tester.pumpAndSettle();
  return navigator;
}
