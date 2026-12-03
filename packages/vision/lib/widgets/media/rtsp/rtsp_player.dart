import 'dart:async';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:fvp/mdk.dart' as fvp;
import 'package:vision/widgets/media/live_player.dart';

/// A shared playback surface with delayed release while paused.
class RtspPlayer extends LivePlayer {
  /// [timeout] controls how long native resources are kept after the last
  /// active view pauses. [createPlayer] lets tests supply a fake native player.
  RtspPlayer(
    this._url, {
    super.timeout,
    super.onIdle,
    fvp.Player Function()? createPlayer,
  }) : _createPlayer = createPlayer ?? fvp.Player.new;

  final String _url;
  final fvp.Player Function() _createPlayer;
  fvp.Player? _player;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  // Teardown waits for texture creation before releasing the native player.
  Future<int>? _textureUpdate;
  Size? _videoSize;
  bool _hasAudio = false;

  @override
  Size? get videoSize => _videoSize;
  @override
  bool get hasAudio => _hasAudio;
  @override
  int? get textureId => _player?.textureId.value;

  @override
  Future<void> startSession(int generation) async {
    final player = _createPlayer();
    _player = player;
    _configure(player);
    _subscriptions.add(
      player.onMediaStatus.listen((event) {
        if (isCurrent(generation) &&
            event.newValue.test(fvp.MediaStatus.invalid)) {
          failSession(generation);
        }
      }),
    );
    _subscriptions.add(
      player.onStateChanged.listen((event) {
        if (isCurrent(generation) &&
            isInitialized &&
            event.newValue == fvp.PlaybackState.stopped) {
          failSession(generation);
        }
      }),
    );
    _subscriptions.add(
      player.onEvent.listen((event) {
        if (event.category != 'reader.buffering' && event.error != 0) {
          debugPrint(
            '[FvpRtspPlayer] ${event.category}: '
            '${event.detail} (${event.error})',
          );
        }
      }),
    );
    player.media = _url;
    await _prepare(player, generation);
  }

  void _configure(fvp.Player player) {
    player.loop = 0;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.linux) {
      player.videoDecoders = ['V4L2M2M', 'rockchip'];
    } else if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      player.videoDecoders = ['VT', 'FFmpeg'];
    }
    // Prefer RTSP over TCP and recover from transient network interruptions.
    player.setProperty('video.decoder', 'shader_resource=0');
    player.setProperty('avformat.strict', 'experimental');
    player.setProperty('avformat.safe', '0');
    player.setProperty('avformat.extension_picky', '0');
    player.setProperty('avformat.allowed_segment_extensions', 'ALL');
    player.setProperty('avformat.rtsp_transport', 'tcp');
    player.setProperty('avio.reconnect', '1');
    player.setProperty('avio.reconnect_delay_max', '7');
    // Live camera streams should favor current frames over buffered ones.
    player.setProperty('avformat.fflags', '+nobuffer');
    player.setProperty('avformat.fpsprobesize', '0');
    player.setProperty('avformat.analyzeduration', '100000');
    player.setBufferRange(min: 0, max: 1000, drop: true);
  }

  Future<void> _prepare(fvp.Player player, int generation) async {
    final result = await player.prepare();
    if (!isCurrent(generation)) return;
    if (result < 0) throw StateError('Media preparation failed');
    _hasAudio = player.mediaInfo.audio?.isNotEmpty ?? false;
    final size = await player.textureSize;
    if (size == null && _hasAudio) {
      player.state = fvp.PlaybackState.playing;
      markReady(generation, initialProgress: player.position);
      return;
    }
    if (!isCurrent(generation)) return;
    if (size == null) throw StateError('Video size unavailable');
    final update = player.updateTexture();
    _textureUpdate = update;
    final id = await update;
    if (!isCurrent(generation)) return;
    _textureUpdate = null;
    if (id < 0) throw StateError('Texture creation failed');
    _videoSize = size;
    // RTSP is live: freezing its decoder leaves it behind the live edge. Keep
    // reading and decoding during the grace period so a quick visibility
    // return shows current frames immediately. The idle timer releases this
    // native session when no lease wants playback for long enough.
    player.state = fvp.PlaybackState.playing;
    markReady(generation, initialProgress: player.position);
  }

  @override
  num? readProgress() => _player?.position;

  @override
  Future<void> releaseSession() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    final player = _player;
    final textureUpdate = _textureUpdate;
    _player = null;
    _textureUpdate = null;
    _videoSize = null;
    _hasAudio = false;
    return player == null
        ? Future<void>.value()
        : _release(player, textureUpdate);
  }

  Future<void> _release(fvp.Player player, Future<int>? textureUpdate) async {
    // Texture creation may race with pause or failure. Wait for it to settle so
    // disposal can release any texture it created.
    try {
      await textureUpdate;
    } catch (_) {
      // Failed creation still requires native cleanup.
    }
    try {
      await player.disposeAsync();
    } catch (error) {
      debugPrint('[FvpRtspPlayer] Failed to dispose: $error');
    }
  }
}
