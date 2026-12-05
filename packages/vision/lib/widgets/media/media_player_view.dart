import 'package:material_ui/material_ui.dart';
import 'package:vision/media/managed_player.dart';
import 'package:vision/media/webrtc/player_pool.dart';
import 'package:vision/widgets/media/player_lease.dart';
import 'package:vision/widgets/media/player_view_state.dart';

abstract class MediaPlayerView<P extends ManagedPlayer> extends StatefulWidget {
  const MediaPlayerView({
    super.key,
    this.width,
    this.height,
    this.createPlayer,
    this.playInBackground = false,
    this.timeout = const Duration(seconds: 30),
  });
  final double? width;
  final double? height;
  final Duration timeout;

  /// Keeps an active view playing when the app leaves the foreground.
  final bool playInBackground;
  final P Function(String)? createPlayer;
  PlayerPool<String, P> get pool;
  String get playerKey;
  void configure(P player) {}
  Widget buildMedia(P player);
  @override
  State<MediaPlayerView<P>> createState() => _MediaPlayerViewState<P>();
}

class _MediaPlayerViewState<P extends ManagedPlayer>
    extends PlayerViewState<MediaPlayerView<P>, P> {
  late PlayerLease<String, P> _lease;
  P get _player => _lease.player;
  @override
  bool get playInBackground => widget.playInBackground;
  @override
  PlayerLease<String, P> get playbackLease => _lease;
  void _acquire() {
    _lease = widget.pool.acquire(
      widget.playerKey,
      createPlayer: widget.createPlayer,
      configurePlayer: widget.configure,
    );
    _player.setLeaseTimeout(_lease, widget.timeout);
  }

  @override
  void initState() {
    super.initState();
    _acquire();
  }

  @override
  void didUpdateWidget(MediaPlayerView<P> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pool != widget.pool ||
        oldWidget.playerKey != widget.playerKey) {
      _player.removeLeaseTimeout(_lease);
      _lease.release();
      _acquire();
      syncPlayback();
    } else {
      _player.setLeaseTimeout(_lease, widget.timeout);
      widget.configure(_player);
      if (oldWidget.playInBackground != widget.playInBackground) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) syncPlayback();
        });
      }
    }
  }

  @override
  void dispose() {
    _lease.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => trackVisibility(
    child: SizedBox(
      width: widget.width,
      height: widget.height,
      child: AnimatedBuilder(
        animation: _player,
        builder: (context, _) {
          if (_player.hasError) {
            return const Center(child: Icon(Icons.error_outline));
          }
          return widget.buildMedia(_player);
        },
      ),
    ),
  );
}
