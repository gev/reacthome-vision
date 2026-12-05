import 'package:flutter/widgets.dart';
import 'package:vision/media/media_player.dart';

/// Renders video from an independently controlled [MediaPlayer].
class VideoPlayer extends StatelessWidget {
  const VideoPlayer({
    super.key,
    required this.player,
    this.fit = BoxFit.contain,
  });

  final MediaPlayer player;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: player,
    builder: (context, _) {
      final state = player.currentState;
      final textureId = state.textureId;
      final size = state.videoSize;
      if (textureId == null || size == null || size.height == 0) {
        return const SizedBox.shrink();
      }
      return AspectRatio(
        aspectRatio: size.width / size.height,
        child: FittedBox(
          fit: fit,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: Texture(textureId: textureId),
          ),
        ),
      );
    },
  );
}
