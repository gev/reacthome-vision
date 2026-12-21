import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:glue/ir.dart';
import 'package:vision/glue/runtime/scope.dart';
import 'package:vision/glue/widgets/evaluate_widget.dart';
import 'package:vision/glue/widgets/frame_evaluation.dart';

class GlueAwait extends StatefulWidget {
  final List<ValueNotifier> notifiers;
  final Ir lambda;
  final bool isList;

  const GlueAwait({
    required this.notifiers,
    required this.lambda,
    required this.isList,
    super.key,
  });

  @override
  State<GlueAwait> createState() => _GlueAwaitState();
}

class _GlueAwaitState extends State<GlueAwait> {
  List<Ir>? _snapshot;
  Widget? _child;
  late final _frame = FrameEvaluation((_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(GlueAwait oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.notifiers, widget.notifiers) ||
        oldWidget.isList != widget.isList ||
        oldWidget.lambda != widget.lambda) {
      _stop(oldWidget);
      _start();
    }
  }

  void _start() {
    _child = null;
    _snapshot = _readReady();
    if (_snapshot == null) {
      for (final state in widget.notifiers) {
        state.addListener(_onValue);
      }
    }
  }

  List<Ir>? _readReady() {
    final values = widget.notifiers.map((state) => toIr(state.value)).toList();
    return values.every(exists) ? values : null;
  }

  void _stop(GlueAwait source) {
    _frame.cancel();
    if (_snapshot != null) return;
    for (final state in source.notifiers) {
      state.removeListener(_onValue);
    }
  }

  void _onValue() {
    final values = _readReady();
    if (values == null) return;
    // Freeze the first complete result before another update in this frame.
    _stop(widget);
    _snapshot = values;
    _frame.request();
  }

  @override
  Widget build(BuildContext context) {
    final values = _snapshot;
    if (values == null) return const SizedBox.shrink();
    return _child ??=
        evaluateWidget(
          context,
          Scope.of(context),
          widget.lambda,
          widget.isList ? [IrList(values)] : values,
        ) ??
        const SizedBox.shrink();
  }

  @override
  void dispose() {
    _stop(widget);
    super.dispose();
  }
}
