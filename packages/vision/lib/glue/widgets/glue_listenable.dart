import 'package:flutter/foundation.dart';
import 'package:glue/context.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/extract.dart';
import 'package:vision/glue/runtime/scope.dart';
import 'package:vision/glue/widgets/frame_evaluation.dart';

class GlueListenable extends StatefulWidget {
  final List<ValueNotifier> _notifiers;
  final Ir _lambda;
  final bool _isList;

  const GlueListenable({
    required this._notifiers,
    required this._lambda,
    required this._isList,
    super.key,
  });

  @override
  State<GlueListenable> createState() => _GlueListenableState();
}

class _GlueListenableState extends State<GlueListenable> {
  Widget _cachedWidget = const SizedBox.shrink();

  // Caches to prevent duplicate evaluation cycles
  Ir? _lastEvaluatedLambda;
  List _lastEvaluatedValues = [];

  late final _evaluation = FrameEvaluation(_evaluateFrame);

  void _queueRuntimeUpdate() => _evaluation.request(force: true);

  late final Scope _scope;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    for (final notifier in widget._notifiers) {
      notifier.addListener(_queueValueUpdate);
    }
  }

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
  void didUpdateWidget(GlueListenable oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Manage notifier subscription lifecycle
    if (oldWidget._notifiers != widget._notifiers) {
      for (final notifier in oldWidget._notifiers) {
        notifier.removeListener(_queueValueUpdate);
      }
      for (final notifier in widget._notifiers) {
        notifier.addListener(_queueValueUpdate);
      }
    }
    _evaluation.request(force: oldWidget._isList != widget._isList);
  }

  void _queueValueUpdate() => _evaluation.request();

  void _evaluateFrame(bool force) {
    // Guard against duplicate executions
    if (!force &&
        _lastEvaluatedLambda == widget._lambda &&
        listEquals(_lastEvaluatedValues, _values)) {
      return;
    }
    _run();
  }

  List get _values =>
      widget._notifiers.map((notifier) => notifier.value).toList();

  Ir _toIr(ValueNotifier notifier) => toIr(notifier.value);

  void _run() {
    _lastEvaluatedLambda = widget._lambda;
    _lastEvaluatedValues = _values;

    final notifiers = widget._notifiers.map(_toIr).toList();
    final evaluation = apply(
      widget._lambda,
      widget._isList ? [IrList(notifiers)] : notifiers,
    );
    final result = runEval(
      evaluation,
      _scope.reactiveRuntime.runtime.copyWith(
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
          final newWidget = extractLast(val);
          if (newWidget == null) {
            _scope.log.error('Widget required');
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
    for (final notifier in widget._notifiers) {
      notifier.removeListener(_queueValueUpdate);
    }
    super.dispose();
  }
}
