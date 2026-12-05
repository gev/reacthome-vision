import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:vision/media/webrtc/webrtc_player.dart';

/// A camera session that can recover by invoking onStart again.
abstract class WebRtcLivePlayer<C> extends WebRtcPlayer<C> {
  WebRtcLivePlayer(
    super.session, {
    super.timeout,
    super.onIdle,
    super.createRenderer,
    super.createRemoteStream,
    super.createPeer,
  });

  Timer? _connectionTimer;
  int? _generation;
  bool _connected = false;

  @override
  bool get reconnectOnFailure => true;

  @override
  Future<void> startSession(int generation) {
    _generation = generation;
    _connected = false;
    _watchConnection();
    return super.startSession(generation);
  }

  void _watchConnection() {
    final generation = _generation;
    if (generation == null ||
        !shouldPlay ||
        (_connectionTimer?.isActive ?? false)) {
      return;
    }
    _connectionTimer = Timer(startupTimeout, () => failSession(generation));
  }

  @override
  void onConnectionStateChanged(int generation, RTCPeerConnectionState state) {
    _connected =
        state == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
    if (_connected) {
      _connectionTimer?.cancel();
      resetRetryBackoff(generation);
    } else if (state ==
        RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
      _watchConnection();
    }
    super.onConnectionStateChanged(generation, state);
  }

  @override
  void onPlaybackResumed() {
    if (!_connected) _watchConnection();
    super.onPlaybackResumed();
  }

  @override
  void onPlaybackPaused() {
    _connectionTimer?.cancel();
    super.onPlaybackPaused();
  }

  @override
  Future<void> releaseSession() {
    _connectionTimer?.cancel();
    _generation = null;
    _connected = false;
    return super.releaseSession();
  }
}
