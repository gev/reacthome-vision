import 'package:glue/ir.dart';
import 'package:vision/media/media_player.dart';

class GlueMediaPlayer extends FvpMediaPlayer<Ir> {
  GlueMediaPlayer({required super.provider, super.loop, super.volume})
    : super(initialValue: IrVoid());

  @override
  Ir mapState(MediaPlayerState state) {
    final size = state.videoSize;
    return IrObject({
      'status': IrNativeValue(Value(state.status)),
      'has-audio': toIr(state.hasAudio),
      'has-video': toIr(state.hasVideo),
      'video-size': size == null
          ? IrVoid()
          : IrObject({'width': toIr(size.width), 'height': toIr(size.height)}),
      'error': toIr(state.error?.toString()),
    });
  }
}
