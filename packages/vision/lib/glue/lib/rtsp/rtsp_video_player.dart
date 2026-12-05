import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:vision/widgets/media/rtsp/rtsp_video_player.dart';

Ir rtspVideoPlayer = IrNativeFunc(
  (Ir props) => _createRtspVideoPlayer(WidgetProperties(props)),
);

Eval<Ir> _createRtspVideoPlayer(WidgetProperties props) {
  final url = props.getString('url');
  if (url == null) {
    return throwError(
      wrongArgumentType(['Property `url` required for media player']),
    );
  }

  return getRuntime().map((runtime) {
    final widget = RtspVideoPlayer(
      key: props.key,
      playInBackground: props.getBool('play-in-background') ?? false,
      url: url,
      timeout:
          props.getValue<Duration>('timeout') ?? const Duration(seconds: 30),
      width: props.width,
      height: props.height,
      fit: props.getValue<BoxFit>('fit') ?? BoxFit.contain,
    );

    return IrNativeValue(Value(widget));
  });
}
