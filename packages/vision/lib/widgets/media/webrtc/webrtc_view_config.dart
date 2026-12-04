import 'package:flutter/foundation.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_server.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_transport_policy.dart';
import 'package:vision/widgets/media/webrtc/webrtc_player.dart';

void configureWebRtcView(
  WebRtcPlayer player, {
  required List<WebRtcIceServer> iceServers,
  required WebRtcIceTransportPolicy iceTransportPolicy,
  VoidCallback? onStart,
  VoidCallback? onPlay,
  VoidCallback? onPause,
  VoidCallback? onStop,
}) {
  player.configure(
    iceServers: iceServers,
    iceTransportPolicy: iceTransportPolicy,
    onStart: onStart,
    onPlay: onPlay,
    onPause: onPause,
    onStop: onStop,
  );
}
