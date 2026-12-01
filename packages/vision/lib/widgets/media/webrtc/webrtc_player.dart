import 'dart:async';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:vision/widgets/media/live_player.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_server.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_transport_policy.dart';

/// Shared live session with demand-driven startup and delayed native teardown.
/// Signaling is supplied by the caller through the lifecycle callbacks.
abstract class WebRtcPlayer<C> extends LivePlayer {
  WebRtcPlayer(
    this.sessionId, {
    super.timeout,
    super.onIdle,
    RTCVideoRenderer Function()? createRenderer,
    Future<RTCPeerConnection> Function(Map<String, dynamic>)? createPeer,
  }) : _createRenderer = createRenderer ?? RTCVideoRenderer.new,
       _createPeer = createPeer ?? ((config) => createPeerConnection(config));

  final String sessionId;
  final RTCVideoRenderer Function() _createRenderer;
  final Future<RTCPeerConnection> Function(Map<String, dynamic>) _createPeer;
  VoidCallback? _onStart;
  VoidCallback? _onPlay;
  VoidCallback? _onPause;
  VoidCallback? _onStop;
  List<WebRtcIceServer> _iceServers = const [];
  WebRtcIceTransportPolicy _iceTransportPolicy = WebRtcIceTransportPolicy.all;
  _Session? _session;
  C convertDescription(RTCSessionDescription description);
  C convertCandidate(RTCIceCandidate candidate);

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
      isCurrent(session.generation) && identical(_session, session);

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
    if (session == null || isDisposed) {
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
        if (_current(session)) {
          debugPrint(
            '[WebRtcPlayer] Track: kind=${event.track.kind}, streams=${event.streams.length}, videoTracks=${event.streams.isEmpty ? 0 : event.streams.first.getVideoTracks().length}',
          );
        }
        if (_current(session) && event.streams.isNotEmpty) {
          unawaited(setStream(event.streams.first));
        }
      };
      peer.onConnectionState = (state) {
        if (_current(session)) debugPrint('[WebRtcPlayer] Connection: $state');
        if (_current(session) &&
            state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          for (final seconds in [5, 10]) {
            Future<void>.delayed(Duration(seconds: seconds), () {
              if (_current(session)) {
                unawaited(_logStartupStats(peer, seconds));
              }
            });
          }
        }
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          failSession(session.generation);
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
    } catch (error) {
      debugPrint('[WebRtcPlayer] Offer failed: $error');
      failSession(session.generation);
      rethrow;
    } finally {
      done.complete();
    }
  }

  void addCandidate(RTCIceCandidate candidate) {
    final session = _session;
    if (session == null || isDisposed) return;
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
    } catch (error) {
      debugPrint('[WebRtcPlayer] Adding candidate failed: $error');
      failSession(session.generation);
    }
  }

  /// Compatibility entry point; startup now follows playback demand.
  void start() => play();

  @override
  Future<void> startSession(int generation) async {
    final session = _Session(_createRenderer(), generation);
    _session = session;
    session.renderer.onResize = () => _handleFrame(session);
    session.renderer.onFirstFrameRendered = () => _handleFrame(session);
    session.ready = session.renderer.initialize();
    await session.ready;
    if (!_current(session)) return;
    _onStart?.call();
    if (_current(session) && shouldPlay) _onPlay?.call();
  }

  Future<void> setStream(MediaStream? stream) async {
    final session = _session;
    if (session == null || !_current(session)) return;
    session.stream = stream;
    markLoading(session.generation);
    // Serialize bindings and wait for them before disposing the texture.
    session.binding = session.binding
        .then((_) async {
          await session.ready;
          if (!_current(session)) return;
          await session.renderer.setSrcObject(
            stream: stream,
            trackId: stream?.getVideoTracks().firstOrNull?.id,
          );
          debugPrint('[WebRtcPlayer] Renderer stream binding completed');
          if (_current(session) && identical(session.stream, stream)) {
            _handleFrame(session);
          }
        })
        .catchError((Object error) {
          debugPrint('[WebRtcPlayer] Binding stream failed: $error');
          failSession(session.generation);
        });
    await session.binding;
  }

  void _handleFrame(_Session session) {
    if (!_current(session) || session.stream == null || videoSize == null) {
      return;
    }
    markReady(session.generation);
  }

  Future<void> _logStartupStats(RTCPeerConnection peer, int seconds) async {
    try {
      final stats = await peer.getStats();
      for (final report in stats) {
        if (report.type != 'inbound-rtp') continue;
        final values = report.values;
        if (values['kind'] != 'video' && values['mediaType'] != 'video')
          continue;
        debugPrint(
          '[WebRtcPlayer] Video stats at ${seconds}s: packetsReceived=${values['packetsReceived']}, packetsLost=${values['packetsLost']}, nackCount=${values['nackCount']}, pliCount=${values['pliCount']}, framesReceived=${values['framesReceived']}, framesDecoded=${values['framesDecoded']}',
        );
      }
    } catch (error) {
      debugPrint('[WebRtcPlayer] Startup stats unavailable: $error');
    }
  }

  @override
  bool get watchPlaybackProgress => false;

  @override
  Future<num?> readProgress() async {
    final session = _session;
    if (session == null) return null;
    final peer = await session.peer;
    if (peer == null || !_current(session)) return null;
    final stats = await peer.getStats();
    num? frames;
    for (final report in stats) {
      if (report.type != 'inbound-rtp') continue;
      final values = report.values;
      if (values['kind'] != 'video' && values['mediaType'] != 'video') continue;
      final count = values['framesDecoded'] ?? values['framesReceived'];
      if (count is num) frames = (frames ?? 0) + count;
    }
    return frames;
  }

  @override
  void onPlaybackResumed() => _onPlay?.call();

  @override
  void onPlaybackPaused() => _onPause?.call();

  @override
  Future<void> releaseSession() {
    final session = _session;
    _session = null;
    if (session == null) return Future<void>.value();
    session.heartbeat?.cancel();
    final teardown = _release(session);
    _onStop?.call();
    return teardown;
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
    // Remote streams are owned by the peer connection. Closing it removes
    // their native registrations, so disposing them separately can fail.
  }
}

class _Session {
  _Session(this.renderer, this.generation);
  final int generation;
  final RTCVideoRenderer renderer;
  Future<void> ready = Future<void>.value();
  Future<void> binding = Future<void>.value();
  Future<void> signaling = Future<void>.value();
  Future<RTCPeerConnection>? peer;
  final candidates = <RTCIceCandidate>[];
  MediaStream? stream;
  bool hasRemoteDescription = false;
  Timer? heartbeat;
}
