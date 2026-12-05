import 'package:vision/media/webrtc/webrtc_player.dart';

/// Reports connection failures without automatically restarting the session.
abstract class WebRtcSimplePlayer<C> extends WebRtcPlayer<C> {
  WebRtcSimplePlayer(
    super.session, {
    super.timeout,
    super.onIdle,
    super.createRenderer,
    super.createRemoteStream,
    super.createPeer,
  });

  @override
  bool get reconnectOnFailure => false;
}
