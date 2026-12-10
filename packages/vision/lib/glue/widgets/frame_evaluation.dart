import 'package:flutter/scheduler.dart';

/// Combines pending requests and remembers if any require an unconditional run.
class FrameEvaluation {
  final void Function(bool force) evaluate;
  int? _callbackId;
  bool _force = false;

  FrameEvaluation(this.evaluate);

  void request({bool force = false}) {
    _force |= force;
    _callbackId ??= SchedulerBinding.instance.scheduleFrameCallback((_) {
      _callbackId = null;
      final forceEvaluation = _force;
      _force = false;
      evaluate(forceEvaluation);
    });
  }

  void cancel() {
    final id = _callbackId;
    if (id != null) SchedulerBinding.instance.cancelFrameCallbackWithId(id);
    _callbackId = null;
    _force = false;
  }
}
