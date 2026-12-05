import 'package:flutter/widgets.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:vision/widgets/media/player.dart';
import 'package:vision/widgets/media/player_lease.dart';

/// Gates a view's playback lease on visibility, ticker mode, and app state.
/// Subclasses acquire their lease before the first build and release it on
/// disposal; changing leases requires calling [syncPlayback].
abstract class PlayerViewState<W extends StatefulWidget, P extends Player>
    extends State<W>
    with WidgetsBindingObserver {
  final Key _visibilityKey = UniqueKey();
  bool _isVisible = false;
  bool _tickerEnabled = true;
  bool _appActive = true;
  bool _foregroundPlayback = false;

  @protected
  bool get playInBackground => false;

  @protected
  PlayerLease<String, P> get playbackLease;

  @protected
  void syncPlayback() {
    // Retain foreground demand while hidden by the app lifecycle itself.
    if (_appActive) _foregroundPlayback = _isVisible && _tickerEnabled;
    if (_foregroundPlayback && (_appActive || playInBackground)) {
      playbackLease.play();
    } else {
      playbackLease.pause();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _appActive = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    // Shared players can notify widgets outside the current build subtree.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) syncPlayback();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    syncPlayback();
  }

  @protected
  Widget trackVisibility({required Widget child}) => VisibilityDetector(
    key: _visibilityKey,
    onVisibilityChanged: (info) {
      if (!mounted) return;
      _isVisible = info.visibleFraction > 0;
      syncPlayback();
    },
    child: child,
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
