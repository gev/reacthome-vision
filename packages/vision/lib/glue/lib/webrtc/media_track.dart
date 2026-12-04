import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:vision/widgets/media/webrtc/media_facing_mode.dart';
import 'package:vision/widgets/media/webrtc/media_track.dart';

final Ir mediaAudioTrack = IrNativeFunc((Ir ir) => _capture(ir, video: false));
final Ir mediaVideoTrack = IrNativeFunc((Ir ir) => _capture(ir, video: true));

Eval<Ir> _capture(Ir ir, {required bool video}) {
  final props = WidgetProperties(ir);
  final device = props.get('device-id');
  final facing = props.getValue<MediaFacingMode>('facing-mode');
  if ((device != null && device is! IrString) ||
      (props.get('facing-mode') != null && (!video || facing == null))) {
    return throwError(
      wrongArgumentType([
        'Expected string `device-id` and a video `facing-mode` enum value',
      ]),
    );
  }
  return Eval.pure(
    IrNativeValue(
      Value(
        MediaTrack.capture(
          video: video,
          deviceId: props.getString('device-id'),
          facingMode: facing,
        ).then((track) => IrNativeValue(Value(track))),
      ),
    ),
  );
}

final Ir mediaStopTrack = IrNativeFunc((Ir ir) {
  final track = WidgetProperties(ir).getValue<MediaTrack>('track');
  if (track == null) {
    return throwError(
      wrongArgumentType(['`media-stop-track` requires a captured `track`']),
    );
  }
  return Eval.pure(
    IrNativeValue(Value(track.stop().then<Ir>((_) => IrVoid()))),
  );
});
