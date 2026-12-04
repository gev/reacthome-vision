import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:vision/widgets/media/webrtc/media_facing_mode.dart';

/// An independently owned capture. Attaching it to a peer borrows the track.
/// The creator must call [stop], including when attachment fails.
class MediaTrack {
  MediaTrack._(this.stream, this.track);

  final MediaStream stream;
  final MediaStreamTrack track;
  Future<void>? _stopping;
  bool get isStopped => _stopping != null;

  static Future<MediaTrack> capture({
    required bool video,
    String? deviceId,
    MediaFacingMode? facingMode,
    Future<MediaStream> Function(Map<String, dynamic>)? getUserMedia,
  }) async {
    final constraints = <String, dynamic>{
      'deviceId': ?deviceId,
      if (video && facingMode != null) 'facingMode': facingMode.name,
    };
    final stream = await (getUserMedia ?? navigator.mediaDevices.getUserMedia)({
      'audio': video ? false : (constraints.isEmpty ? true : constraints),
      'video': video ? (constraints.isEmpty ? true : constraints) : false,
    });
    final tracks = video ? stream.getVideoTracks() : stream.getAudioTracks();
    if (tracks.isEmpty) {
      await _release(stream);
      throw StateError(
        'Capture returned no ${video ? 'video' : 'audio'} track',
      );
    }
    return MediaTrack._(stream, tracks.first);
  }

  /// Stops device capture and releases its stream exactly once.
  Future<void> stop() => _stopping ??= _release(stream);

  static Future<void> _release(MediaStream stream) async {
    try {
      await Future.wait(stream.getTracks().map((track) => track.stop()));
    } finally {
      await stream.dispose();
    }
  }
}
