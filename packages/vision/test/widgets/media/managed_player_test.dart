import 'dart:async';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:vision/media/managed_player.dart';
import 'package:vision/media/webrtc/player_pool.dart';

class FakeManagedPlayer extends ManagedPlayer {
  FakeManagedPlayer({super.onIdle});

  final sessions = <int>[];
  int releases = 0;
  Completer<void>? cleanup;
  bool throwOnStart = false;

  @override
  Size? get videoSize => null;
  @override
  int? get textureId => null;
  @override
  bool get hasAudio => false;
  @override
  num? readProgress() => null;
  @override
  Future<void> startSession(int generation) async {
    sessions.add(generation);
    if (throwOnStart) throw StateError('startup failed');
    markReady(generation);
  }

  @override
  Future<void> releaseSession() {
    releases++;
    return cleanup?.future ?? Future<void>.value();
  }

  void fail() => failSession(sessions.last);
  void reportReady(int generation) => markReady(generation);
}

void main() {
  late PlayerPool<String, FakeManagedPlayer> pool;
  setUp(() {
    pool = PlayerPool(
      createPlayer: (key) =>
          FakeManagedPlayer(onIdle: () => pool.evictIfUnleased(key)),
    );
  });
  tearDown(() => pool.disposeAll());

  testWidgets('active timeout preference survives repeated idle teardown', (
    tester,
  ) async {
    final lease = pool.acquire('camera');
    final player = lease.player;
    player.setLeaseTimeout(lease, const Duration(seconds: 2));
    for (var cycle = 0; cycle < 2; cycle++) {
      lease.play();
      await tester.pump();
      expect(player.isInitialized, isTrue);
      lease.pause();
      await tester.pump(const Duration(seconds: 2));
      expect(player.releases, cycle + 1);
      expect(player.isInitialized, isFalse);
      expect(pool.getPlayer('camera'), same(player));
    }
    lease.release();
    await tester.pump(const Duration(seconds: 2));
    expect(pool.getPlayer('camera'), isNull);
  });

  testWidgets('never-visible lease is evicted using its configured timeout', (
    tester,
  ) async {
    final lease = pool.acquire('camera');
    lease.player.setLeaseTimeout(lease, const Duration(seconds: 2));
    lease.release();
    await tester.pump(const Duration(seconds: 1));
    expect(pool.getPlayer('camera'), same(lease.player));
    await tester.pump(const Duration(seconds: 1));
    expect(pool.getPlayer('camera'), isNull);
    expect(lease.player.sessions, isEmpty);
    expect(lease.player.releases, 0);
  });

  testWidgets('failure during idle grace still evicts without reconnecting', (
    tester,
  ) async {
    final lease = pool.acquire('camera')..play();
    await tester.pump();
    final player = lease.player;
    lease.release();
    player.fail();
    await tester.pump(const Duration(seconds: 30));
    expect(player.sessions, hasLength(1));
    expect(player.releases, 1);
    expect(player.hasError, isFalse);
    expect(pool.getPlayer('camera'), isNull);
  });

  testWidgets('startup failures use bounded backoff and pause cancels retry', (
    tester,
  ) async {
    final lease = pool.acquire('camera');
    final player = lease.player..throwOnStart = true;
    lease.play();
    await tester.pump();
    expect(player.sessions, hasLength(1));
    for (final delay in [1, 2, 4, 8, 8]) {
      final attempts = player.sessions.length;
      await tester.pump(Duration(milliseconds: delay * 1000 - 1));
      expect(player.sessions, hasLength(attempts));
      await tester.pump(const Duration(milliseconds: 1));
      expect(player.sessions, hasLength(attempts + 1));
      expect(player.hasError, isTrue);
    }
    lease.pause();
    final attempts = player.sessions.length;
    await tester.pump(const Duration(seconds: 30));
    expect(player.sessions, hasLength(attempts));
    expect(player.hasError, isFalse);
  });

  testWidgets('restart waits for cleanup and ignores stale readiness', (
    tester,
  ) async {
    final lease = pool.acquire('camera')..play();
    await tester.pump();
    final player = lease.player;
    final oldGeneration = player.sessions.single;
    final cleanup = Completer<void>();
    player.cleanup = cleanup;
    player.fail();
    await tester.pump(const Duration(seconds: 1));
    expect(player.sessions, hasLength(1));
    player.reportReady(oldGeneration);
    expect(player.isInitialized, isFalse);
    cleanup.complete();
    await tester.pump();
    expect(player.sessions, hasLength(2));
    expect(player.isInitialized, isTrue);
    lease.release();
    await tester.pump(const Duration(seconds: 30));
  });
}
