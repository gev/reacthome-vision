import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:vision/media/webrtc/player_pool.dart';
import 'package:vision/media/webrtc/webrtc_live_player.dart';
import 'package:vision/widgets/media/webrtc/media_facing_mode.dart';
import 'package:vision/widgets/media/webrtc/media_track.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_transport_policy.dart';
import 'package:vision/widgets/media/webrtc/webrtc_video_player.dart';

class FakeRenderer implements RTCVideoRenderer {
  bool disposed = false;
  Completer<void>? initialization;
  Completer<void>? binding;
  MediaStream? boundStream;
  @override
  Function? onResize;
  @override
  Function? onFirstFrameRendered;
  @override
  int videoWidth = 640;
  @override
  int videoHeight = 480;
  @override
  int? get textureId => disposed ? null : 1;
  @override
  Future<void> initialize() async => await initialization?.future;
  @override
  Future<void> setSrcObject({MediaStream? stream, String? trackId}) async {
    await binding?.future;
    boundStream = stream;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePeer implements RTCPeerConnection {
  bool disposed = false;
  bool closed = false;
  int statsReads = 0;
  Completer<void>? closing;
  Completer<void>? disposing;
  int answers = 0;
  final sentTracks = <MediaStreamTrack>[];
  List<MediaStreamTrack> tracksAtAnswer = [];
  Completer<void>? attaching;
  @override
  Future<RTCRtpSender> addTrack(
    MediaStreamTrack track, [
    MediaStream? stream,
  ]) async {
    await attaching?.future;
    sentTracks.add(track);
    return FakeSender();
  }

  Completer<void>? remote;
  final candidates = <RTCIceCandidate>[];
  @override
  Function(RTCIceCandidate)? onIceCandidate;
  @override
  Function(RTCTrackEvent)? onTrack;
  @override
  Function(RTCPeerConnectionState)? onConnectionState;
  @override
  Future<void> setRemoteDescription(RTCSessionDescription description) async =>
      await remote?.future;
  @override
  Future<RTCSessionDescription> createAnswer([
    Map<String, dynamic>? constraints,
  ]) async {
    answers++;
    tracksAtAnswer = List.of(sentTracks);
    return RTCSessionDescription('answer', 'answer');
  }

  @override
  Future<void> setLocalDescription(RTCSessionDescription description) async {}
  @override
  Future<RTCSessionDescription?> getLocalDescription() async => null;
  @override
  Future<void> addCandidate(RTCIceCandidate candidate) async {
    candidates.add(candidate);
  }

  @override
  Future<List<StatsReport>> getStats([MediaStreamTrack? track]) async {
    statsReads++;
    throw StateError('Connectivity recovery must not poll media statistics');
  }

  @override
  Future<void> close() async {
    await closing?.future;
    closed = true;
  }

  @override
  Future<void> dispose() async {
    await disposing?.future;
    disposed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeSender implements RTCRtpSender {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeTrack implements MediaStreamTrack {
  FakeTrack(this.kind);
  @override
  final String kind;
  @override
  String get id => kind;
  int stops = 0;
  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeCaptureStream extends FakeStream {
  FakeCaptureStream(this.tracks);
  final List<MediaStreamTrack> tracks;
  @override
  Future<void> addTrack(
    MediaStreamTrack track, {
    bool addToNative = true,
  }) async => tracks.add(track);
  @override
  List<MediaStreamTrack> getTracks() => List.of(tracks);
  @override
  Future<void> removeTrack(
    MediaStreamTrack track, {
    bool removeFromNative = true,
  }) async {
    tracks.remove(track);
  }

  @override
  List<MediaStreamTrack> getAudioTracks() =>
      tracks.where((t) => t.kind == 'audio').toList();
  @override
  List<MediaStreamTrack> getVideoTracks() =>
      tracks.where((t) => t.kind == 'video').toList();
}

class FakeStream implements MediaStream {
  bool disposed = false;
  @override
  List<MediaStreamTrack> getVideoTracks() => [];
  @override
  Future<void> dispose() async {
    disposed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class TestPlayer extends WebRtcLivePlayer<String> {
  TestPlayer(
    super.session, {
    super.onIdle,
    super.createRenderer,
    super.createPeer,
    Future<MediaStream> Function()? createRemoteStream,
  }) : super(
         createRemoteStream:
             createRemoteStream ?? (() async => FakeCaptureStream([])),
       );
  @override
  String convertDescription(RTCSessionDescription description) =>
      description.sdp!;
  @override
  String convertCandidate(RTCIceCandidate candidate) => candidate.candidate!;
}

void main() {
  late List<FakeRenderer> renderers;
  late List<FakePeer> peers;
  late List<String> events;
  late PlayerPool<String, TestPlayer> pool;
  setUp(() {
    renderers = [];
    peers = [];
    events = [];
    pool = PlayerPool(
      createPlayer: (key) =>
          TestPlayer(
            key,
            onIdle: () => pool.evictIfUnleased(key),
            createRenderer: () {
              final renderer = FakeRenderer();
              renderers.add(renderer);
              return renderer;
            },
            createPeer: (_) async {
              final peer = FakePeer();
              peers.add(peer);
              return peer;
            },
          )..configure(
            iceServers: [],
            iceTransportPolicy: WebRtcIceTransportPolicy.all,
            onStart: () => events.add('start'),
            onPlay: () => events.add('play'),
            onPause: () => events.add('pause'),
            onStop: () => events.add('stop'),
          ),
    );
  });
  tearDown(() => pool.disposeAll());

  test('capture constraints and explicit idempotent cleanup', () async {
    final audio = FakeTrack('audio');
    final stream = FakeCaptureStream([audio]);
    final handle = await MediaTrack.capture(
      video: false,
      deviceId: 'mic',
      getUserMedia: (constraints) async {
        expect(constraints, {
          'audio': {'deviceId': 'mic'},
          'video': false,
        });
        return stream;
      },
    );
    expect(handle.track, same(audio));
    await Future.wait([handle.stop(), handle.stop()]);
    expect(audio.stops, 1);
    expect(stream.disposed, isTrue);
    expect(handle.isStopped, isTrue);
  });

  test('video capture and invalid capture cleanup', () async {
    final video = FakeTrack('video');
    final stream = FakeCaptureStream([video]);
    final handle = await MediaTrack.capture(
      video: true,
      facingMode: MediaFacingMode.environment,
      getUserMedia: (constraints) async {
        expect(constraints, {
          'audio': false,
          'video': {'facingMode': 'environment'},
        });
        return stream;
      },
    );
    await handle.stop();
    final unexpected = FakeTrack('audio');
    final invalid = FakeCaptureStream([unexpected]);
    await expectLater(
      MediaTrack.capture(video: true, getUserMedia: (_) async => invalid),
      throwsStateError,
    );
    expect(unexpected.stops, 1);
    expect(invalid.disposed, isTrue);
    await expectLater(
      MediaTrack.capture(
        video: false,
        getUserMedia: (_) async => throw StateError('permission denied'),
      ),
      throwsStateError,
    );
  });

  testWidgets(
    'tracks attach before answer, deduplicate and remain caller owned',
    (tester) async {
      final lease = pool.acquire('call')..play();
      await tester.pump();
      final audio = FakeTrack('audio');
      final video = FakeTrack('video');
      final mic = await MediaTrack.capture(
        video: false,
        getUserMedia: (_) async => FakeCaptureStream([audio]),
      );
      final camera = await MediaTrack.capture(
        video: true,
        getUserMedia: (_) async => FakeCaptureStream([video]),
      );
      final adding = lease.player.addTracks([mic, camera, mic]);
      final answer = lease.player.acceptOffer(
        RTCSessionDescription('offer', 'offer'),
      );
      await adding;
      await answer;
      expect(peers, hasLength(1));
      expect(peers.single.tracksAtAnswer, [audio, video]);
      await lease.player.addTracks([mic]);
      expect(peers.single.sentTracks, [audio, video]);
      lease.player.stop();
      await tester.pump();
      expect(audio.stops, 0);
      expect(video.stops, 0);
      await mic.stop();
      await camera.stop();
    },
  );

  testWidgets('pending attachment cannot revive an ended session', (
    tester,
  ) async {
    final lease = pool.acquire('call')..play();
    await tester.pump();
    final audio = FakeTrack('audio');
    final mic = await MediaTrack.capture(
      video: false,
      getUserMedia: (_) async => FakeCaptureStream([audio]),
    );
    await lease.player.addTracks([]);
    final peer = peers.single..attaching = Completer<void>();
    final attaching = lease.player.addTracks([mic]);
    final expectation = expectLater(attaching, throwsStateError);
    await tester.pump();
    lease.player.stop();
    peer.attaching!.complete();
    await expectation;
    expect(audio.stops, 0);
    await mic.stop();
  });

  testWidgets('inactive sessions and stopped tracks reject attachment', (
    tester,
  ) async {
    final lease = pool.acquire('call');
    final mic = await MediaTrack.capture(
      video: false,
      getUserMedia: (_) async => FakeCaptureStream([FakeTrack('audio')]),
    );
    await expectLater(lease.player.addTracks([mic]), throwsStateError);
    lease.play();
    await tester.pump();
    await mic.stop();
    await expectLater(lease.player.addTracks([mic]), throwsStateError);
    expect(peers, isEmpty);
    lease.player.stop();
  });

  testWidgets('widget gates demand on visibility, ticker and app lifecycle', (
    tester,
  ) async {
    final controller = VisibilityDetectorController.instance;
    final oldInterval = controller.updateInterval;
    controller.updateInterval = Duration.zero;
    addTearDown(() {
      controller.updateInterval = oldInterval;
    });
    Widget view({
      bool ticker = true,
      bool hidden = false,
      String id = 'camera',
    }) => MaterialApp(
      home: TickerMode(
        enabled: ticker,
        child: Offstage(
          offstage: hidden,
          child: WebRtcVideoPlayer<TestPlayer>(
            playerPool: pool,
            session: id,
            onStart: () => events.add('start'),
            onPlay: () => events.add('play'),
            onPause: () => events.add('pause'),
            onStop: () => events.add('stop'),
          ),
        ),
      ),
    );
    await tester.pumpWidget(view(ticker: false));
    await tester.pump();
    expect(renderers, isEmpty);
    await tester.pumpWidget(view());
    await tester.pump();
    expect(events, ['start', 'play']);
    await tester.pumpWidget(view(ticker: false));
    await tester.pump();
    expect(events.last, 'pause');
    await tester.pumpWidget(view());
    await tester.pump();
    expect(events.last, 'play');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(events.last, 'pause');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(events.last, 'play');
    await tester.pumpWidget(view(hidden: true));
    await tester.pump();
    expect(events.last, 'pause');
    await tester.pumpWidget(view(id: 'other'));
    await tester.pump();
    expect(renderers, hasLength(2));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
    expect(pool.getPlayer('camera'), isNull);
    expect(pool.getPlayer('other'), isNull);
  });

  testWidgets('shared demand, grace reuse, teardown and eviction', (
    tester,
  ) async {
    final a = pool.acquire('camera');
    final b = pool.acquire('camera');
    expect(a.player, same(b.player));
    expect(renderers, isEmpty);
    a.play();
    b.play();
    await tester.pump();
    expect(events, ['start', 'play']);
    await a.player.acceptOffer(RTCSessionDescription('offer', 'offer'));
    final stream = FakeStream();
    await a.player.setStream(stream);
    a.pause();
    expect(events, ['start', 'play']);
    b.pause();
    await tester.pump(const Duration(seconds: 25));
    expect(renderers.single.disposed, isFalse);
    a.play();
    await tester.pump();
    expect(renderers, hasLength(1));
    expect(a.player.isInitialized, isTrue);
    a.release();
    b.release();
    await tester.pump(const Duration(seconds: 29));
    expect(pool.getPlayer('camera'), same(a.player));
    await tester.pump(const Duration(seconds: 1));
    expect(pool.getPlayer('camera'), isNull);
    expect(renderers.single.disposed, isTrue);
    expect(peers.single.disposed, isTrue);
    expect(peers.single.closed, isTrue);
    expect(stream.disposed, isFalse);
  });

  testWidgets('longest timeout survives idle restart and updates', (
    tester,
  ) async {
    final a = pool.acquire('camera');
    final b = pool.acquire('camera');
    a.player.setLeaseTimeout(a, const Duration(seconds: 2));
    b.player.setLeaseTimeout(b, const Duration(seconds: 5));
    a.play();
    await tester.pump();
    a.pause();
    await tester.pump(const Duration(seconds: 3));
    expect(renderers.single.disposed, isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(renderers.single.disposed, isTrue);
    a.play();
    await tester.pump();
    a.pause();
    await tester.pump(const Duration(seconds: 3));
    expect(renderers.last.disposed, isFalse);
    b.player.setLeaseTimeout(b, const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 2));
    expect(renderers.last.disposed, isTrue);
    a.release();
    b.release();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('never-visible player is evicted without allocating resources', (
    tester,
  ) async {
    final lease = pool.acquire('camera');
    lease.release();
    await tester.pump(const Duration(seconds: 30));
    expect(pool.getPlayer('camera'), isNull);
    expect(renderers, isEmpty);
  });

  testWidgets('late offer cannot revive expired session or start heartbeat', (
    tester,
  ) async {
    final lease = pool.acquire('camera')..play();
    await tester.pump();
    var heartbeats = 0;
    final firstAnswer = lease.player.acceptOffer(
      RTCSessionDescription('offer', 'offer'),
    );
    await firstAnswer;
    final old = peers.single;
    old.remote = Completer<void>();
    final pending = lease.player.acceptOffer(
      RTCSessionDescription('new', 'offer'),
      onHeartbeat: () => heartbeats++,
      heartbeatInterval: const Duration(seconds: 1),
    );
    final expectation = expectLater(pending, throwsStateError);
    await tester.pump();
    lease.pause();
    await tester.pump(const Duration(seconds: 30));
    lease.play();
    await tester.pump();
    old.remote!.complete();
    await tester.pump();
    await expectation;
    expect(old.answers, 1);
    expect(heartbeats, 0);
    expect(lease.player.hasError, isFalse);
    lease.release();
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('heartbeat runs through grace and stops at idle timeout', (
    tester,
  ) async {
    final lease = pool.acquire('camera')..play();
    await tester.pump();
    var beats = 0;
    lease.player.addCandidate(RTCIceCandidate('candidate', null, 0));
    await lease.player.acceptOffer(
      RTCSessionDescription('offer', 'offer'),
      heartbeatInterval: const Duration(seconds: 5),
      onHeartbeat: () => beats++,
    );
    expect(peers.single.candidates, hasLength(1));
    lease.pause();
    await tester.pump(const Duration(seconds: 10));
    expect(beats, 2);
    await tester.pump(const Duration(seconds: 20));
    final finalBeats = beats;
    await tester.pump(const Duration(seconds: 10));
    expect(beats, finalBeats);
    lease.release();
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('startup timeout retries and pause cancels backoff', (
    tester,
  ) async {
    final lease = pool.acquire('camera')..play();
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(lease.player.hasError, isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(renderers, hasLength(2));
    await tester.pump(const Duration(seconds: 10));
    lease.pause();
    await tester.pump(const Duration(seconds: 30));
    expect(renderers, hasLength(2));
    lease.release();
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('audio-only readiness survives binding, playback and resume', (
    tester,
  ) async {
    final lease = pool.acquire('audio')..play();
    await tester.pump();
    final renderer = renderers.single
      ..videoWidth = 0
      ..videoHeight = 0
      ..binding = Completer<void>();
    await lease.player.acceptOffer(RTCSessionDescription('offer', 'offer'));
    final peer = peers.single;
    peer.onConnectionState!(
      RTCPeerConnectionState.RTCPeerConnectionStateConnected,
    );
    final audio = FakeTrack('audio');
    peer.onTrack!(
      RTCTrackEvent(
        streams: [
          FakeCaptureStream([audio]),
        ],
        track: audio,
      ),
    );
    await tester.pump();
    expect(lease.player.hasAudio, isTrue);
    expect(lease.player.isInitialized, isFalse);
    renderer.binding!.complete();
    await tester.pump();
    expect(lease.player.isInitialized, isTrue);
    expect(lease.player.videoSize, isNull);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(seconds: 5));
    }
    expect(lease.player.hasError, isFalse);
    expect(peer.closed, isFalse);
    expect(events, ['start', 'play']);
    lease.pause();
    await tester.pump(const Duration(seconds: 5));
    lease.play();
    await tester.pump(const Duration(seconds: 10));
    expect(lease.player.isInitialized, isTrue);
    expect(renderers, hasLength(1));
    lease.release();
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('connected mixed stream waits for video without reconnecting', (
    tester,
  ) async {
    final lease = pool.acquire('camera')..play();
    await tester.pump();
    renderers.single
      ..videoWidth = 0
      ..videoHeight = 0;
    await lease.player.acceptOffer(RTCSessionDescription('offer', 'offer'));
    peers.single.onConnectionState!(
      RTCPeerConnectionState.RTCPeerConnectionStateConnected,
    );
    final audio = FakeTrack('audio');
    final video = FakeTrack('video');
    peers.single.onTrack!(
      RTCTrackEvent(
        streams: [
          FakeCaptureStream([audio, video]),
        ],
        track: audio,
      ),
    );
    peers.single.onTrack!(RTCTrackEvent(streams: [], track: video));
    await tester.pump();
    expect(lease.player.isInitialized, isFalse);
    await tester.pump(const Duration(seconds: 10));
    expect(lease.player.hasError, isFalse);
    expect(lease.player.isInitialized, isFalse);
    lease.release();
    await tester.pump(const Duration(seconds: 30));
  });

  for (final kind in ['audio', 'video']) {
    testWidgets('$kind connection survives absent media and stream rebinding', (
      tester,
    ) async {
      final lease = pool.acquire(kind)..play();
      await tester.pump();
      renderers.single
        ..videoWidth = 0
        ..videoHeight = 0;
      await lease.player.acceptOffer(RTCSessionDescription('offer', 'offer'));
      final peer = peers.single;
      peer.onConnectionState!(
        RTCPeerConnectionState.RTCPeerConnectionStateConnected,
      );
      await tester.pump(const Duration(seconds: 40));
      expect(lease.player.isInitialized, isFalse);
      expect(lease.player.hasError, isFalse);
      final track = FakeTrack(kind);
      peer.onTrack!(
        RTCTrackEvent(
          streams: [
            FakeCaptureStream([track]),
          ],
          track: track,
        ),
      );
      await tester.pump();
      // Neither missing frames nor readiness may affect connection recovery.
      await tester.pump(const Duration(seconds: 40));
      if (kind == 'video') {
        renderers.single
          ..videoWidth = 640
          ..videoHeight = 480;
        renderers.single.onFirstFrameRendered!();
      }
      expect(lease.player.isInitialized, isTrue);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(seconds: 5));
      }
      if (const bool.fromEnvironment('VISION_WEBRTC_STATS') &&
          kind == 'video') {
        expect(peer.statsReads, greaterThan(0));
      } else {
        expect(peer.statsReads, 0);
      }
      expect(peer.closed, isFalse);
      expect(renderers, hasLength(1));
      lease.pause();
      lease.play();
      await tester.pump(const Duration(seconds: 15));
      expect(lease.player.hasError, isFalse);
      lease.release();
      await tester.pump(const Duration(seconds: 30));
      final reads = peer.statsReads;
      await tester.pump(const Duration(seconds: 10));
      expect(peer.statsReads, reads);
    });
  }

  testWidgets('disconnection recovers within grace or retries after expiry', (
    tester,
  ) async {
    final lease = pool.acquire('camera')..play();
    await tester.pump();
    await lease.player.acceptOffer(RTCSessionDescription('offer', 'offer'));
    final state = peers.single.onConnectionState!;
    state(RTCPeerConnectionState.RTCPeerConnectionStateConnected);
    state(RTCPeerConnectionState.RTCPeerConnectionStateDisconnected);
    await tester.pump(const Duration(seconds: 9));
    expect(lease.player.hasError, isFalse);
    state(RTCPeerConnectionState.RTCPeerConnectionStateConnected);
    await tester.pump(const Duration(seconds: 20));
    expect(peers.single.closed, isFalse);
    state(RTCPeerConnectionState.RTCPeerConnectionStateDisconnected);
    await tester.pump(const Duration(seconds: 9));
    state(RTCPeerConnectionState.RTCPeerConnectionStateDisconnected);
    await tester.pump(const Duration(seconds: 1));
    expect(lease.player.hasError, isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(renderers, hasLength(2));
    state(RTCPeerConnectionState.RTCPeerConnectionStateConnected);
    state(RTCPeerConnectionState.RTCPeerConnectionStateDisconnected);
    state(RTCPeerConnectionState.RTCPeerConnectionStateFailed);
    expect(renderers.last.disposed, isFalse);
    lease.release();
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('pause cancels disconnection grace and resume restarts it', (
    tester,
  ) async {
    final lease = pool.acquire('camera')..play();
    await tester.pump();
    await lease.player.acceptOffer(RTCSessionDescription('offer', 'offer'));
    final state = peers.single.onConnectionState!;
    state(RTCPeerConnectionState.RTCPeerConnectionStateConnected);
    state(RTCPeerConnectionState.RTCPeerConnectionStateDisconnected);
    await tester.pump(const Duration(seconds: 5));
    lease.pause();
    await tester.pump(const Duration(seconds: 15));
    expect(peers.single.closed, isFalse);
    lease.play();
    await tester.pump(const Duration(seconds: 9));
    expect(lease.player.hasError, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(lease.player.hasError, isTrue);
    lease.release();
    await tester.pump(const Duration(seconds: 30));
  });

  for (final failure in [
    RTCPeerConnectionState.RTCPeerConnectionStateFailed,
    RTCPeerConnectionState.RTCPeerConnectionStateClosed,
  ]) {
    testWidgets('$failure retries and successful connection resets backoff', (
      tester,
    ) async {
      final lease = pool.acquire('camera')..play();
      await tester.pump();
      await lease.player.acceptOffer(RTCSessionDescription('offer', 'offer'));
      peers.last.onConnectionState!(failure);
      await tester.pump(const Duration(seconds: 1));
      expect(renderers, hasLength(2));
      await lease.player.acceptOffer(RTCSessionDescription('offer', 'offer'));
      peers.last.onConnectionState!(
        RTCPeerConnectionState.RTCPeerConnectionStateConnected,
      );
      peers.last.onConnectionState!(failure);
      await tester.pump(const Duration(seconds: 1));
      expect(renderers, hasLength(3));
      lease.release();
      await tester.pump(const Duration(seconds: 30));
    });
  }

  for (final streamless in [false, true]) {
    testWidgets(
      'audio arrival preserves video binding; streamless=$streamless',
      (tester) async {
        final lease = pool.acquire('camera')..play();
        await tester.pump();
        await lease.player.acceptOffer(RTCSessionDescription('offer', 'offer'));
        final peer = peers.single;
        peer.onConnectionState!(
          RTCPeerConnectionState.RTCPeerConnectionStateConnected,
        );
        final video = FakeTrack('video');
        final audio = FakeTrack('audio');
        peer.onTrack!(
          RTCTrackEvent(
            streams: streamless
                ? []
                : [
                    FakeCaptureStream([video]),
                  ],
            track: video,
          ),
        );
        await tester.pump();
        final selected = renderers.single.boundStream;
        expect(selected!.getVideoTracks(), [video]);
        peer.onTrack!(
          RTCTrackEvent(
            streams: streamless
                ? []
                : [
                    FakeCaptureStream([audio]),
                  ],
            track: audio,
          ),
        );
        await tester.pump();
        expect(renderers.single.boundStream, same(selected));
        expect(selected.getVideoTracks(), [video]);
        expect(selected.getAudioTracks(), streamless ? [audio] : isEmpty);
        expect(lease.player.hasAudio, isTrue);
        peer.onTrack!(RTCTrackEvent(streams: [], track: audio));
        await tester.pump();
        expect(selected.getAudioTracks(), streamless ? [audio] : isEmpty);
        lease.release();
        await tester.pump(const Duration(seconds: 30));
        expect((selected as FakeCaptureStream).disposed, streamless);
        expect(video.stops, 0);
        expect(audio.stops, 0);
      },
    );
  }

  for (final hungInitialization in [false, true]) {
    testWidgets(
      'cleanup deadline allows restart and safely cleans late resource; initialization=$hungInitialization',
      (tester) async {
        final pending = Completer<void>();
        final created = <FakeRenderer>[];
        final player = TestPlayer(
          'camera',
          createRenderer: () {
            final renderer = FakeRenderer();
            if (created.isEmpty) {
              if (hungInitialization) {
                renderer.initialization = pending;
              } else {
                renderer.binding = pending;
              }
            }
            created.add(renderer);
            return renderer;
          },
        );
        player.play();
        await tester.pump();
        Future<void>? binding;
        if (!hungInitialization) {
          binding = player.setStream(FakeStream());
          await tester.pump();
        }
        player.pause();
        await tester.pump(const Duration(seconds: 30));
        player.play();
        await tester.pump(const Duration(seconds: 4));
        expect(created, hasLength(1));
        expect(created.first.disposed, isFalse);
        await tester.pump(const Duration(seconds: 1));
        expect(created, hasLength(2));
        expect(created.first.disposed, isFalse);
        pending.complete();
        await tester.pump();
        if (binding != null) await binding;
        expect(created.first.disposed, isTrue);
        expect(created.last.disposed, isFalse);
        expect(player.hasError, isFalse);
        player.dispose();
        await tester.pump();
      },
    );
  }

  testWidgets('throwing stop callback preserves teardown sequencing', (
    tester,
  ) async {
    final pending = Completer<void>();
    final created = <FakeRenderer>[];
    final player =
        TestPlayer(
          'camera',
          createRenderer: () {
            final renderer = FakeRenderer();
            if (created.isEmpty) renderer.binding = pending;
            created.add(renderer);
            return renderer;
          },
        )..configure(
          iceServers: [],
          iceTransportPolicy: WebRtcIceTransportPolicy.all,
          onStop: () => throw StateError('callback failure'),
        );
    player.play();
    await tester.pump();
    final binding = player.setStream(FakeStream());
    await tester.pump();
    player.stop();
    player.play();
    await tester.pump();
    expect(created, hasLength(1));
    pending.complete();
    await tester.pump();
    await binding;
    expect(created, hasLength(2));
    expect(created.first.disposed, isTrue);
    player.dispose();
    await tester.pump();
  });

  testWidgets('callbacks can be supplied later and updated', (tester) async {
    final calls = <String>[];
    final player = TestPlayer('camera', createRenderer: FakeRenderer.new);
    void configure({String? name}) => player.configure(
      iceServers: [],
      iceTransportPolicy: WebRtcIceTransportPolicy.all,
      onStop: () {},
      onStart: name == null ? null : () => calls.add(name),
    );
    configure();
    configure(name: 'session');
    configure();
    player.play();
    await tester.pump();
    expect(calls, ['session']);
    player.stop();
    configure(name: 'updated');
    player.play();
    await tester.pump();
    expect(calls, ['session', 'updated']);
    player.dispose();
    await tester.pump();
  });

  for (final hungClose in [true, false]) {
    testWidgets(
      'hung peer cleanup does not block renderer cleanup or restart; close=$hungClose',
      (tester) async {
        final lease = pool.acquire('camera')..play();
        await tester.pump();
        await lease.player.acceptOffer(RTCSessionDescription('offer', 'offer'));
        final pending = Completer<void>();
        final peer = peers.single;
        if (hungClose) {
          peer.closing = pending;
        } else {
          peer.disposing = pending;
        }
        lease.player.stop();
        lease.player.play();
        await tester.pump();
        expect(renderers.single.disposed, isTrue);
        await tester.pump(const Duration(seconds: 5));
        expect(renderers, hasLength(2));
        pending.complete();
        await tester.pump();
        expect(peer.disposed, isTrue);
        expect(renderers.last.disposed, isFalse);
        lease.release();
        await tester.pump(const Duration(seconds: 30));
      },
    );
  }

  testWidgets(
    'late receiving stream is cleaned without binding a new generation',
    (tester) async {
      final pending = Completer<MediaStream>();
      final peer = FakePeer();
      final created = <FakeRenderer>[];
      final player = TestPlayer(
        'camera',
        createPeer: (_) async => peer,
        createRemoteStream: () => pending.future,
        createRenderer: () {
          final renderer = FakeRenderer();
          created.add(renderer);
          return renderer;
        },
      );
      player.play();
      await tester.pump();
      await player.acceptOffer(RTCSessionDescription('offer', 'offer'));
      peer.onTrack!(RTCTrackEvent(streams: [], track: FakeTrack('video')));
      await tester.pump();
      player.stop();
      player.play();
      await tester.pump(const Duration(seconds: 5));
      expect(created, hasLength(2));
      final stream = FakeCaptureStream([]);
      pending.complete(stream);
      await tester.pump();
      expect(stream.disposed, isTrue);
      expect(created.last.boundStream, isNull);
      player.dispose();
      await tester.pump();
    },
  );

  testWidgets('restart waits for pending renderer creation and teardown', (
    tester,
  ) async {
    final init = Completer<void>();
    final renderer = FakeRenderer()..initialization = init;
    var creates = 0;
    final player = TestPlayer(
      'camera',
      createRenderer: () {
        creates++;
        return creates == 1 ? renderer : FakeRenderer();
      },
    );
    player.play();
    await tester.pump();
    player.pause();
    await tester.pump(const Duration(seconds: 30));
    player.play();
    await tester.pump();
    expect(creates, 1);
    init.complete();
    await tester.pump();
    expect(renderer.disposed, isTrue);
    expect(creates, 2);
    player.dispose();
    await tester.pump();
  });
}
