import 'dart:async';

import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/module.dart';
import 'package:material_ui/material_ui.dart';
import 'package:music/music.dart';
import 'package:vision/glue/runtime/scope.dart';
import 'package:vision/glue/widgets/evaluate_widget.dart';

import 'piece.dart';
import 'roll.dart';
import 'soundfont.dart';

export 'piece.dart' show OpenOutput, MidiPicker;

ModuleInfo playerModule({
  OpenOutput open = SoundFontOutput.open,
  MidiPicker? pickMidi,
}) => nativeModule('music.player', [
  (
    'music-player',
    IrNativeFunc((arg) {
      if (arg is IrObject) {
        final score = to<Score>(arg.properties['score']);
        final builder = arg.properties['builder'];
        if (score != null && builder != null && isCallable(builder)) {
          final choices = arg.properties['alternatives'] ?? IrList([]);
          if (choices is IrList) {
            final scores = [score];
            for (final item in choices.elements) {
              final extra = to<Score>(item);
              if (extra == null) {
                return throwError(
                  wrongArgumentType(['Expected a list of scores']),
                );
              }
              scores.add(extra);
            }
            return Eval.pure(toIr(_Player(scores, builder, open, pickMidi)));
          }
        }
      }
      return throwError(wrongArgumentType(['Expected :score and :builder']));
    }),
  ),
]);

class _Player extends StatefulWidget {
  const _Player(this.scores, this.builder, this.open, this.pickMidi);
  final List<Score> scores;
  final MidiPicker? pickMidi;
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
    Color(0xffad8659),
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

  int _index = 0;
  late Piece _piece = Piece.fromScore(widget.scores.first, widget.open);
  final _files = <String, Piece>{};
  String? _path;

  @override
  void didUpdateWidget(_Player old) {
    super.didUpdateWidget(old);
    if (_path != null) return;
    if (_index >= widget.scores.length) _index = 0;
    final score = widget.scores[_index];
    if (score != old.scores[_index]) {
      _replace(Piece.fromScore(score, widget.open));
    }
  }

  void _replace(Piece next) {
    _piece = next;
    _error = null;
    _loading = false;
    _pending = _pending.then((_) => _close()).whenComplete(_refresh);
  }

  Future<void> _select(int index) async {
    if (index < 0) {
      try {
        final path = await widget.pickMidi!();
        if (path == null || !mounted) return;
        final piece = await Piece.readMidi(path);
        if (!mounted) return;
        setState(() {
          _files[path] = piece;
          _path = path;
          _replace(piece);
        });
      } catch (e) {
        if (mounted) setState(() => _error = 'Cannot open MIDI file. $e');
      }
    } else if (index < widget.scores.length) {
      if (_path == null && index == _index) return;
      setState(() {
        _path = null;
        _index = index;
        _replace(Piece.fromScore(widget.scores[index], widget.open));
      });
    } else {
      final path = _files.keys.elementAt(index - widget.scores.length);
      if (path == _path) return;
      setState(() {
        _path = path;
        _replace(_files[path]!);
      });
    }
  }

  Widget _selector(BuildContext context) {
    final theme = Theme.of(context);
    final titles = [
      for (final score in widget.scores) score.title,
      for (final piece in _files.values) piece.title,
    ];
    final current = _path == null
        ? _index
        : widget.scores.length + _files.keys.toList().indexOf(_path!);
    return PopupMenuButton<int>(
      tooltip: 'Choose composition',
      position: PopupMenuPosition.under,
      onSelected: _select,
      itemBuilder: (_) => [
        for (final (i, title) in titles.indexed)
          PopupMenuItem(
            value: i,
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: i == current
                      ? Icon(
                          Icons.check_rounded,
                          color: theme.colorScheme.primary,
                          size: 20,
                        )
                      : null,
                ),
                Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
        if (widget.pickMidi != null) ...[
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: -1,
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Icon(Icons.folder_open_rounded, size: 20),
                ),
                Text('Open MIDI…'),
              ],
            ),
          ),
        ],
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              _piece.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.headlineLarge,
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            Icons.expand_more_rounded,
            color: theme.colorScheme.primary,
            size: 28,
          ),
        ],
      ),
    );
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _command(String action) {
    final score = _piece;
    // Serialize commands with loading and teardown, including across Glue edits.
    _pending = _pending.then((_) async {
      if (!mounted || _piece != score) return;
      try {
        _error = null;
        if (_output == null) {
          if (action == 'stop') return;
          setState(() => _loading = true);
          final next = await score.open();
          if (!mounted || _piece != score) {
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
              microseconds:
                  (240000000 * score.meter.length.toDouble() / score.tempo)
                      .round(),
            );
            final target = action == 'back'
                ? output.position - bar
                : output.position + bar;
            await output.seek(target.isNegative ? Duration.zero : target);
        }
      } catch (e) {
        if (mounted && _piece == score) _error = e.toString();
        await _close();
      } finally {
        if (mounted && _piece == score) {
          setState(() => _loading = false);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final score = _piece;
    final output = _output;
    final playing = output?.playing ?? false;
    final paused = output?.paused ?? false;
    final time = score.duration.inSeconds;
    final length = '${time ~/ 60}:${(time % 60).toString().padLeft(2, '0')}';
    final state = IrObject({
      'title': toIr(score.title),
      if (widget.scores.length > 1 || widget.pickMidi != null)
        'selector': toIr(_selector(context)),
      'info': toIr(
        '${score.tempo} BPM   ·   ${score.meter}   ·   $length   ·   ${score.lanes.length} tracks',
      ),
      'tracks': IrList([
        for (final (i, part) in score.lanes.indexed)
          IrObject({
            'name': toIr(part.name),
            'roll': toIr(
              PhraseRoll(
                part,
                score.quarters,
                score.meter,
                _colors[i % _colors.length],
                height: score.lanes.length > 4 ? 44 : 104,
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
      if (_error != null) 'error': toIr(_error!),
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
    return evaluateWidget(context, Scope.of(context), widget.builder, [
          state,
        ]) ??
        const Text('Unable to build the music controls');
  }

  @override
  void dispose() {
    unawaited(_pending.then((_) => _close()));
    super.dispose();
  }
}
