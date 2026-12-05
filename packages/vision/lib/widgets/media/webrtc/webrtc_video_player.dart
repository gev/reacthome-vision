import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/media/webrtc/player_pool.dart';
import 'package:vision/media/webrtc/webrtc_player.dart';
import 'package:vision/widgets/media/media_player_view.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_server.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_transport_policy.dart';

class WebRtcVideoPlayer<P extends WebRtcPlayer> extends MediaPlayerView<P> {
  const WebRtcVideoPlayer({
    super.key,
    required this.playerPool,
    required this.session,
    super.createPlayer,
    super.timeout,
    super.playInBackground,
    super.width,
    super.height,
    this.fit = BoxFit.contain,
    this.iceServers = const [],
    this.iceTransportPolicy = WebRtcIceTransportPolicy.all,
    this.onStart,
    this.onPlay,
    this.onPause,
    this.onStop,
    this.onError,
    this.onConnectionState,
  });
  final BoxFit fit;
  final PlayerPool<String, P> playerPool;
  final String session;
  final List<WebRtcIceServer> iceServers;
  final WebRtcIceTransportPolicy iceTransportPolicy;
  final VoidCallback? onStart, onPlay, onPause, onStop, onError;
  final ValueChanged<RTCPeerConnectionState>? onConnectionState;
  @override
  PlayerPool<String, P> get pool => playerPool;
  @override
  String get playerKey => session;
  @override
  void configure(P player) => player.configure(
    iceServers: iceServers,
    iceTransportPolicy: iceTransportPolicy,
    onStart: onStart,
    onPlay: onPlay,
    onPause: onPause,
    onStop: onStop,
    onError: onError,
    onConnectionState: onConnectionState,
  );

  @override
  Widget buildMedia(P player) {
    if (!player.isInitialized || player.videoSize == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return ClipRect(
      child: RTCVideoView(
        player.renderer,
        objectFit: fit == BoxFit.cover
            ? RTCVideoViewObjectFit.RTCVideoViewObjectFitCover
            : RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
      ),
    );
  }
}
