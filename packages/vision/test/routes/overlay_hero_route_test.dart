import 'package:flutter_test/flutter_test.dart';
import 'package:glue/env.dart';
import 'package:glue/ir.dart';
import 'package:glue/runtime.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/runtime/reactive_runtime.dart';
import 'package:vision/glue/runtime/scope.dart';
import 'package:vision/routes/overlay_hero_route.dart';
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
    testWidgets(
      'dismisses on release past the threshold in direction $direction',
      (tester) async {
        final navigator = await _openRoute(tester);
        final gesture = await tester.startGesture(const Offset(400, 300));
        await gesture.moveBy(Offset(0, direction * 30));
        await tester.pump();
        expect(navigator.canPop(), isTrue);
        expect(
          tester.getCenter(find.byType(Card)).dy,
          closeTo(300 + direction * 30, 0.01),
        );
        await gesture.moveBy(Offset(0, direction * 80));
        await tester.pump();
        final card = tester.getCenter(find.byType(Card));
        expect((card.dy - 300) * direction, greaterThan(0));
        await tester.pump(const Duration(milliseconds: 300));
        expect(navigator.canPop(), isTrue);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(navigator.canPop(), isFalse);
      },
    );
  }

  for (final cancel in [false, true]) {
    testWidgets(
      'crossing threshold does not latch dismissal (cancel: $cancel)',
      (tester) async {
        final navigator = await _openRoute(tester);
        final gesture = await tester.startGesture(const Offset(400, 300));
        await gesture.moveBy(const Offset(0, 100));
        await tester.pumpAndSettle();
        expect(navigator.canPop(), isTrue);
        if (cancel) {
          await gesture.cancel();
        } else {
          await gesture.moveBy(const Offset(0, -70));
          await tester.pump();
          await gesture.up();
        }
        await tester.pumpAndSettle();
        expect(navigator.canPop(), isTrue);
        expect(tester.getCenter(find.byType(Card)), const Offset(400, 300));
      },
    );
  }

  testWidgets('foreground taps and background swipes stay open', (
    tester,
  ) async {
    final navigator = await _openRoute(tester);
    expect(find.byType(Hero), findsOneWidget);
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

  for (final cancel in [false, true]) {
    testWidgets('short drag returns to center (cancel: $cancel)', (
      tester,
    ) async {
      final navigator = await _openRoute(tester);
      final gesture = await tester.startGesture(const Offset(400, 300));
      await gesture.moveBy(const Offset(0, 40));
      await tester.pump();
      expect(tester.getCenter(find.byType(Card)).dy, closeTo(340, 0.01));
      if (cancel) {
        await gesture.cancel();
      } else {
        await gesture.up();
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final y = tester.getCenter(find.byType(Card)).dy;
      expect(y, greaterThan(300));
      expect(y, lessThan(340));
      await tester.pumpAndSettle();
      expect(navigator.canPop(), isTrue);
      expect(tester.getCenter(find.byType(Card)), const Offset(400, 300));
    });
  }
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
    makeOverlayHeroRouteBuilder(
      key: GlobalKey(),
      tag: 'test-hero',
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
