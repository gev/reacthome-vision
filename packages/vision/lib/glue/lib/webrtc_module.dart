import 'package:glue/module.dart';
import 'package:vision/glue/lib/webrtc/media_facing_mode.dart';
import 'package:vision/glue/lib/webrtc/media_track.dart';
import 'package:vision/glue/lib/webrtc/webrtc_accept.dart';
import 'package:vision/glue/lib/webrtc/webrtc_add_candidate.dart';
import 'package:vision/glue/lib/webrtc/webrtc_add_track.dart';
import 'package:vision/glue/lib/webrtc/webrtc_add_tracks.dart';
import 'package:vision/glue/lib/webrtc/webrtc_audio_player.dart';
import 'package:vision/glue/lib/webrtc/webrtc_ice_server.dart';
import 'package:vision/glue/lib/webrtc/webrtc_ice_transport_policy.dart';
import 'package:vision/glue/lib/webrtc/webrtc_video_player.dart';

final ModuleInfo webrtcModule = nativeModule('ffi.vision.webrtc', [
  ('webrtc-live-video-player', webRtcLiveVideoPlayer),
  ('webrtc-live-audio-player', webRtcLiveAudioPlayer),
  ('webrtc-simple-video-player', webRtcSimpleVideoPlayer),
  ('webrtc-simple-audio-player', webRtcSimpleAudioPlayer),
  ('webrtc-add-track', webRtcAddTrack),
  ('webrtc-add-tracks', webRtcAddTracks),
  ('webrtc-accept', webRtcAccept),
  ('webrtc-add-candidate', webRtcAddCandidate),
  ('media-audio-track', mediaAudioTrack),
  ('media-video-track', mediaVideoTrack),
  ('media-stop-track', mediaStopTrack),
  ('facing-mode', mediaFacingMode),
  ('ice-server', iceServer),
  ('ice-transport-policy', webrtcIceTransportPolicy),
]);
