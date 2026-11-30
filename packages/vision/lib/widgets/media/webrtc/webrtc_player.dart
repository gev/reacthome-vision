import 'dart:async';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:vision/widgets/media/player.dart';
import 'package:vision/widgets/media/player_lease.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_server.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_transport_policy.dart';

/// Shared live session with demand-driven startup and delayed native teardown.
/// Signaling is supplied by the caller through the lifecycle callbacks.
abstract class WebRtcPlayer<C> extends Player {
  WebRtcPlayer(
    this.sessionId, {
    this.timeout = const Duration(seconds: 30),
    this.onIdle,
    RTCVideoRenderer Function()? createRenderer,
    Future<RTCPeerConnection> Function(Map<String, dynamic>)? createPeer,
  }) : _createRenderer = createRenderer ?? RTCVideoRenderer.new,
       _createPeer = createPeer ?? ((config) => createPeerConnection(config));

  final String sessionId;
  final Duration timeout;
  final VoidCallback? onIdle;
  final RTCVideoRenderer Function() _createRenderer;
  final Future<RTCPeerConnection> Function(Map<String, dynamic>) _createPeer;
  final Map<Object, Duration> _leaseTimeouts = {};
  VoidCallback? _onStart;
  VoidCallback? _onPlay;
  VoidCallback? _onPause;
  VoidCallback? _onStop;
  List<WebRtcIceServer> _iceServers = const [];
  WebRtcIceTransportPolicy _iceTransportPolicy = WebRtcIceTransportPolicy.all;
  _Session? _session;
  Future<void> _teardown = Future<void>.value();
  Timer? _releaseTimer;
  Timer? _retryTimer;
  Timer? _watchdog;
  bool _shouldPlay = false;
  bool _starting = false;
  bool _isInitialized = false;
  bool _hasError = false;
  bool _isDisposed = false;
  int _generation = 0;
  int _retryAttempt = 0;

  C convertDescription(RTCSessionDescription description);
  C convertCandidate(RTCIceCandidate candidate);

  @override
  bool get isInitialized => _isInitialized;
  @override
  bool get hasError => _hasError;
  @override
  int? get textureId => _session?.renderer.textureId;
  MediaStream? get stream => _session?.stream;
  RTCVideoRenderer get renderer => _session!.renderer;
  @override
  Size? get videoSize {
    final renderer = _session?.renderer;
    if (renderer == null ||
        renderer.videoWidth <= 0 ||
        renderer.videoHeight <= 0) {
      return null;
    }
    return Size(
      renderer.videoWidth.toDouble(),
      renderer.videoHeight.toDouble(),
    );
  }

  void setLeaseTimeout(Object lease, Duration timeout) {
    if (_leaseTimeouts[lease] == timeout) return;
    _leaseTimeouts[lease] = timeout;
    if (_releaseTimer?.isActive ?? false) _scheduleRelease();
  }

  void removeLeaseTimeout(Object lease) {
    _leaseTimeouts.remove(lease);
    if (_releaseTimer?.isActive ?? false) _scheduleRelease();
  }

  void configure({
    required List<WebRtcIceServer> iceServers,
    required WebRtcIceTransportPolicy iceTransportPolicy,
    VoidCallback? onStart,
    VoidCallback? onPlay,
    VoidCallback? onPause,
    VoidCallback? onStop,
  }) {
    _iceServers = List.unmodifiable(iceServers);
    _iceTransportPolicy = iceTransportPolicy;
    _onStart = onStart;
    _onPlay = onPlay;
    _onPause = onPause;
    _onStop = onStop;
  }

  bool _current(_Session session) =>
      !_isDisposed && identical(_session, session);

  void _check(_Session session) {
    if (!_current(session)) throw StateError('WebRTC session has ended');
  }

