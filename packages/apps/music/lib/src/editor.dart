import 'dart:io';

import 'package:watcher/watcher.dart';

/// Resolve the editor root and configure its watcher once per process.
final editorRoot = _resolveEditorRoot();

Future<String?> _resolveEditorRoot() async {
  final path = Platform.environment['GLUE_PATH'];
  if (path == null || path.isEmpty) return null;
  final root = await Directory(path).resolveSymbolicLinks();
  if (Platform.isMacOS) {
    // File system events can be absent in sandboxed macOS sessions. Poll only
    // this small development folder. Bundled applications have no watcher.
    registerCustomWatcher('music.glue', (directory, {pollingDelay}) {
      if (directory != root) return null;
      return PollingDirectoryWatcher(
        root,
        pollingDelay: pollingDelay ?? const Duration(milliseconds: 350),
      );
    }, null);
  }
  return root;
}
