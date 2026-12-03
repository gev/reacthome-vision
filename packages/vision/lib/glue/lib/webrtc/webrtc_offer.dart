import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:glue/ir.dart';

RTCSessionDescription? parseWebRtcOffer(Ir? ir) {
  if (ir case IrObject(:final properties)) {
    final sdp = properties['sdp'];
    final type = properties['type'];
    if (sdp is IrString && type is IrString) {
      return RTCSessionDescription(sdp.value, type.value);
    }
  }
  return null;
}
