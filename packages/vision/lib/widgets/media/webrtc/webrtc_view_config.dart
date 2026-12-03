import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_server.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_transport_policy.dart';
import 'package:vision/widgets/media/webrtc/webrtc_player.dart';

void configureWebRtcView(
  WebRtcPlayer player, {
  required List<WebRtcIceServer> iceServers,
  required WebRtcIceTransportPolicy iceTransportPolicy,
  RTCSessionDescription? offer,
  VoidCallback? onStart,
  VoidCallback? onPlay,
  VoidCallback? onPause,
  VoidCallback? onStop,
}) {
  player.configure(
    iceServers: iceServers,
    iceTransportPolicy: iceTransportPolicy,
    onStart: () {
      if (offer != null)
        unawaited(
          player
              .acceptOffer(offer)
              .then<void>((_) {}, onError: (Object _, StackTrace __) {}),
        );
      onStart?.call();
    },
    onPlay: onPlay,
    onPause: onPause,
    onStop: onStop,
  );
}
