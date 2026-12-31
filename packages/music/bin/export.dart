import 'dart:io';

import 'package:music/composition.dart';
import 'package:music/music.dart';

Future<void> main(List<String> args) async {
  if (args.length != 2 || !args.last.toLowerCase().endsWith('.mid')) {
    stderr.writeln('Usage: dart run music:export composition.glue output.mid');
    exitCode = 64;
    return;
  }
  try {
    final score = readComposition(await File(args.first).readAsString());
    final midi = encodeMidi(score);
    await File(args.last).writeAsBytes(midi, flush: true);
    stdout.writeln(
      '${score.title} · ${score.parts.length} parts · ${score.tempo} BPM → ${args.last}',
    );
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 65;
  } on FileSystemException catch (error) {
    stderr.writeln(error);
    exitCode = 74;
  }
}
