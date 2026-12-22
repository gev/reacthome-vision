import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:vision/media/webrtc/decoder_diagnostics.dart';

class _Peer extends Fake implements RTCPeerConnection {
  int reads = 0;
  late Future<List<StatsReport>> Function() read;

  @override
  Future<List<StatsReport>> getStats([MediaStreamTrack? track]) {
    reads++;
    return read();
  }
}

void main() {
  const interval = Duration(seconds: 5);
  late _Peer peer;
  late List<String> messages;

  setUp(() {
    peer = _Peer();
    messages = [];
  });

  testWidgets(
    'resolves codec, ignores unrelated reports and logs only metrics',
    (tester) async {
      peer.read = () async => [
        StatsReport('private-id', 'inbound-rtp', 0, {
          'kind': 'video',
          'codecId': 'c',
          'decoderImplementation': 'FFmpeg',
          'powerEfficientDecoder': false,
          'frameWidth': 640,
          'frameHeight': 360,
          'framesPerSecond': 30,
          'framesDecoded': 200,
          'framesDropped': 3,
          'totalDecodeTime': 0.5,
          'trackIdentifier': 'private-track',
        }),
        StatsReport('a', 'inbound-rtp', 0, {'kind': 'audio'}),
        StatsReport('o', 'outbound-rtp', 0, {'kind': 'video'}),
        StatsReport('c', 'codec', 0, {'mimeType': 'video/H264'}),
      ];
      final stats = DecoderDiagnostics(peer, 7, log: messages.add);
      await tester.pump(interval);
      expect(
        messages.single,
        '[WebRTC decoder] texture=7 video=1 codec=video/H264 '
        'decoder=FFmpeg powerEfficient=false size=640x360 fps=30 '
        'decoded=200 dropped=3 meanDecodeMs=2.500',
      );
      stats.dispose();
      await tester.pump(interval);
      expect(peer.reads, 1);
    },
  );

  testWidgets('retries stats errors and distinguishes unknown from zero', (
    tester,
  ) async {
    peer.read = () async => throw StateError('sensitive');
    final stats = DecoderDiagnostics(peer, 9, log: messages.add);
    await tester.pump(interval);
    expect(messages.single, '[WebRTC decoder] texture=9 stats unavailable');
    peer.read = () async => [
      StatsReport('a', 'inbound-rtp', 0, {'kind': 'audio'}),
    ];
    await tester.pump(interval);
    expect(messages.last, contains('no inbound video stats'));
    peer.read = () async => [
      StatsReport('v', 'inbound-rtp', 0, {
        'mediaType': 'video',
        'framesDecoded': 0,
        'totalDecodeTime': 0,
      }),
    ];
    await tester.pump(interval);
    expect(messages.last, contains('decoder=unknown powerEfficient=unknown'));
    expect(messages.last, endsWith('decoded=0 dropped=? meanDecodeMs=?'));
    stats.dispose();
  });

  testWidgets('never overlaps requests or logs after disposal', (tester) async {
    final pending = Completer<List<StatsReport>>();
    peer.read = () => pending.future;
    final stats = DecoderDiagnostics(peer, 1, log: messages.add);
    await tester.pump(interval);
    await tester.pump(interval);
    expect(peer.reads, 1);
    stats.dispose();
    pending.complete([]);
    await tester.pump();
    expect(messages, isEmpty);
  });
}
