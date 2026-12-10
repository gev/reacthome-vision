import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/runtime/reactive_runtime.dart';
import 'package:vision/glue/runtime/scope.dart';
import 'package:vision/widgets/logo.dart';

class SplashScreen extends StatefulWidget {
  final String _title;
  final String _route;

  const SplashScreen({required this._title, required this._route, super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  ReactiveRuntime? _runtime;
  Timer? _timer;
  bool _delayElapsed = false;
  bool _retryQueued = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 1), () {
      _delayElapsed = true;
      _attemptNavigation();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final runtime = Scope.of(context).reactiveRuntime;
    if (identical(runtime, _runtime)) return;
    _runtime?.removeListener(_queueRetry);
    _runtime = runtime;
    runtime.addListener(_queueRetry);
    _queueRetry();
  }

  void _queueRetry() {
    if (!_delayElapsed || _retryQueued || _navigated) return;
    _retryQueued = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _retryQueued = false;
      _attemptNavigation();
    });
    binding.ensureVisualUpdate();
  }

  void _attemptNavigation() {
    if (!mounted || _navigated) return;
    _timer?.cancel();
    try {
      Navigator.of(context).pushReplacementNamed(widget._route);
      _navigated = true;
    } catch (_) {
      _timer = Timer(const Duration(seconds: 1), _queueRetry);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _runtime?.removeListener(_queueRetry);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Logo(width: 64),
            const SizedBox(height: 16),
            Text(widget._title),
            const SizedBox(height: 16),
            const CircularProgressIndicator.adaptive(),
          ],
        ),
      ),
    );
  }
}
