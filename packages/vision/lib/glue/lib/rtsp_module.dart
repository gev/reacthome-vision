import 'package:glue/module.dart';
import 'package:vision/glue/lib/rtsp/rtsp_audio_player.dart';
import 'package:vision/glue/lib/rtsp/rtsp_video_player.dart';

final ModuleInfo rtspModule = nativeModule('ffi.vision.rtsp', [
  ('rtsp-video-player', rtspVideoPlayer),
  ('rtsp-audio-player', rtspAudioPlayer),
]);
