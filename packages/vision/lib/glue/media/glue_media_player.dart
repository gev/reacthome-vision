import 'package:glue/ir.dart';
import 'package:vision/media/media_player.dart';
import 'package:vision/media/media_provider.dart';

class GlueMediaPlayer extends FvpMediaPlayer<Ir> {
  GlueMediaPlayer(MediaProvider provider)
    : super(provider: provider, initialValue: IrVoid());

  @override
  Ir mapState(MediaPlayerState state) {
    final size = state.videoSize;
    return IrObject({
      'status': toIr(state.status.name),
      'has-audio': toIr(state.hasAudio),
      'has-video': toIr(state.hasVideo),
      'video-size': size == null
          ? IrVoid()
          : IrObject({'width': toIr(size.width), 'height': toIr(size.height)}),
      'error': toIr(state.error?.toString()),
    });
  }
}
