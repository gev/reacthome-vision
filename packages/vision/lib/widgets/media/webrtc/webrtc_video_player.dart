import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/widgets/media/player_lease.dart';
import 'package:vision/widgets/media/player_pool.dart';
import 'package:vision/widgets/media/player_view_state.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_server.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_transport_policy.dart';
import 'package:vision/widgets/media/webrtc/webrtc_player.dart';

/// Displays a shared live stream while visible, active, and ticker-enabled.
class WebRtcVideoPlayer<P extends WebRtcPlayer> extends StatefulWidget {
  final PlayerPool<String, P> playerPool;
  final String sessionId;
  final bool audioOnly;
  final RTCSessionDescription? offer;

  /// Shared views use the longest idle grace period.
  final Duration timeout;
  final double? width;
  final double? height;
  final BoxFit fit;
  final List<WebRtcIceServer> iceServers;
  final WebRtcIceTransportPolicy iceTransportPolicy;
  final VoidCallback? onStart;
  final VoidCallback? onPlay;
  final VoidCallback? onPause;
  final VoidCallback? onStop;

  const WebRtcVideoPlayer({
    super.key,
    required this.playerPool,
    required this.sessionId,
    this.audioOnly = false,
    this.offer,
    this.timeout = const Duration(seconds: 30),
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.iceServers = const [],
    this.iceTransportPolicy = WebRtcIceTransportPolicy.all,
    this.onStart,
    this.onPlay,
    this.onPause,
    this.onStop,
  });

  @override
  State<WebRtcVideoPlayer<P>> createState() => _WebRtcVideoPlayerState<P>();
}

class _WebRtcVideoPlayerState<P extends WebRtcPlayer<dynamic>>
    extends PlayerViewState<WebRtcVideoPlayer<P>, P> {
  late PlayerLease<String, P> _lease;
  P get _player => _lease.player;
  @override
  PlayerLease<String, P> get playbackLease => _lease;

  @override
  void initState() {
    super.initState();
    _lease = _acquire(widget);
    _player.setLeaseTimeout(_lease, widget.timeout);
  }

  @override
  void didUpdateWidget(WebRtcVideoPlayer<P> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionId != widget.sessionId ||
        oldWidget.playerPool != widget.playerPool) {
      _player.removeLeaseTimeout(_lease);
      _lease.release();
      _lease = _acquire(widget);
      _player.setLeaseTimeout(_lease, widget.timeout);
      syncPlayback();
    } else {
      _player.setLeaseTimeout(_lease, widget.timeout);
      _configure(_player, widget);
    }
  }

  @override
  void dispose() {
    // Preserve the grace period when the final view closes.
    _lease.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return trackVisibility(
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: AnimatedBuilder(
          animation: _player,
          builder: (context, _) {
            if (_player.hasError) {
              return const Center(child: Icon(Icons.videocam_off_outlined));
            }
            if (widget.audioOnly) {
              if (!_player.isInitialized || !_player.hasAudio) {
                return const Center(child: CircularProgressIndicator());
              }
              return const Center(child: Icon(Icons.volume_up));
            }
            if (!_player.isInitialized || _player.videoSize == null) {
              return const Center(child: CircularProgressIndicator());
            }

            return ClipRect(
              child: RTCVideoView(
                _player.renderer,
                objectFit: widget.fit == BoxFit.cover
                    ? RTCVideoViewObjectFit.RTCVideoViewObjectFitCover
                    : RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
              ),
            );
          },
        ),
      ),
    );
  }
}

PlayerLease<String, P> _acquire<P extends WebRtcPlayer<dynamic>>(
  WebRtcVideoPlayer<P> widget,
) => widget.playerPool.acquire(
  widget.sessionId,
  configurePlayer: (player) {
    _configure(player, widget);
  },
);

void _configure<P extends WebRtcPlayer<dynamic>>(
  P player,
  WebRtcVideoPlayer<P> widget,
) {
  player.configure(
    iceServers: widget.iceServers,
    iceTransportPolicy: widget.iceTransportPolicy,
    onStart: () {
      final offer = widget.offer;
      if (offer != null) player.acceptOffer(offer);
      widget.onStart?.call();
    },
    onPlay: widget.onPlay,
    onPause: widget.onPause,
    onStop: widget.onStop,
  );
}
