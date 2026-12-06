import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:vision/glue/media/glue_media_player.dart';
import 'package:vision/media/media_provider.dart';
import 'package:vision/widgets/media/video_player.dart';

final Ir mediaPlayer = IrNativeFunc(_createPlayer);
final Ir mediaPlay = IrNativeFunc(_playerAction((player) => player.play()));
final Ir mediaPause = IrNativeFunc(_playerAction((player) => player.pause()));
final Ir mediaStop = IrNativeFunc(_playerAction((player) => player.stop()));
final Ir mediaLoop = IrNativeFunc(_setPlayerLoop);
final Ir mediaVolume = IrNativeFunc(_setPlayerVolume);
final Ir mediaVideoPlayer = IrNativeFunc(_videoPlayer);

Eval<Ir> _createPlayer(Ir ir) {
  final properties = WidgetProperties(ir);
  final provider = properties.getValue<MediaProvider>('media');
  if (provider == null) {
    return throwError(
      wrongArgumentType(['Property `media` required for media player']),
    );
  }
  final loop = properties.getBool('loop') ?? false;
  final volumeValue = properties.get('volume');
  final volume = volumeValue == null ? 1.0 : properties.getDouble('volume');
  if (volume == null || !_isValidVolume(volume)) {
    return throwError(wrongArgumentType(['Volume must be between 0 and 1']));
  }
  return Eval.pure(
    IrNativeValue(
      Value(GlueMediaPlayer(provider: provider, loop: loop, volume: volume)),
    ),
  );
}

Eval<Ir> _setPlayerVolume(Ir ir) {
  final properties = WidgetProperties(ir);
  final player = properties.getValue<GlueMediaPlayer>('player');
  if (player == null) {
    return throwError(wrongArgumentType(['Property `player` required']));
  }
  final volume = properties.getDouble('volume');
  if (volume == null || !_isValidVolume(volume)) {
    return throwError(wrongArgumentType(['Volume must be between 0 and 1']));
  }
  player.setVolume(volume);
  return Eval.pure(IrVoid());
}

Eval<Ir> _setPlayerLoop(Ir ir) {
  final properties = WidgetProperties(ir);
  final player = properties.getValue<GlueMediaPlayer>('player');
  if (player == null) {
    return throwError(wrongArgumentType(['Property `player` required']));
  }
  final loop = properties.getBool('loop');
  if (loop == null) {
    return throwError(wrongArgumentType(['Property `loop` must be a boolean']));
  }
  player.setLoop(loop);
  return Eval.pure(IrVoid());
}

bool _isValidVolume(double volume) =>
    volume.isFinite && volume >= 0 && volume <= 1;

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
