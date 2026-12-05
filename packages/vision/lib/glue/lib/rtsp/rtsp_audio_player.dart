import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:vision/widgets/media/rtsp/rtsp_audio_player.dart';

Ir rtspAudioPlayer = IrNativeFunc(
  (Ir props) => _createRtspAudioPlayer(WidgetProperties(props)),
);

Eval<Ir> _createRtspAudioPlayer(WidgetProperties props) {
  final url = props.getString('url');
  if (url == null) {
    return throwError(
      wrongArgumentType(['Property `url` required for media player']),
    );
  }

  return getRuntime().map((runtime) {
    final widget = RtspAudioPlayer(
      key: props.key,
      playInBackground: props.getBool('play-in-background') ?? false,
      url: url,
      timeout:
          props.getValue<Duration>('timeout') ?? const Duration(seconds: 30),
      width: props.width,
      height: props.height,
    );

    return IrNativeValue(Value(widget));
  });
}
