import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:vision/media/webrtc/player_pool.dart';
import 'package:vision/media/webrtc/webrtc_player.dart';
import 'package:vision/widgets/media/webrtc/webrtc_audio_player.dart';
import 'package:vision/widgets/media/webrtc/webrtc_video_player.dart';

import 'webrtc_player_test.dart' as f;
import 'webrtc_simple_player_test.dart' as s;

void main() {
  for (final live in [false, true]) {
    for (final video in [false, true]) {
      testWidgets('background playback: live=$live video=$video', (
        tester,
      ) async {
        final controller = VisibilityDetectorController.instance;
        final oldInterval = controller.updateInterval;
        controller.updateInterval = Duration.zero;
        final renderer = f.FakeRenderer();
        final peer = f.FakePeer();
        final WebRtcPlayer<String> player = live
            ? f.TestPlayer(
                'session',
                createRenderer: () => renderer,
                createPeer: (_) async => peer,
              )
            : s.SimpleTestPlayer(
                createRenderer: () => renderer,
                createPeer: (_) async => peer,
              );
        final pool = PlayerPool<String, WebRtcPlayer<String>>(
          createPlayer: (_) => player,
        );
        final events = <String>[];
        addTearDown(() {
          pool.disposeAll();
          controller.updateInterval = oldInterval;
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        });
        Widget view({bool background = true, bool hidden = false}) =>
            MaterialApp(
              home: TickerMode(
                enabled: !hidden,
                child: Offstage(
                  offstage: hidden,
                  child: video
                      ? WebRtcVideoPlayer<WebRtcPlayer<String>>(
                          playerPool: pool,
                          session: 'session',
                          playInBackground: background,
                          onStart: () => events.add('start'),
                          onPlay: () => events.add('play'),
                          onPause: () => events.add('pause'),
                          onStop: () => events.add('stop'),
                        )
                      : WebRtcAudioPlayer<WebRtcPlayer<String>>(
                          playerPool: pool,
                          session: 'session',
                          playInBackground: background,
                          onStart: () => events.add('start'),
                          onPlay: () => events.add('play'),
                          onPause: () => events.add('pause'),
                          onStop: () => events.add('stop'),
                        ),
                ),
              ),
            );
        await tester.pumpWidget(view(hidden: true));
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(
          events,
          isEmpty,
        ); // An inactive view must not start in background.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpWidget(view());
        await tester.pump();
        await player.acceptOffer(RTCSessionDescription('offer', 'offer'));
        peer.onConnectionState!(
          RTCPeerConnectionState.RTCPeerConnectionStateConnected,
        );
        expect(events, ['start', 'play']);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pumpWidget(view(hidden: true));
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump(const Duration(minutes: 1));
        expect(events, ['start', 'play']);
        expect(renderer.disposed, isFalse);
        expect(peer.closed, isFalse);

        // Inactive permits widget updates while still outside resumed.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        // Updating the flag applies to the existing session.
        await tester.pumpWidget(view(background: false, hidden: true));
        await tester.pump();
        expect(events.last, 'pause');
        await tester.pumpWidget(view(hidden: true));
        await tester.pump();
        expect(events.last, 'play');
        await tester.pump(const Duration(minutes: 1));
        expect(renderer.disposed, isFalse);
        await tester.pumpWidget(view());
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(events, ['start', 'play', 'pause', 'play']);

        // Disposing the view still releases its demand.
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 30));
        expect(events.last, 'stop');
        expect(renderer.disposed, isTrue);
      });
    }
  }
}
