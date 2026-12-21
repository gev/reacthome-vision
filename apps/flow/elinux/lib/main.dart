import 'dart:async';
import 'dart:io';

import 'package:flow/make_flow_app.dart';
import 'package:flutter/widgets.dart';
import 'package:fvp/fvp.dart' as fvp;

void main() async {
  unawaited(_drainOnTermination());
  fvp.registerWith(
    options: {
      'platforms': ['linux'],
      'video.decoders': ['V4L2M2M', 'rockchip'],
      'lowLatency': 2,
      'global': {'log': 'All', 'ffmpeg.log': 'verbose'},
    },
  );
  runApp(await makeFlowApp());
}

Future<void> _drainOnTermination() async {
  // first cancels the subscription, restoring normal SIGTERM handling.
  await ProcessSignal.sigterm.watch().first;
  try {
    await closeFlowDatabases();
  } finally {
    Process.killPid(pid, ProcessSignal.sigterm);
  }
}
