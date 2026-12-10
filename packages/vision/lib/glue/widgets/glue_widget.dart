import 'package:glue/context.dart';
import 'package:glue/env.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/extract.dart';
import 'package:vision/glue/runtime/scope.dart';
import 'package:vision/glue/widgets/frame_evaluation.dart';

class GlueWidget extends StatefulWidget {
  final Ir expression;
  final Env env;

  const GlueWidget({required this.expression, required this.env, super.key});

  @override
  State<GlueWidget> createState() => _GlueWidgetState();
}

class _GlueWidgetState extends State<GlueWidget> {
  Widget _cachedWidget = const SizedBox.shrink();

  // Caches to prevent duplicate evaluation cycles
  Env? _lastEnv;
  Ir? _lastEvaluatedExpression;

  late final _evaluation = FrameEvaluation(_evaluateFrame);

  void _queueRuntimeUpdate() => _evaluation.request(force: true);

  late final Scope _scope;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _scope = Scope.of(context);
      _scope.reactiveRuntime.addListener(_queueRuntimeUpdate);
      _run();
    } else {
      _queueRuntimeUpdate();
    }
  }

  @override
  void didUpdateWidget(GlueWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    _evaluation.request();
  }

  void _evaluateFrame(bool force) {
    // Guard against duplicate executions
    if (!force &&
        _lastEvaluatedExpression == widget.expression &&
        _lastEnv == widget.env) {
      return;
    }
    _run();
  }

  void _run() {
    _lastEvaluatedExpression = widget.expression;
    _lastEnv = widget.env;

    final evaluation = eval(widget.expression);
    final result = runEval(
      evaluation,
      _scope.reactiveRuntime.runtime.copyWith(
        env: widget.env,
        context: putToContext<BuildContext>(
          _scope.reactiveRuntime.runtime.context,
          context,
        ),
      ),
    );

    result.match(
      (err) {
        _scope.log.error(err);
      },
      (res) {
        if (mounted) {
          final (val, _) = res;
          final newWidget = extractLast<Widget>(val);
          if (newWidget == null) {
            _scope.log.error('${widget.expression} \n Widget required');
          } else {
            setState(() {
              _cachedWidget = newWidget;
            });
          }
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return _cachedWidget;
  }

  @override
  void dispose() {
    _evaluation.cancel();
    _scope.reactiveRuntime.removeListener(_queueRuntimeUpdate);
    super.dispose();
  }
}
