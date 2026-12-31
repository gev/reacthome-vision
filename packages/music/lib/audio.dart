import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/module.dart';
import 'package:music/music.dart';
import 'package:music/src/soundfont.dart';

export 'package:music/src/soundfont.dart';

typedef OpenOutput = Future<ScoreOutput> Function(Score score, String asset);

/// A soundfont is a function from an immutable score to a listenable player.
/// Rebuilding a view of the same score preserves its playback position.
ModuleInfo audioModule({
  OpenOutput open = SoundFontOutput.open,
}) => nativeModule('music.audio', [
  (
    'soundfont',
    IrNativeFunc((args) {
      final asset = args is IrObject ? args.properties['asset'] : null;
      if (asset is! IrString || asset.value.isEmpty) {
        return throwError(wrongArgumentType(['Expected a SoundFont :asset']));
      }
      final players = Expando<_Playback>();
      return Eval.pure(
        IrNativeFunc((arg) {
          final score = to<Score>(arg);
          if (score == null) {
            return throwError(wrongArgumentType(['Expected a score']));
          }
          final player = players[score] ??= _Playback(
            () => open(score, asset.value),
          );
          return Eval.pure(toIr(player));
        }),
      );
    }),
  ),
  ('audio-load', _command((p) => p.run())),
  ('audio-play', _command((p) => p.run((output) => output.play()))),
  ('audio-pause', _command((p) => p.run((output) => output.pause(), false))),
  ('audio-stop', _command((p) => p.stop())),
  ('audio-release', _command((p) => p.release())),
  (
    'audio-seek',
    _player(
      (player) => Eval.pure(
        IrNativeFunc((arg) {
          if (arg is! IrInteger || arg.value < 0) {
            return throwError(
              wrongArgumentType(['Expected nonnegative milliseconds']),
            );
          }
          final time = Duration(milliseconds: arg.value);
          return Eval.pure(toIr(player.run((output) => output.seek(time))));
        }),
      ),
    ),
  ),
]);

Ir _player(Eval<Ir> Function(_Playback) action) => IrNativeFunc((arg) {
  final player = to<_Playback>(arg);
  if (player == null) {
    return throwError(wrongArgumentType(['Expected a SoundFont player']));
  }
  return action(player);
});

Ir _command(Future<void> Function(_Playback) command) =>
    _player((player) => Eval.pure(toIr(command(player))));

typedef _Action = Future<void> Function(ScoreOutput);

IrObject _status({ScoreOutput? output, bool loading = false, Object? error}) =>
    IrObject({
      'playing': toIr(output?.playing ?? false),
      'paused': toIr(output?.paused ?? false),
      'loading': toIr(loading),
      if (error != null) 'error': toIr(error.toString()),
    });

class _Playback extends ValueNotifier<Ir> {
  _Playback(this._open) : super(_status());

  final Future<ScoreOutput> Function() _open;
  ScoreOutput? _output;
  StreamSubscription<void>? _changes;
  Future<void> _pending = Future.value();
  int _generation = 0;

  // Serialize the native operations. A release invalidates queued commands
  // immediately, even when the bank is still being decoded.
  Future<void> run([_Action? action, bool load = true]) {
    final generation = _generation;
    return _pending = _pending.then((_) async {
      if (generation != _generation) return;
      try {
        if (_output == null) {
          if (!load) return;
          value = _status(loading: true);
          final next = await _open();
          if (generation != _generation) {
            await next.dispose();
            return;
          }
          _output = next;
          _changes = next.changes.listen((_) {
            if (generation == _generation) value = _status(output: next);
          });
        }
        await action?.call(_output!);
        if (generation == _generation) value = _status(output: _output);
      } catch (error) {
        await _close();
        if (generation == _generation) value = _status(error: error);
      }
    });
  }

  Future<void> stop() =>
      _output == null ? release() : run((output) => output.stop(), false);

  Future<void> release() {
    _generation++;
    value = _status();
    return _pending = _pending.then((_) => _close());
  }

  Future<void> _close() async {
    final output = _output;
    final changes = _changes;
    _output = null;
    _changes = null;
    if (output == null) return;
    try {
      await Future.wait([
        if (changes != null) changes.cancel(),
        output.dispose(),
      ]);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'music',
          context: ErrorDescription('while releasing a score'),
        ),
      );
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    // Vision may detach and reattach the same listener during one rebuild.
    if (!hasListeners) {
      scheduleMicrotask(() {
        if (!hasListeners) unawaited(release());
      });
    }
  }
}
