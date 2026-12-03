import 'package:material_ui/material_ui.dart';
import 'package:vision/widgets/media/player_view_state.dart';
import 'package:vision/widgets/media/rtsp/rtsp_player.dart';
import 'package:vision/widgets/media/rtsp/rtsp_player_pool.dart';

/// Displays a pooled RTSP stream through a unique playback lease.
///
/// Visibility, app lifecycle, and [TickerMode] jointly determine whether this
/// widget requests playback. Its timeout applies while every shared view is
/// paused.
class RtspVideoPlayer extends StatefulWidget {
  final String url;
  final bool audioOnly;
  final double? width;
  final double? height;
  final BoxFit fit;

  /// Time to retain paused resources after all views become hidden.
  /// Views sharing a URL use the longest configured timeout.
  final Duration timeout;

  const RtspVideoPlayer({
    super.key,
    required this.url,
    this.audioOnly = false,
    this.width,
    this.height,
    required this.fit,
    this.timeout = const Duration(seconds: 30),
  });

  @override
  State<RtspVideoPlayer> createState() => _RtspVideoPlayerState();
}

class _RtspVideoPlayerState
    extends PlayerViewState<RtspVideoPlayer, RtspPlayer> {
  late RtspPlayerLease _lease;
  RtspPlayer get _player => _lease.player;
  @override
  RtspPlayerLease get playbackLease => _lease;

  @override
  void initState() {
    super.initState();
    _lease = RtspPlayerPool.instance.acquire(widget.url);
    _player.setLeaseTimeout(_lease, widget.timeout);
  }

  @override
  void didUpdateWidget(RtspVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _player.removeLeaseTimeout(_lease);
      _lease.release();
      _lease = RtspPlayerPool.instance.acquire(widget.url);
      _player.setLeaseTimeout(_lease, widget.timeout);
      syncPlayback();
    } else if (oldWidget.timeout != widget.timeout) {
      _player.setLeaseTimeout(_lease, widget.timeout);
    }
  }

  @override
  void dispose() {
    // Keep this timeout preference until idle eviction; it still governs the
    // player after the final widget releases its lease.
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
            final videoSize = _player.videoSize;
            final textureId = _player.textureId;
            if (_player.hasError) {
              return const Center(child: Icon(Icons.videocam_off_outlined));
            }
            if (widget.audioOnly) {
              if (!_player.isInitialized || !_player.hasAudio) {
                return const Center(child: CircularProgressIndicator());
              }
              return const Center(child: Icon(Icons.volume_up));
            }
            if (!_player.isInitialized ||
                videoSize == null ||
                textureId == null) {
              return const Center(child: CircularProgressIndicator());
            }

            return ClipRect(
              child: FittedBox(
                fit: widget.fit,
                child: SizedBox(
                  width: videoSize.width,
                  height: videoSize.height,
                  child: Texture(textureId: textureId),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
