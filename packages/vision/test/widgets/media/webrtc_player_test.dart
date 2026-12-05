import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:vision/widgets/media/player_pool.dart';
import 'package:vision/widgets/media/webrtc/media_facing_mode.dart';
import 'package:vision/widgets/media/webrtc/media_track.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_transport_policy.dart';
import 'package:vision/widgets/media/webrtc/webrtc_player.dart';
import 'package:vision/widgets/media/webrtc/webrtc_video_player.dart';

class FakeRenderer implements RTCVideoRenderer {
  bool disposed = false;
  Completer<void>? initialization;
  Completer<void>? binding;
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
  Future<void> setSrcObject({MediaStream? stream, String? trackId}) async =>
      await binding?.future;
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
  int frames = 1;
  bool audioOnly = false;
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
  Future<List<StatsReport>> getStats([MediaStreamTrack? track]) async => [
    if (audioOnly)
      StatsReport('audio', 'inbound-rtp', 0, {
        'kind': 'audio',
        'packetsReceived': 100,
      })
    else
      StatsReport('video', 'inbound-rtp', 0, {
        'kind': 'video',
        'framesDecoded': frames,
      }),
  ];
  @override
  Future<void> close() async {
    closed = true;
  }

  @override
  Future<void> dispose() async {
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
  List<MediaStreamTrack> getTracks() => tracks;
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

class TestPlayer extends WebRtcPlayer<String> {
  TestPlayer(
    super.session, {
    super.onIdle,
    super.createRenderer,
    super.createPeer,
  });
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
    final peer = peers.single..audioOnly = true;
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

  testWidgets(
    'audio arrival does not bypass video readiness in mixed streams',
    (tester) async {
      final lease = pool.acquire('camera')..play();
      await tester.pump();
      renderers.single
        ..videoWidth = 0
        ..videoHeight = 0;
      await lease.player.acceptOffer(RTCSessionDescription('offer', 'offer'));
      final audio = FakeTrack('audio');
      peers.single.onTrack!(
        RTCTrackEvent(
          streams: [
            FakeCaptureStream([audio, FakeTrack('video')]),
          ],
          track: audio,
        ),
      );
      await tester.pump();
      expect(lease.player.isInitialized, isFalse);
      await tester.pump(const Duration(seconds: 10));
      expect(lease.player.hasError, isTrue);
      lease.release();
      await tester.pump(const Duration(seconds: 30));
    },
  );

  testWidgets('stalled video reconnects and old callbacks are ignored', (
    tester,
  ) async {
    final lease = pool.acquire('camera')..play();
    await tester.pump();
    await lease.player.acceptOffer(RTCSessionDescription('offer', 'offer'));
    await lease.player.setStream(FakeStream());
    final oldCallback = peers.single.onConnectionState!;
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 5));
    }
    expect(lease.player.hasError, isTrue);
    await tester.pump(const Duration(seconds: 1));
    oldCallback(RTCPeerConnectionState.RTCPeerConnectionStateFailed);
    expect(renderers.last.disposed, isFalse);
    lease.release();
    await tester.pump(const Duration(seconds: 30));
  });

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
