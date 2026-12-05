import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:glue/ir.dart';
import 'package:vision/media/webrtc/webrtc_live_player.dart';
import 'package:vision/media/webrtc/webrtc_player.dart';
import 'package:vision/media/webrtc/webrtc_simple_player.dart';

class GlueWebRtcSimplePlayer extends WebRtcSimplePlayer<Ir>
    with _GlueConversion {
  GlueWebRtcSimplePlayer(super.session, {super.onIdle});
}

class GlueWebRtcLivePlayer extends WebRtcLivePlayer<Ir> with _GlueConversion {
  GlueWebRtcLivePlayer(super.session, {super.onIdle});
}

mixin _GlueConversion on WebRtcPlayer<Ir> {
  @override
  Ir convertDescription(RTCSessionDescription description) =>
      IrObject({'sdp': toIr(description.sdp), 'type': toIr(description.type)});

  @override
  Ir convertCandidate(RTCIceCandidate candidate) => IrObject({
    'candidate': toIr(candidate.candidate),
    'sdpMid': toIr(candidate.sdpMid),
    'sdpMLineIndex': toIr(candidate.sdpMLineIndex),
  });
}
