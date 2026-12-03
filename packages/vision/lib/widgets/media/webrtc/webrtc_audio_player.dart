import 'package:vision/widgets/media/webrtc/webrtc_player.dart';
import 'package:vision/widgets/media/webrtc/webrtc_video_player.dart';

class WebRtcAudioPlayer<P extends WebRtcPlayer> extends WebRtcVideoPlayer<P> {
  const WebRtcAudioPlayer({
    super.key,
    required super.playerPool,
    required super.sessionId,
    super.offer,
    super.timeout,
    super.width,
    super.height,
    super.iceServers,
    super.iceTransportPolicy,
    super.onStart,
    super.onPlay,
    super.onPause,
    super.onStop,
  }) : super(audioOnly: true);
}
