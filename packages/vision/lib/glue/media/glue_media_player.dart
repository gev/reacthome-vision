import 'package:glue/ir.dart';
import 'package:vision/media/media_player.dart';

class GlueMediaPlayer extends FvpMediaPlayer<Ir> {
  GlueMediaPlayer({required super.provider, super.loop, super.volume})
    : super(initialValue: IrVoid());

  @override
  Ir mapState(MediaPlayerState state) {
    final size = state.videoSize;
    final error = state.error;
    return IrObject({
      'status': IrNativeValue(Value(state.status)),
      'has-audio': toIr(state.hasAudio),
      'has-video': toIr(state.hasVideo),
      if (state.hasVideo && size != null)
        'video-size': IrObject({
          'width': toIr(size.width),
          'height': toIr(size.height),
        }),
      if (error != null) 'error': toIr(error.toString()),
    });
  }
}
