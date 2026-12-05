import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:vision/glue/media/glue_media_player.dart';
import 'package:vision/media/media_provider.dart';
import 'package:vision/widgets/media/video_player.dart';

final Ir mediaPlayer = IrNativeFunc(_createPlayer);
final Ir mediaPlay = IrNativeFunc(_playerAction((player) => player.play()));
final Ir mediaPause = IrNativeFunc(_playerAction((player) => player.pause()));
final Ir mediaStop = IrNativeFunc(_playerAction((player) => player.stop()));
final Ir mediaVideoPlayer = IrNativeFunc(_videoPlayer);

Eval<Ir> _createPlayer(Ir ir) {
  final provider = to<MediaProvider>(ir);
  if (provider == null) {
    return throwError(
      wrongArgumentType(['MediaProvider required for media player']),
    );
  }
  return Eval.pure(IrNativeValue(Value(GlueMediaPlayer(provider))));
}

Eval<Ir> Function(Ir) _playerAction(void Function(GlueMediaPlayer) action) =>
    (Ir ir) {
      final player = to<GlueMediaPlayer>(ir);
      if (player == null) {
        return throwError(wrongArgumentType(['MediaPlayer required']));
      }
      action(player);
      return Eval.pure(IrVoid());
    };

Eval<Ir> _videoPlayer(Ir ir) {
  final player = to<GlueMediaPlayer>(ir);
  if (player == null) {
    return throwError(
      wrongArgumentType(['MediaPlayer required for video player']),
    );
  }
  return Eval.pure(IrNativeValue(Value(VideoPlayer(player: player))));
}
