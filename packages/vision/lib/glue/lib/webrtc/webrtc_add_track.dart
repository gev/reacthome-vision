import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:vision/glue/webrtc/glue_webrtc_player_pool.dart';
import 'package:vision/widgets/media/webrtc/media_track.dart';

final Ir webRtcAddTrack = IrNativeFunc((Ir ir) {
  final props = WidgetProperties(ir);
  final session = props.getString('session');
  if (session == null) {
    return throwError(
      wrongArgumentType(['Track attachment requires a string `session`']),
    );
  }
  final track = props.getValue<MediaTrack>('track');
  if (track == null) {
    return throwError(
      wrongArgumentType([
        'Expected a captured media track; await creation first',
      ]),
    );
  }
  final player = webRtcPlayerPool.getPlayer(session);
  if (player == null) {
    return throwError(
      RuntimeException(
        'not-found',
        IrString('No WebRTC player acquired for session "$session"'),
      ),
    );
  }
  return Eval.pure(
    IrNativeValue(Value(player.addTracks([track]).then((_) => IrVoid()))),
  );
});
