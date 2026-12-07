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

/// Playback controls and observable state shared by media backends.
abstract class MediaPlayer<T> extends ValueNotifier<T> {
  MediaPlayer(super.initialValue);

  T mapState(MediaPlayerState state);
  MediaPlayerState get currentState;
  Future<void> open(MediaProvider provider);
  Future<void> play();
  void setLoop(bool loop);
  void setVolume(double volume);
  void pause();
  void stop();
  Future<void> disposePlayer();
}

/// FVP implementation of the common media player contract.
abstract class FvpMediaPlayer<T> extends MediaPlayer<T> {
  FvpMediaPlayer({
    required T initialValue,
    MediaProvider? provider,
    bool loop = false,
    double volume = 1.0,
    fvp.Player Function()? createPlayer,
  }) : _player = (createPlayer ?? fvp.Player.new)(),
       _currentState = const MediaPlayerState(),
       super(initialValue) {
    _player.loop = loop ? -1 : 0;
    setVolume(volume);
    _subscriptions.add(
      _player.onStateChanged.listen((event) {
        final status = switch (event.newValue) {
          fvp.PlaybackState.playing => MediaPlaybackStatus.playing,
          fvp.PlaybackState.paused => MediaPlaybackStatus.paused,
          fvp.PlaybackState.stopped => MediaPlaybackStatus.stopped,
          _ => _currentState.status,
        };
        _set(
          _currentState.copyWith(
            status: status,
            clearError: status == MediaPlaybackStatus.playing,
          ),
        );
      }),
    );
    _subscriptions.add(
      _player.onEvent.listen((event) {
        // For this category, `error` is a buffering progress value [0, 100].
        final audioIsPlaying =
            event.category == 'thread.audio' &&
            _currentState.status == MediaPlaybackStatus.playing;
        if (event.error != 0 &&
            event.category != 'reader.buffering' &&
            !audioIsPlaying) {
          _set(
            _currentState.copyWith(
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
  MediaPlayerState _currentState;
  bool _disposed = false;

  @override
  MediaPlayerState get currentState => _currentState;

  @override
  Future<void> open(MediaProvider provider) => _opening ??= _open(provider);

  Future<void> _open(MediaProvider provider) async {
    _set(
      _currentState.copyWith(
        status: MediaPlaybackStatus.loading,
        clearError: true,
      ),
    );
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
        _currentState.copyWith(
          status: MediaPlaybackStatus.ready,
          hasAudio: hasAudio,
          hasVideo: hasVideo,
          videoSize: size,
          textureId: textureId,
        ),
      );
    } catch (error) {
      if (!_disposed) {
        _set(
          _currentState.copyWith(
            status: MediaPlaybackStatus.error,
            error: error,
          ),
        );
      }
    }
  }

  @override
  Future<void> play() async {
    await _opening;
    if (_disposed) return;
    _player.state = fvp.PlaybackState.playing;
    _set(
      _currentState.copyWith(
        status: MediaPlaybackStatus.playing,
        clearError: true,
      ),
    );
  }

  @override
  void setLoop(bool loop) {
    if (_disposed) return;
    _player.loop = loop ? -1 : 0;
  }

  @override
  void setVolume(double volume) {
    if (!volume.isFinite || volume < 0 || volume > 1) {
      throw ArgumentError.value(volume, 'volume', 'must be between 0 and 1');
    }
    if (_disposed) return;
    _player.volume = volume;
  }

  @override
  void pause() {
    if (_disposed) return;
    _player.state = fvp.PlaybackState.paused;
    _set(_currentState.copyWith(status: MediaPlaybackStatus.paused));
  }

  @override
  void stop() {
    if (_disposed) return;
    _player.state = fvp.PlaybackState.stopped;
    _set(_currentState.copyWith(status: MediaPlaybackStatus.stopped));
  }

  void _set(MediaPlayerState next) {
    if (_disposed) return;
    _currentState = next;
    value = mapState(next);
  }

  @override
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
