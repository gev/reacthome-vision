import 'package:material_ui/material_ui.dart';
import 'package:vision/widgets/media/rtsp/rtsp_video_player.dart';

class RtspAudioPlayer extends RtspVideoPlayer {
  const RtspAudioPlayer({super.key, required super.url, super.timeout,
    super.width, super.height}) : super(audioOnly: true, fit: BoxFit.contain);
}
