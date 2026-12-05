import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:vision/media/media_player.dart';
import 'package:vision/media/media_provider.dart';
import 'package:vision/widgets/media/video_player.dart';

final Ir mediaPlayer = IrNativeFunc(_createPlayer);
final Ir mediaPlayerPlay = IrNativeFunc(_playerAction((player) => player.play()));
final Ir mediaPlayerPause = IrNativeFunc(_playerAction((player) => player.pause()));
final Ir mediaPlayerStop = IrNativeFunc(_playerAction((player) => player.stop()));
final Ir mediaPlayerSnapshot = IrNativeFunc(_playerSnapshot);
final Ir mediaVideoPlayer = IrNativeFunc(_videoPlayer);

Eval<Ir> _createPlayer(Ir ir) {
  final provider = to<MediaProvider>(ir);
  if (provider == null) {
    return throwError(
      wrongArgumentType(['MediaProvider required for media player']),
    );
  }
  return Eval.pure(IrNativeValue(Value(MediaPlayer(provider: provider))));
}

Eval<Ir> Function(Ir) _playerAction(void Function(MediaPlayer) action) =>
    (Ir ir) {
      final player = to<MediaPlayer>(ir);
      if (player == null) {
        return throwError(wrongArgumentType(['MediaPlayer required']));
      }
      action(player);
      return Eval.pure(IrVoid());
    };

Eval<Ir> _playerSnapshot(Ir ir) {
  final player = to<MediaPlayer>(ir);
  if (player == null) {
    return throwError(wrongArgumentType(['MediaPlayer required']));
  }
  final state = player.value;
  return Eval.pure(
    IrObject({
      'status': IrString(state.status.name),
      'has-audio': IrBool(state.hasAudio),
      'has-video': IrBool(state.hasVideo),
      'video-width': state.videoSize == null
          ? IrVoid()
          : IrFloat(state.videoSize!.width),
      'video-height': state.videoSize == null
          ? IrVoid()
          : IrFloat(state.videoSize!.height),
      'texture-id': state.textureId == null
          ? IrVoid()
          : IrInteger(state.textureId!),
      'error': state.error == null
          ? IrVoid()
          : IrString(state.error.toString()),
    }),
  );
}

Eval<Ir> _videoPlayer(Ir ir) {
  final player = to<MediaPlayer>(ir);
  if (player == null) {
    return throwError(
      wrongArgumentType(['MediaPlayer required for video player']),
    );
  }
  return Eval.pure(IrNativeValue(Value(VideoPlayer(player: player))));
}
