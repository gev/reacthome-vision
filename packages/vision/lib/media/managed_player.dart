import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:vision/widgets/media/player.dart';
import 'package:vision/widgets/media/player_lease.dart';

/// Shared playback lifecycle with lease-aware idle cleanup and retry handling.
/// Pausing removes playback demand but keeps native resources alive until the
/// idle grace period expires. Subclasses own native resources and report
/// readiness for each generation.
abstract class ManagedPlayer extends Player {
  ManagedPlayer({this.timeout = const Duration(seconds: 30), this.onIdle});

  /// Default grace period when no lease supplies a timeout preference.
  final Duration timeout;

  /// Called at idle expiry after native handles have been detached. Pools can
  /// evict this wrapper if no leases remain; native cleanup can still be pending.
  final VoidCallback? onIdle;
  final Map<Object, Duration> _leaseTimeouts = {};
  Future<void> _teardown = Future<void>.value();
  Timer? _releaseTimer;
  Timer? _retryTimer;
  Timer? _watchdog;
  bool _shouldPlay = false;
  bool _isDisposed = false;
  bool _isInitialized = false;
  bool _hasError = false;
  bool _starting = false;
  bool _sessionActive = false;
  int _generation = 0;
  int _retryAttempt = 0;

  @override
  bool get isInitialized => _isInitialized;
  @override
  bool get hasError => _hasError;
  @protected
  bool get shouldPlay => _shouldPlay;
  @protected
  bool get isDisposed => _isDisposed;
  @protected
  bool isCurrent(int generation) =>
      !_isDisposed && generation == _generation && _sessionActive;

  /// Allocate and prepare this generation's native resources. Completion does
  /// not imply readiness: call [markReady] once video can be displayed.
  @protected
  Future<void> startSession(int generation);

  /// Clear exposed native handles synchronously, then return their cleanup.
  /// Startup waits for this future before allocating the next session.
  @protected
  Future<void> releaseSession();

  /// A monotonic playback counter, or null when the backend cannot supply one.
  @protected
  FutureOr<num?> readProgress();

  @protected
  bool get watchPlaybackProgress => true;

  /// Backends with their own connection watchdog can keep readiness UI-only.
  @protected
  bool get watchStartupReadiness => true;

  @protected
  bool get reconnectOnFailure => true;

  @protected
  void resetRetryBackoff(int generation) {
    if (isCurrent(generation)) _retryAttempt = 0;
  }

  @protected
  Duration get startupTimeout => const Duration(seconds: 10);

  @protected
  void onPlaybackResumed() {}
  @protected
  void onPlaybackPaused() {}

  /// Shared views use the longest preference, including through idle restarts.
  /// Updating a preference restarts an already-running idle countdown.
  void setLeaseTimeout(Object lease, Duration timeout) {
    if (_leaseTimeouts[lease] == timeout) return;
    _leaseTimeouts[lease] = timeout;
    if (_releaseTimer?.isActive ?? false) _scheduleRelease();
  }

  void removeLeaseTimeout(Object lease) {
    _leaseTimeouts.remove(lease);
    if (_releaseTimer?.isActive ?? false) _scheduleRelease();
  }

  @protected
  void markReady(int generation, {num? initialProgress}) {
    if (!isCurrent(generation)) return;
    final firstFrame = !_isInitialized;
    _isInitialized = true;
    _hasError = false;
    if (firstFrame && _shouldPlay) {
      if (watchPlaybackProgress) {
        _watchPlayback(initialProgress);
      } else {
        _watchdog?.cancel();
      }
    }
    notifyListeners();
  }

  @protected
  void markLoading(int generation) {
    if (!isCurrent(generation)) return;
    _isInitialized = false;
    _hasError = false;
    _watchStartup();
    notifyListeners();
  }

  Future<void> _start() async {
    if (_starting || _sessionActive || !_shouldPlay || _isDisposed) return;
    _starting = true;
    final generation = ++_generation;
    try {
      await _teardown;
      if (_isDisposed || generation != _generation || !_shouldPlay) return;
      _sessionActive = true;
      _watchStartup();
      await startSession(generation);
    } catch (error) {
      if (isCurrent(generation)) {
        debugPrint('[$runtimeType] Failed to start: $error');
        failSession(generation);
      }
    } finally {
      if (generation == _generation) _starting = false;
    }
  }

