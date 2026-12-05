import 'dart:async';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:fvp/mdk.dart' as fvp;
import 'package:vision/media/media_provider.dart';

enum MediaPlaybackStatus {
  idle,
  loading,
  ready,
  playing,
  paused,
  stopped,
  error,
}

@immutable
class MediaPlayerState {
  const MediaPlayerState({
    this.status = MediaPlaybackStatus.idle,
    this.hasAudio = false,
    this.hasVideo = false,
    this.videoSize,
    this.textureId,
    this.error,
  });

  final MediaPlaybackStatus status;
  final bool hasAudio;
  final bool hasVideo;
  final Size? videoSize;
  final int? textureId;
  final Object? error;

  MediaPlayerState copyWith({
    MediaPlaybackStatus? status,
    bool? hasAudio,
    bool? hasVideo,
    Size? videoSize,
    int? textureId,
    Object? error,
    bool clearError = false,
  }) => MediaPlayerState(
    status: status ?? this.status,
    hasAudio: hasAudio ?? this.hasAudio,
    hasVideo: hasVideo ?? this.hasVideo,
    videoSize: videoSize ?? this.videoSize,
    textureId: textureId ?? this.textureId,
    error: clearError ? null : error ?? this.error,
  );
}

/// FVP-backed playback controller and observable state for file and asset media.
class MediaPlayer extends ValueNotifier<MediaPlayerState> {
  MediaPlayer({MediaProvider? provider, fvp.Player Function()? createPlayer})
    : _player = (createPlayer ?? fvp.Player.new)(),
      super(const MediaPlayerState()) {
    _subscriptions.add(
      _player.onStateChanged.listen((event) {
        final status = switch (event.newValue) {
          fvp.PlaybackState.playing => MediaPlaybackStatus.playing,
          fvp.PlaybackState.paused => MediaPlaybackStatus.paused,
          fvp.PlaybackState.stopped => MediaPlaybackStatus.stopped,
          _ => value.status,
        };
        _set(value.copyWith(status: status));
      }),
    );
    _subscriptions.add(
      _player.onEvent.listen((event) {
        if (event.error != 0) {
          _set(
            value.copyWith(
              status: MediaPlaybackStatus.error,
              error: StateError('${event.category}: ${event.detail}'),
            ),
          );
        }
      }),
    );
    if (provider != null) unawaited(open(provider));
  }

  final fvp.Player _player;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Future<void>? _opening;
  bool _disposed = false;

  Future<void> open(MediaProvider provider) => _opening ??= _open(provider);

  Future<void> _open(MediaProvider provider) async {
    _set(value.copyWith(status: MediaPlaybackStatus.loading, clearError: true));
    try {
      await provider.setSource(_player);
      final result = await _player.prepare();
      if (_disposed) return;
      if (result < 0) throw StateError('Media preparation failed: $result');

      final info = _player.mediaInfo;
      final hasAudio = info.audio?.isNotEmpty ?? false;
      final hasVideo = info.video?.isNotEmpty ?? false;
      final size = await _player.textureSize;
      if (_disposed) return;
      int? textureId;
      if (hasVideo && size != null) {
        final id = await _player.updateTexture();
        if (id >= 0) textureId = id;
      }
      _set(
        value.copyWith(
          status: MediaPlaybackStatus.ready,
          hasAudio: hasAudio,
          hasVideo: hasVideo,
          videoSize: size,
          textureId: textureId,
        ),
      );
    } catch (error) {
      if (!_disposed) {
        _set(value.copyWith(status: MediaPlaybackStatus.error, error: error));
      }
    }
  }

  Future<void> play() async {
    await _opening;
    if (_disposed || value.status == MediaPlaybackStatus.error) return;
    _player.state = fvp.PlaybackState.playing;
    _set(value.copyWith(status: MediaPlaybackStatus.playing));
  }

  void pause() {
    if (_disposed) return;
    _player.state = fvp.PlaybackState.paused;
    _set(value.copyWith(status: MediaPlaybackStatus.paused));
  }

  void stop() {
    if (_disposed) return;
    _player.state = fvp.PlaybackState.stopped;
    _set(value.copyWith(status: MediaPlaybackStatus.stopped));
  }

  void _set(MediaPlayerState next) {
    if (!_disposed) value = next;
  }

  Future<void> disposePlayer() async {
    if (_disposed) return;
    _disposed = true;
    super.dispose();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _player.disposeAsync();
  }

  @override
  void dispose() {
    super.dispose();
    unawaited(disposePlayer());
  }
}
