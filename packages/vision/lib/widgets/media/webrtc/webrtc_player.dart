import 'dart:async';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:vision/media/managed_player.dart';
import 'package:vision/widgets/media/webrtc/media_track.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_server.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_transport_policy.dart';

/// Shared live session with demand-driven startup and delayed native teardown.
/// Signaling is supplied by the caller through the lifecycle callbacks.
abstract class WebRtcPlayer<C> extends ManagedPlayer {
  WebRtcPlayer(
    this.session, {
    super.timeout,
    super.onIdle,
    RTCVideoRenderer Function()? createRenderer,
    Future<MediaStream> Function()? createRemoteStream,
    Future<RTCPeerConnection> Function(Map<String, dynamic>)? createPeer,
  }) : _createRemoteStream =
           createRemoteStream ??
           (() => createLocalMediaStream('remote-playback')),
       _createRenderer = createRenderer ?? RTCVideoRenderer.new,
       _createPeer = createPeer ?? ((config) => createPeerConnection(config));

  final String session;
  final Future<MediaStream> Function() _createRemoteStream;
  bool _signalingConfigured = false;

  @protected
  Duration get teardownTimeout => const Duration(seconds: 5);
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

  /// The first signaling configuration belongs to this pooled session.
  /// Additional views and rebuilds must not replace its callbacks.
  void configure({
    required List<WebRtcIceServer> iceServers,
    required WebRtcIceTransportPolicy iceTransportPolicy,
    VoidCallback? onStart,
    VoidCallback? onPlay,
    VoidCallback? onPause,
    VoidCallback? onStop,
  }) {
    if (_signalingConfigured) return;
    _iceServers = List.unmodifiable(iceServers);
    _iceTransportPolicy = iceTransportPolicy;
    _onStart = onStart;
    _onPlay = onPlay;
    _onPause = onPause;
    _onStop = onStop;
    _signalingConfigured =
        onStart != null || onPlay != null || onPause != null || onStop != null;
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
      if (!_current(session)) return;
      // Preserve native stream ownership where available. In particular, do
      // not look up an already-associated remote track by a globally shared ID.
      // Web playback and streamless tracks need an owned receiving container.
      unawaited(
        _run((session) async {
          final MediaStream stream;
          if (!kIsWeb && event.streams.isNotEmpty) {
            stream = event.streams.first;
          } else {
            stream = await (session.remoteStream ??= _createRemoteStream());
            _check(session);
            if (!session.remoteTrackIds.add(event.track.id)) return;
            await stream.addTrack(event.track);
            _check(session);
          }
          if (event.track.kind == 'audio') session.hasAudio = true;
          if (stream.getVideoTracks().isNotEmpty ||
              session.stream == null ||
              session.stream!.getVideoTracks().isEmpty) {
            await _bindStream(session, stream);
          } else {
            notifyListeners();
          }
        }).catchError((Object _) {
          // _run has already reported the error and failed the session.
        }),
      );
    };
    peer.onConnectionState = (state) {
      if (!_current(session)) return;
      session.connectionState = state;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        session.connectionTimer?.cancel();
        resetRetryBackoff(session.generation);
      } else if (state ==
          RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        _watchConnection(session);
      }
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        failSession(session.generation);
      }
    };
    return peer;
  }

  // Both initial connection and transient disconnection get a grace period.
  // Media arrival and renderer readiness never restart this timer.
  void _watchConnection(_Session session) {
    if (!_current(session) ||
        !shouldPlay ||
        (session.connectionTimer?.isActive ?? false)) {
      return;
    }
    session.connectionTimer = Timer(startupTimeout, () {
      if (_current(session) && shouldPlay) {
        debugPrint('[WebRtcPlayer] Connection timed out');
        failSession(session.generation);
      }
    });
  }

  /// Borrows captured tracks; the caller retains ownership and must stop them.
  /// Await this before acceptOffer so tracks participate in the answer.
  Future<void> addTracks(Iterable<MediaTrack> tracks) async {
    final localTracks = tracks.toList();
    return _run((session) async {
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
    });
  }

  /// Serializes offers so renegotiation cannot race remote descriptions.
  Future<C> acceptOffer(
    RTCSessionDescription offer, {
    void Function(C candidate)? onCandidate,
    Duration heartbeatInterval = const Duration(seconds: 30),
    VoidCallback? onHeartbeat,
  }) async {
    if (onHeartbeat != null && heartbeatInterval <= Duration.zero) {
      throw ArgumentError.value(heartbeatInterval, 'heartbeatInterval');
    }
    return _run((session) async {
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
    });
  }

  // Native operations run in order; teardown waits for the current operation.
  Future<T> _run<T>(Future<T> Function(_Session) action) async {
    final session = _session;
    if (session == null || isDisposed) {
      throw StateError('WebRTC session is inactive');
    }
    final previous = session.pending;
    final done = Completer<void>();
    session.pending = done.future;
    try {
      await previous;
      _check(session);
      return await action(session);
    } catch (error) {
      debugPrint('[WebRtcPlayer] Operation failed: $error');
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
    _watchConnection(session);
    session.renderer.onResize = () => _updateReadiness(session);
    session.renderer.onFirstFrameRendered = () => _updateReadiness(session);
    await _run((session) async {
      await session.renderer.initialize();
      if (!_current(session)) return;
      _onStart?.call();
      if (_current(session) && shouldPlay) _onPlay?.call();
    });
  }

  Future<void> setStream(MediaStream? stream) async {
    if (_session == null || isDisposed) return;
    await _run((session) => _bindStream(session, stream));
  }

  Future<void> _bindStream(_Session session, MediaStream? stream) async {
    session.stream = stream;
    markLoading(session.generation);
    await session.renderer.setSrcObject(
      stream: stream,
      trackId: stream?.getVideoTracks().firstOrNull?.id,
    );
    _updateReadiness(session);
  }

  void _updateReadiness(_Session session) {
    if (!_current(session) || session.stream == null) return;
    // Audio-only streams never produce a video frame. Mark them ready after
    // binding, so setStream's loading state cannot undo audio readiness.
    final audioOnly =
        session.hasAudio && session.stream!.getVideoTracks().isEmpty;
    if (audioOnly || videoSize != null) {
      markReady(session.generation);
    }
  }

  @override
  bool get watchStartupReadiness => false;

  @override
  bool get watchPlaybackProgress => false;

  @override
  num? readProgress() => null;

  @override
  void onPlaybackResumed() {
    final session = _session;
    if (session != null &&
        session.connectionState !=
            RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
      _watchConnection(session);
    }
    _onPlay?.call();
  }

  @override
  void onPlaybackPaused() {
    _session?.connectionTimer?.cancel();
    _onPause?.call();
  }

  @override
  Future<void> releaseSession() {
    final session = _session;
    _session = null;
    if (session == null) return Future<void>.value();
    session.heartbeat?.cancel();
    session.connectionTimer?.cancel();
    final teardown = _release(session);
    try {
      _onStop?.call();
    } catch (error) {
      debugPrint('[WebRtcPlayer] Stop callback failed: $error');
    }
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

    session.renderer.onResize = null;
    session.renderer.onFirstFrameRendered = null;
    // Independent resource lanes: a stuck peer must not prevent renderer cleanup.
    // Do not dispose a renderer while initialization/binding can still mutate it.
    // After the deadline, these old-generation tasks remain responsible for
    // their resources and finish cleanup if the native operation returns later.
    final cleanupTasks = Future.wait([
      cleanup(() async {
        final peer = await session.peer;
        if (peer != null) {
          await cleanup(peer.close);
          await cleanup(peer.dispose);
        }
      }),
      cleanup(() async {
        await cleanup(() async => await session.pending);
        await cleanup(session.renderer.dispose);
        final stream = await session.remoteStream;
        if (stream != null) {
          // These tracks belong to the peer. Empty our container before
          // disposal so platform cleanup cannot stop/detach borrowed tracks.
          for (final track in stream.getTracks()) {
            await stream.removeTrack(track);
          }
          await cleanup(stream.dispose);
        }
      }),
    ]);
    try {
      await cleanupTasks.timeout(teardownTimeout);
    } on TimeoutException {
      debugPrint(
        '[WebRtcPlayer] Cleanup timed out; retaining late cleanup for retired session',
      );
    }
  }
}

class _Session {
  _Session(this.renderer, this.generation);
  final int generation;
  final RTCVideoRenderer renderer;
  Future<void>? pending;
  Future<MediaStream>? remoteStream;
  final remoteTrackIds = <String?>{};
  Future<RTCPeerConnection>? peer;
  final candidates = <RTCIceCandidate>[];
  final localTracks = <MediaTrack>{};
  MediaStream? stream;
  bool hasRemoteDescription = false;
  bool hasAudio = false;
  Timer? heartbeat;
  Timer? connectionTimer;
  RTCPeerConnectionState connectionState =
      RTCPeerConnectionState.RTCPeerConnectionStateNew;
}