  void _watchStartup() {
    _watchdog?.cancel();
    if (!watchStartupReadiness || !_shouldPlay || !_sessionActive) return;
    final current = _generation;
    _watchdog = Timer(startupTimeout, () {
      debugPrint('[$runtimeType] Startup timed out waiting for video');
      failSession(current);
    });
  }

  void _watchPlayback([num? initialProgress]) {
    _watchdog?.cancel();
    final current = _generation;
    num? lastProgress = initialProgress;
    var stalledSeconds = 0;
    var checking = false;
    _watchdog = Timer.periodic(const Duration(seconds: 5), (timer) async {
      if (checking || !isCurrent(current) || !_shouldPlay) return;
      checking = true;
      try {
        final sample = readProgress();
        final progress = sample is Future<num?>
            ? await sample.timeout(const Duration(seconds: 5))
            : sample;
        if (!isCurrent(current) || !_shouldPlay || !timer.isActive) return;
        // Missing backend counters are not evidence of stalled playback.
        if (progress == null) return;
        stalledSeconds = progress == lastProgress ? stalledSeconds + 5 : 0;
        if (lastProgress != null && progress != lastProgress) _retryAttempt = 0;
        lastProgress = progress;
        if (stalledSeconds >= 20) {
          debugPrint('[$runtimeType] Video progress stalled at $progress');
          failSession(current);
        }
      } catch (error) {
        debugPrint('[$runtimeType] Failed to read video progress: $error');
        if (timer.isActive && _shouldPlay) failSession(current);
      } finally {
        checking = false;
      }
    });
  }

  @protected
  void failSession(int generation) {
    if (!isCurrent(generation)) return;
    _stopSession();
    _hasError = _shouldPlay;
    if (_shouldPlay && reconnectOnFailure) {
      final delay = 1 << _retryAttempt.clamp(0, 3);
      _retryAttempt++;
      _retryTimer = Timer(Duration(seconds: delay), () => unawaited(_start()));
    }
    notifyListeners();
  }

  @override
  void play() {
    if (_isDisposed || _shouldPlay) return;
    _shouldPlay = true;
    _releaseTimer?.cancel();
    if (!_sessionActive) {
      unawaited(_start());
    } else {
      onPlaybackResumed();
      if (_isInitialized) {
        if (watchPlaybackProgress) _watchPlayback();
      } else {
        _watchStartup();
      }
    }
  }

  @override
  void pause() {
    if (_isDisposed) return;
    if (!_shouldPlay) {
      // A lease that never requested playback must still be evictable.
      if (!(_releaseTimer?.isActive ?? false)) _scheduleRelease();
      return;
    }
    _shouldPlay = false;
    _retryTimer?.cancel();
    _watchdog?.cancel();
    _scheduleRelease();
    _hasError = false;
    _retryAttempt = 0;
    onPlaybackPaused();
    notifyListeners();
  }

  void _scheduleRelease() {
    _releaseTimer?.cancel();
    final duration = _leaseTimeouts.values.fold<Duration>(
      _leaseTimeouts.isEmpty ? timeout : Duration.zero,
      (longest, value) => value > longest ? value : longest,
    );
    _releaseTimer = Timer(duration, () {
      if (_isDisposed || _shouldPlay) return;
      _stopSession();
      notifyListeners();
      // Keep preferences of mounted views for the next native session.
      _leaseTimeouts.removeWhere(
        (lease, _) => lease is PlayerLease && lease.isReleased,
      );
      onIdle?.call();
    });
  }

  void stop() {
    if (_isDisposed) return;
    _shouldPlay = false;
    _releaseTimer?.cancel();
    _stopSession();
    notifyListeners();
  }

  void _stopSession() {
    ++_generation;
    _starting = false;
    _retryTimer?.cancel();
    _watchdog?.cancel();
    _isInitialized = false;
    if (!_sessionActive) return;
    _sessionActive = false;
    // Future.sync also captures synchronous cleanup errors. Generation is
    // invalidated before the backend clears handles or invokes callbacks.
    _teardown = Future<void>.sync(releaseSession).catchError((Object error) {
      debugPrint('[$runtimeType] Failed to release session: $error');
    });
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _shouldPlay = false;
    _releaseTimer?.cancel();
    _stopSession();
    _leaseTimeouts.clear();
    super.dispose();
  }
}
