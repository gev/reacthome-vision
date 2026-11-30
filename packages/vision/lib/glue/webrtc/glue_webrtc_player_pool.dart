import 'package:vision/glue/webrtc/glue_webrtc_player.dart';
import 'package:vision/widgets/media/player_pool.dart';

/// Shared signaling sessions, evicted after their idle grace period.
final PlayerPool<String, GlueWebRtcPlayer> webRtcPlayerPool = _createPool();

PlayerPool<String, GlueWebRtcPlayer> _createPool() {
  late final PlayerPool<String, GlueWebRtcPlayer> pool;
  pool = PlayerPool(
    createPlayer: (sessionId) => GlueWebRtcPlayer(
      sessionId,
      onIdle: () => pool.evictIfUnleased(sessionId),
    ),
  );
  return pool;
}
