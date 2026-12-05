import 'package:material_ui/material_ui.dart';
import 'package:vision/media/rtsp/rtsp_player.dart';
import 'package:vision/media/rtsp/rtsp_player_pool.dart';
import 'package:vision/media/webrtc/player_pool.dart';
import 'package:vision/widgets/media/media_player_view.dart';

class RtspAudioPlayer extends MediaPlayerView<RtspPlayer> {
  const RtspAudioPlayer({
    super.key,
    required this.url,
    super.timeout,
    super.playInBackground,
    super.width,
    super.height,
  });

  final String url;
  @override
  PlayerPool<String, RtspPlayer> get pool => RtspPlayerPool.instance;
  @override
  String get playerKey => url;
  @override
  Widget buildMedia(RtspPlayer player) =>
      !player.isInitialized || !player.hasAudio
      ? const Center(child: CircularProgressIndicator())
      : const Center(child: Icon(Icons.volume_up));
}