  /// Serializes offers so renegotiation cannot race remote descriptions.
  Future<C> acceptOffer(
    RTCSessionDescription offer, {
    void Function(C candidate)? onCandidate,
    Duration heartbeatInterval = const Duration(seconds: 30),
    VoidCallback? onHeartbeat,
  }) async {
    final session = _session;
    if (session == null || _isDisposed) {
      throw StateError('WebRTC session is inactive');
    }
    if (onHeartbeat != null && heartbeatInterval <= Duration.zero) {
      throw ArgumentError.value(heartbeatInterval, 'heartbeatInterval');
    }
    final previous = session.signaling;
    final done = Completer<void>();
    session.signaling = done.future;
    try {
      await previous;
      _check(session);
      session.heartbeat?.cancel();
      session.hasRemoteDescription = false;
      final peer = await (session.peer ??= _createPeer({
        'iceServers': _iceServers.map((server) => server.toMap()).toList(),
        'iceTransportPolicy': _iceTransportPolicy.name,
      }));
      _check(session);
      peer.onIceCandidate = (candidate) {
        if (_current(session)) onCandidate?.call(convertCandidate(candidate));
      };
      peer.onTrack = (event) {
        if (_current(session) && event.streams.isNotEmpty) {
          unawaited(setStream(event.streams.first));
        }
      };
      peer.onConnectionState = (state) {
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          _fail(session);
        }
      };
      await peer.setRemoteDescription(offer);
      _check(session);
      session.hasRemoteDescription = true;
      while (session.candidates.isNotEmpty) {
        await peer.addCandidate(session.candidates.removeAt(0));
        _check(session);
      }
      final answer = await peer.createAnswer();
      _check(session);
      await peer.setLocalDescription(answer);
      _check(session);
      final local = await peer.getLocalDescription();
      _check(session);
      if (onHeartbeat != null) {
        session.heartbeat = Timer.periodic(heartbeatInterval, (_) {
          if (_current(session)) onHeartbeat();
        });
      }
      return convertDescription(local ?? answer);
    } catch (_) {
      _fail(session);
      rethrow;
    } finally {
      done.complete();
    }
  }

  void addCandidate(RTCIceCandidate candidate) {
    final session = _session;
    if (session == null || _isDisposed) return;
    if (!session.hasRemoteDescription) {
      session.candidates.add(candidate);
    } else {
      unawaited(_addCandidate(session, candidate));
    }
  }

  Future<void> _addCandidate(
    _Session session,
    RTCIceCandidate candidate,
  ) async {
    try {
      final peer = await session.peer!;
      if (_current(session)) await peer.addCandidate(candidate);
    } catch (_) {
      _fail(session);
    }
  }

  /// Compatibility entry point; startup now follows playback demand.
  void start() => play();

  Future<void> _start() async {
    if (_starting || _session != null || !_shouldPlay || _isDisposed) return;
    _starting = true;
    final generation = ++_generation;
    try {
      await _teardown;
      if (_isDisposed || generation != _generation || !_shouldPlay) return;
      final session = _Session(_createRenderer());
      _session = session;
      session.renderer.onResize = () => _handleFrame(session);
      session.renderer.onFirstFrameRendered = () => _handleFrame(session);
      session.ready = session.renderer.initialize();
      _watchStartup(session);
      await session.ready;
      if (!_current(session)) return;
      _onStart?.call();
      if (_current(session) && _shouldPlay) _onPlay?.call();
    } catch (error) {
      debugPrint('[WebRtcPlayer] Failed to start: $error');
      final session = _session;
      if (generation == _generation && session != null) _fail(session);
    } finally {
      if (generation == _generation) _starting = false;
    }
  }

  Future<void> setStream(MediaStream? stream) async {
    final session = _session;
    if (session == null || !_current(session)) return;
    session.stream = stream;
    if (stream != null) session.streams.add(stream);
    _isInitialized = false;
    _hasError = false;
    notifyListeners();
    // Serialize bindings and wait for them before disposing the texture.
    session.binding = session.binding
        .then((_) async {
          await session.ready;
          if (!_current(session)) return;
          await session.renderer.setSrcObject(
            stream: stream,
            trackId: stream?.getVideoTracks().firstOrNull?.id,
          );
          if (_current(session) && identical(session.stream, stream)) {
            _handleFrame(session);
          }
        })
        .catchError((Object error) {
          _fail(session);
        });
    await session.binding;
  }

  void _handleFrame(_Session session) {
    if (!_current(session) || session.stream == null || videoSize == null) {
      return;
    }
    final firstFrame = !_isInitialized;
    _isInitialized = true;
    _hasError = false;
    if (firstFrame && _shouldPlay) _watchPlayback(session);
    notifyListeners();
  }

  void _watchStartup(_Session session) {
    _watchdog?.cancel();
    if (_shouldPlay) {
      _watchdog = Timer(const Duration(seconds: 20), () => _fail(session));
    }
  }

  void _watchPlayback(_Session session) {
    _watchdog?.cancel();
    num? lastFrames;
    var stalledSeconds = 0;
    var checking = false;
    _watchdog = Timer.periodic(const Duration(seconds: 5), (timer) async {
      if (checking || !_current(session) || !_shouldPlay) return;
      checking = true;
      try {
        final peer = await session.peer;
        if (peer == null) return;
        final stats = await peer.getStats().timeout(const Duration(seconds: 5));
        if (!_current(session) || !_shouldPlay || !timer.isActive) return;
        num? frames;
        for (final report in stats) {
          if (report.type != 'inbound-rtp') continue;
          final values = report.values;
          if (values['kind'] != 'video' && values['mediaType'] != 'video') {
            continue;
          }
          final count = values['framesDecoded'] ?? values['framesReceived'];
          if (count is num) frames = (frames ?? 0) + count;
        }
        // Some platforms omit video counters; do not infer a stall from that.
        if (frames == null) return;
        stalledSeconds = frames == lastFrames ? stalledSeconds + 5 : 0;
        if (lastFrames != null && frames > lastFrames!) _retryAttempt = 0;
        lastFrames = frames;
        if (stalledSeconds >= 20) _fail(session);
      } catch (_) {
        if (timer.isActive && _shouldPlay) _fail(session);
      } finally {
        checking = false;
      }
    });
  }

  void _fail(_Session session) {
    if (!_current(session)) return;
    _stop();
    _hasError = _shouldPlay;
    if (_shouldPlay) {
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
    final session = _session;
    if (session == null) {
      unawaited(_start());
    } else {
      _onPlay?.call();
      if (_isInitialized) {
        _watchPlayback(session);
      } else {
        _watchStartup(session);
      }
    }
  }

  @override
  void pause() {
    if (_isDisposed) return;
    // Even a widget that never became visible must eventually leave the pool.
    if (!_shouldPlay) {
      if (!(_releaseTimer?.isActive ?? false)) _scheduleRelease();
      return;
    }
    _shouldPlay = false;
    _retryTimer?.cancel();
    _watchdog?.cancel();
    _scheduleRelease();
    _hasError = false;
    _retryAttempt = 0;
    _onPause?.call();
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
      _stop();
      notifyListeners();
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
    _stop();
    notifyListeners();
  }

  void _stop() {
    ++_generation;
    _starting = false;
    _retryTimer?.cancel();
    _watchdog?.cancel();
    final session = _session;
    _session = null;
    _isInitialized = false;
    if (session == null) return;
    session.heartbeat?.cancel();
    _teardown = _release(session);
    _onStop?.call();
  }

  Future<void> _release(_Session session) async {
    Future<void> cleanup(Future<void> Function() action) async {
      try {
        await action();
      } catch (error) {
        debugPrint('[WebRtcPlayer] Failed to release resource: $error');
      }
    }

    await cleanup(() async {
      final peer = await session.peer;
      if (peer != null) {
        await cleanup(peer.close);
        await cleanup(peer.dispose);
      }
    });
    await cleanup(() => session.ready);
    await cleanup(() => session.binding);
    await cleanup(session.renderer.dispose);
    for (final stream in session.streams) {
      await cleanup(stream.dispose);
    }
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _shouldPlay = false;
    _releaseTimer?.cancel();
    _stop();
    _leaseTimeouts.clear();
    super.dispose();
  }
}

class _Session {
  _Session(this.renderer);
  final RTCVideoRenderer renderer;
  Future<void> ready = Future<void>.value();
  Future<void> binding = Future<void>.value();
  Future<void> signaling = Future<void>.value();
  Future<RTCPeerConnection>? peer;
  final candidates = <RTCIceCandidate>[];
  final streams = <MediaStream>{};
  MediaStream? stream;
  bool hasRemoteDescription = false;
  Timer? heartbeat;
}
