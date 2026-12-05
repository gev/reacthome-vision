import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:vision/glue/webrtc/glue_webrtc_player_pool.dart';
import 'package:vision/media/webrtc/webrtc_player.dart';
import 'package:vision/widgets/media/webrtc/webrtc_audio_player.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_server.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_transport_policy.dart';

final Ir webRtcLiveAudioPlayer = IrNativeFunc(
  (Ir props) =>
      _createWebRtcAudioPlayer(WidgetProperties(props), createWebRtcLivePlayer),
);

final Ir webRtcSimpleAudioPlayer = IrNativeFunc(
  (Ir props) => _createWebRtcAudioPlayer(
    WidgetProperties(props),
    createWebRtcSimplePlayer,
  ),
);

Eval<Ir> _createWebRtcAudioPlayer(
  WidgetProperties props,
  WebRtcPlayer<Ir> Function(String) createPlayer,
) {
  final session = props.getString('session');
  if (session == null) {
    return throwError(
      wrongArgumentType(['Property `session` required for WebRTC player']),
    );
  }

  return getRuntime().bind((runtime) {
    final onConnectionState = props
        .getCallback<Ir>('on-connection-state')
        ?.call(runtime);
    final widget = WebRtcAudioPlayer<WebRtcPlayer<Ir>>(
      key: props.key,
      playInBackground: props.getBool('play-in-background') ?? false,
      playerPool: webRtcPlayerPool,
      createPlayer: createPlayer,
      session: session,
      timeout:
          props.getValue<Duration>('timeout') ?? const Duration(seconds: 30),
      width: props.width,
      height: props.height,
      iceServers: props.getValues<WebRtcIceServer>('ice-servers'),
      iceTransportPolicy:
          props.getValue<WebRtcIceTransportPolicy>('ice-transport-policy') ??
          WebRtcIceTransportPolicy.all,
      onStart: props.getVoidCallback('on-start')?.call(runtime),
      onPlay: props.getVoidCallback('on-play')?.call(runtime),
      onPause: props.getVoidCallback('on-pause')?.call(runtime),
      onStop: props.getVoidCallback('on-stop')?.call(runtime),
      onError: props.getVoidCallback('on-error')?.call(runtime),
      onConnectionState: onConnectionState == null
          ? null
          : (state) => onConnectionState(IrString(state.name)),
    );

    return Eval.pure(IrNativeValue(Value(widget)));
  });
}
