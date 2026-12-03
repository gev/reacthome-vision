import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:vision/glue/lib/webrtc/webrtc_offer.dart';
import 'package:vision/glue/webrtc/glue_webrtc_player.dart';
import 'package:vision/glue/webrtc/glue_webrtc_player_pool.dart';
import 'package:vision/widgets/media/webrtc/webrtc_audio_player.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_server.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_transport_policy.dart';

Ir webRtcAudioPlayer = IrNativeFunc(
  (Ir props) => _createWebRtcAudioPlayer(WidgetProperties(props)),
);

Eval<Ir> _createWebRtcAudioPlayer(WidgetProperties props) {
  final sessionId = props.getString('session-id');
  if (sessionId == null) {
    return throwError(
      wrongArgumentType(['Property `session-id` required for WebRTC player']),
    );
  }

  return getRuntime().bind((runtime) {
    final widget = WebRtcAudioPlayer<GlueWebRtcPlayer>(
            key: props.key,
            playerPool: webRtcPlayerPool,
            sessionId: sessionId,
            offer: parseWebRtcOffer(props.get('offer')),
            timeout:
                props.getValue<Duration>('timeout') ??
                const Duration(seconds: 30),
            width: props.width,
            height: props.height,
            iceServers: props.getValues<WebRtcIceServer>('ice-servers'),
            iceTransportPolicy:
                props.getValue<WebRtcIceTransportPolicy>(
                  'ice-transport-policy',
                ) ??
                WebRtcIceTransportPolicy.all,
            onStart: props.getVoidCallback('on-start')?.call(runtime),
            onPlay: props.getVoidCallback('on-play')?.call(runtime),
            onPause: props.getVoidCallback('on-pause')?.call(runtime),
            onStop: props.getVoidCallback('on-stop')?.call(runtime),
          );

    return Eval.pure(IrNativeValue(Value(widget)));
  });
}
