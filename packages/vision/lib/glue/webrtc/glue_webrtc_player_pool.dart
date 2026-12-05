import 'package:glue/ir.dart';
import 'package:vision/glue/webrtc/glue_webrtc_player.dart';
import 'package:vision/media/webrtc/player_pool.dart';
import 'package:vision/media/webrtc/webrtc_player.dart';

final webRtcPlayerPool = PlayerPool<String, WebRtcPlayer<Ir>>(
  createPlayer: createWebRtcSimplePlayer,
);

GlueWebRtcSimplePlayer createWebRtcSimplePlayer(String session) =>
    GlueWebRtcSimplePlayer(
      session,
      onIdle: () => webRtcPlayerPool.evictIfUnleased(session),
    );

GlueWebRtcLivePlayer createWebRtcLivePlayer(String session) =>
    GlueWebRtcLivePlayer(
      session,
      onIdle: () => webRtcPlayerPool.evictIfUnleased(session),
    );
