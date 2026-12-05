import 'package:material_ui/material_ui.dart';
import 'package:vision/media/rtsp/rtsp_player.dart';
import 'package:vision/media/rtsp/rtsp_player_pool.dart';
import 'package:vision/media/webrtc/player_pool.dart';
import 'package:vision/widgets/media/media_player_view.dart';

class RtspVideoPlayer extends MediaPlayerView<RtspPlayer> {
  const RtspVideoPlayer({
    super.key,
    required this.url,
    super.width,
    super.height,
    super.timeout,
    super.playInBackground,
    required this.fit,
  });
  final BoxFit fit;
  final String url;
  @override
  PlayerPool<String, RtspPlayer> get pool => RtspPlayerPool.instance;
  @override
  String get playerKey => url;
  @override
  Widget buildMedia(RtspPlayer player) {
    final size = player.videoSize;
    final texture = player.textureId;
    if (!player.isInitialized || size == null || texture == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return ClipRect(
      child: FittedBox(
        fit: fit,
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: Texture(textureId: texture),
        ),
      ),
    );
  }
}
