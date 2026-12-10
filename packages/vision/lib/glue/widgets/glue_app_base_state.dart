import 'package:glue/context.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/app.dart';
import 'package:vision/glue/extract.dart';
import 'package:vision/glue/widgets/frame_evaluation.dart';
import 'package:vision/glue/widgets/glue_navigator_base_state.dart';

abstract class GlueAppBaseState<T extends StatefulWidget>
    extends GlueNavigatorBaseState<T> {
  App cachedApp = defaultApp;
  Ir? _lastEvaluatedExpression;
  bool _hasApp = false;
  late final _evaluation = FrameEvaluation(_evaluate);

  Ir get app;

  @override
  Routes get routes => cachedApp.routes;

  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      scope.reactiveRuntime.addListener(_invalidate);
    }
    _invalidate();
  }

  void _invalidate() => _requestEvaluation(force: true);

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_lastEvaluatedExpression != app) _requestEvaluation();
  }

  void _requestEvaluation({bool force = false}) {
    if (_hasApp) {
      _evaluation.request(force: force);
    } else {
      _evaluate(force);
    }
  }

  void _evaluate(bool force) {
    if (!force && _lastEvaluatedExpression == app) return;
    _lastEvaluatedExpression = app;

    final evaluation = eval(app);
    final result = runEval(
      evaluation,
      scope.reactiveRuntime.runtime.copyWith(
        context: putToContext<BuildContext>(
          scope.reactiveRuntime.runtime.context,
          context,
        ),
      ),
    );

    result.match((err) => scope.log.error(err), (res) {
      if (mounted) {
        final (val, _) = res;
        final newApp = extractLast<App>(val);
        if (newApp == null) {
          scope.log.error('$app \n App required');
        } else {
          setState(() {
            _hasApp = true;
            cachedApp = newApp;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _evaluation.cancel();
    scope.reactiveRuntime.removeListener(_invalidate);
    super.dispose();
  }
}
