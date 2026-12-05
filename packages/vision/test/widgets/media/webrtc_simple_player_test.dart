import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:vision/glue/webrtc/glue_webrtc_player.dart';
import 'package:vision/glue/webrtc/glue_webrtc_player_pool.dart';
import 'package:vision/media/webrtc/webrtc_simple_player.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_transport_policy.dart';

import 'webrtc_player_test.dart' as f;

class SimpleTestPlayer extends WebRtcSimplePlayer<String> {
  SimpleTestPlayer({required super.createRenderer, required super.createPeer})
    : super('call', createRemoteStream: () async => f.FakeCaptureStream([]));
  @override
  String convertDescription(RTCSessionDescription description) =>
      description.sdp!;
  @override
  String convertCandidate(RTCIceCandidate candidate) => candidate.candidate!;
}

void main() {
  test('one pool selects a player on first acquisition and shares it', () {
    addTearDown(webRtcPlayerPool.disposeAll);
    final live = webRtcPlayerPool.acquire(
      'camera',
      createPlayer: createWebRtcLivePlayer,
    );
    final call = webRtcPlayerPool.acquire(
      'call',
      createPlayer: createWebRtcSimplePlayer,
    );
    expect(live.player, isA<GlueWebRtcLivePlayer>());
    expect(call.player, isA<GlueWebRtcSimplePlayer>());
    expect(webRtcPlayerPool.getPlayer('camera'), same(live.player));
    expect(webRtcPlayerPool.getPlayer('call'), same(call.player));
    final shared = webRtcPlayerPool.acquire(
      'camera',
      createPlayer: (_) => throw StateError('must reuse the existing player'),
    );
    expect(shared.player, same(live.player));
  });

  testWidgets('incoming call has no startup timeout or automatic recovery', (
    tester,
  ) async {
    var starts = 0;
    var errors = 0;
    final renderers = <f.FakeRenderer>[];
    final peers = <f.FakePeer>[];
    final states = <RTCPeerConnectionState>[];
    final player =
        SimpleTestPlayer(
          createRenderer: () {
            final renderer = f.FakeRenderer();
            renderers.add(renderer);
            return renderer;
          },
          createPeer: (_) async {
            final peer = f.FakePeer();
            peers.add(peer);
            return peer;
          },
        )..configure(
          iceServers: [],
          iceTransportPolicy: WebRtcIceTransportPolicy.all,
          onStart: () => starts++,
          onError: () => errors++,
          onConnectionState: states.add,
        );
    player.play();
    await tester.pump();
    await tester.pump(const Duration(minutes: 2));
    expect(starts, 1);
    expect(player.hasError, isFalse);
    await player.acceptOffer(RTCSessionDescription('offer', 'offer'));
    final state = peers.single.onConnectionState!;
    state(RTCPeerConnectionState.RTCPeerConnectionStateDisconnected);
    await tester.pump(const Duration(minutes: 2));
    expect(peers.single.closed, isFalse);
    expect(starts, 1);
    state(RTCPeerConnectionState.RTCPeerConnectionStateFailed);
    await tester.pump();
    expect(player.hasError, isTrue);
    expect(errors, 1);
    expect(states, [
      RTCPeerConnectionState.RTCPeerConnectionStateDisconnected,
      RTCPeerConnectionState.RTCPeerConnectionStateFailed,
    ]);
    await tester.pump(const Duration(minutes: 2));
    player.pause();
    player.play();
    await tester.pump();
    expect(starts, 1); // Focus changes cannot recreate an incoming call.
    expect(renderers, hasLength(1));
    player.start(); // An explicit external request can start a new session.
    await tester.pump();
    expect(starts, 2);
    expect(renderers, hasLength(2));
    state(RTCPeerConnectionState.RTCPeerConnectionStateFailed);
    expect(errors, 1); // Old callbacks cannot fail the new session.
    player.dispose();
    await tester.pump();
  });

  testWidgets('idle expiry cannot restart an incoming call on resume', (
    tester,
  ) async {
    var starts = 0;
    final player =
        SimpleTestPlayer(
          createRenderer: f.FakeRenderer.new,
          createPeer: (_) async => f.FakePeer(),
        )..configure(
          iceServers: [],
          iceTransportPolicy: WebRtcIceTransportPolicy.all,
          onStart: () => starts++,
        );
    player.play();
    await tester.pump();
    player.pause();
    await tester.pump(const Duration(seconds: 30));
    player.play();
    await tester.pump();
    expect(starts, 1);
    player.dispose();
    await tester.pump();
  });
}
