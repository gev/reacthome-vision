import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/module.dart';
import 'package:music/music.dart';
import 'package:vision/glue/runtime/scope.dart';
import 'package:vision/glue/widgets/evaluate_widget.dart';

import 'roll.dart';
import 'soundfont.dart';

typedef OpenOutput = Future<ScoreOutput> Function(Score);

ModuleInfo playerModule({OpenOutput open = SoundFontOutput.open}) =>
    nativeModule('music.player', [
      (
        'music-player',
        IrNativeFunc((arg) {
          if (arg is IrObject) {
            final score = to<Score>(arg.properties['score']);
            final builder = arg.properties['builder'];
            if (score != null && builder != null && isCallable(builder)) {
              return Eval.pure(toIr(_Player(score, builder, open)));
            }
          }
          return throwError(
            wrongArgumentType(['Expected :score and :builder']),
          );
        }),
      ),
    ]);

class _Player extends StatefulWidget {
  const _Player(this.score, this.builder, this.open);
  final Score score;
  final Ir builder;
  final OpenOutput open;

  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  static const _colors = [
    Color(0xff3f76cf),
    Color(0xffaf69cc),
    Color(0xff28876b),
    Color(0xffd68525),
    Color(0xff5964bd),
    Color(0xffc24b66),
    Color(0xff148b9c),
  ];

  ScoreOutput? _output;
  StreamSubscription<void>? _changes;
  Future<void> _pending = Future.value();
  String? _error;
  bool _loading = false;

  Future<void> _close() async {
    final output = _output;
    final changes = _changes;
    _output = null;
    _changes = null;
    // Cancel notifications immediately and release voices without waiting for
    // stream cleanup. A cleanup error must not block opening the next score.
    try {
      await Future.wait([
        if (changes != null) changes.cancel(),
        if (output != null) output.dispose(),
      ]);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'music_app',
          context: ErrorDescription('while releasing a score'),
        ),
      );
    }
  }

  @override
  void didUpdateWidget(_Player old) {
    super.didUpdateWidget(old);
    if (widget.score == old.score) return;
    _error = null;
    _loading = false;
    _pending = _pending.then((_) => _close()).whenComplete(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _command(String action) {
    final score = widget.score;
    // Serialize commands with loading and teardown, including across Glue edits.
    _pending = _pending.then((_) async {
      if (!mounted || widget.score != score) return;
      try {
        _error = null;
        if (_output == null) {
          if (action == 'stop') return;
          setState(() => _loading = true);
          final next = await widget.open(score);
          if (!mounted || widget.score != score) {
            await next.dispose();
            return;
          }
          _output = next;
          _changes = next.changes.listen((_) => _refresh());
        }
        final output = _output!;
        switch (action) {
          case 'toggle':
            await (output.playing ? output.pause() : output.play());
          case 'stop':
            await output.stop();
          case 'back':
          case 'forward':
            final bar = Duration(
              microseconds: (240000000 / score.tempo).round(),
            );
            final target = action == 'back'
                ? output.position - bar
                : output.position + bar;
            await output.seek(target.isNegative ? Duration.zero : target);
        }
      } catch (e) {
        if (mounted && widget.score == score) _error = e.toString();
        await _close();
      } finally {
        if (mounted && widget.score == score) {
          setState(() => _loading = false);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final score = widget.score;
    final output = _output;
    final playing = output?.playing ?? false;
    final paused = output?.paused ?? false;
    final time = score.duration.inSeconds;
    final length = '${time ~/ 60}:${(time % 60).toString().padLeft(2, '0')}';
    final state = IrObject({
      'title': toIr(score.title),
      'info': toIr(
        '${score.tempo} BPM   ·   4/4   ·   $length   ·   ${score.parts.length} tracks',
      ),
      'tracks': IrList([
        for (final (i, part) in score.parts.indexed)
          IrObject({
            'name': toIr(part.name),
            'roll': toIr(
              PhraseRoll(
                part,
                score.length,
                _colors[i % _colors.length],
                height: score.parts.length > 4 ? 44 : 104,
              ),
            ),
          }),
      ]),
      'label': toIr(
        _loading
            ? 'Loading…'
            : playing
            ? 'Pause'
            : paused
            ? 'Resume'
            : 'Play',
      ),
      'status': toIr(
        _error ??
            (_loading
                ? 'Loading…'
                : playing
                ? 'Playing'
                : paused
                ? 'Paused'
                : 'Ready'),
      ),
      'command': IrNativeFunc((action) {
        if (action is! IrString ||
            !const {
              'toggle',
              'stop',
              'back',
              'forward',
            }.contains(action.value)) {
          return throwError(wrongArgumentType(['Unknown player command']));
        }
        _command(action.value);
        return Eval.pure(IrVoid());
      }),
    });
    final controls =
        evaluateWidget(context, Scope.of(context), widget.builder, [state]) ??
        const Text('Unable to build the music controls');
    if (_error == null) return controls;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [controls, Text(_error!)],
    );
  }

  @override
  void dispose() {
    unawaited(_pending.then((_) => _close()));
    super.dispose();
  }
}
