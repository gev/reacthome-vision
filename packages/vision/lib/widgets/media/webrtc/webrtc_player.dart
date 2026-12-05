import 'dart:async';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:vision/widgets/media/live_player.dart';
import 'package:vision/widgets/media/webrtc/media_track.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_server.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_transport_policy.dart';

/// Shared live session with demand-driven startup and delayed native teardown.
/// Signaling is supplied by the caller through the lifecycle callbacks.
abstract class WebRtcPlayer<C> extends LivePlayer {
  WebRtcPlayer(
    this.session, {
    super.timeout,
    super.onIdle,
    RTCVideoRenderer Function()? createRenderer,
    Future<RTCPeerConnection> Function(Map<String, dynamic>)? createPeer,
  }) : _createRenderer = createRenderer ?? RTCVideoRenderer.new,
       _createPeer = createPeer ?? ((config) => createPeerConnection(config));

  final String session;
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
  @override
  bool get hasAudio => _session?.hasAudio ?? false;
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

  Future<RTCPeerConnection> _ensurePeer(_Session session) async {
    final peer = await (session.peer ??= _createPeer({
      'iceServers': _iceServers.map((server) => server.toMap()).toList(),
      'iceTransportPolicy': _iceTransportPolicy.name,
    }));
    _check(session);
    peer.onTrack = (event) {
      if (_current(session) && event.streams.isNotEmpty) {
        if (event.track.kind == 'audio') {
          session.hasAudio = true;
          notifyListeners();
        }
        unawaited(setStream(event.streams.first));
      }
    };
    peer.onConnectionState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        failSession(session.generation);
      }
    };
    return peer;
  }

  /// Borrows captured tracks; the caller retains ownership and must stop them.
  /// Await this before acceptOffer so tracks participate in the answer.
  Future<void> addTracks(Iterable<MediaTrack> tracks) async {
    final session = _session;
    if (session == null || isDisposed) {
      throw StateError('WebRTC session is inactive');
    }
    final localTracks = tracks.toList();
    final previous = session.signaling;
    final done = Completer<void>();
    session.signaling = done.future;
    try {
      await previous;
      _check(session);
      for (final track in localTracks) {
        if (track.isStopped) throw StateError('Media track has stopped');
      }
      final peer = await _ensurePeer(session);
      for (final track in localTracks) {
        _check(session);
        if (track.isStopped) throw StateError('Media track has stopped');
        if (session.localTracks.contains(track)) continue;
        await peer.addTrack(track.track, track.stream);
        _check(session);
        session.localTracks.add(track);
      }
    } catch (error) {
      failSession(session.generation);
      rethrow;
    } finally {
      done.complete();
    }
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
      final peer = await _ensurePeer(session);
      _check(session);
      peer.onIceCandidate = (candidate) {
        if (_current(session)) onCandidate?.call(convertCandidate(candidate));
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
    session.renderer.onResize = () => _updateReadiness(session);
    session.renderer.onFirstFrameRendered = () => _updateReadiness(session);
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
          if (_current(session) && identical(session.stream, stream)) {
            _updateReadiness(session);
          }
        })
        .catchError((Object error) {
          debugPrint('[WebRtcPlayer] Binding stream failed: $error');
          failSession(session.generation);
        });
    await session.binding;
  }

  void _updateReadiness(_Session session) {
    if (!_current(session) || session.stream == null) return;
    // Audio-only streams never produce a video frame. Mark them ready after
    // binding, so setStream's loading state cannot undo audio readiness.
    final audioOnly =
        session.hasAudio && session.stream!.getVideoTracks().isEmpty;
    if (audioOnly || videoSize != null) markReady(session.generation);
  }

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
  final localTracks = <MediaTrack>{};
  MediaStream? stream;
  bool hasRemoteDescription = false;
  bool hasAudio = false;
  Timer? heartbeat;
}
