import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/webrtc/glue_webrtc_player_pool.dart';
import 'package:vision/media/webrtc/webrtc_player.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_server.dart';
import 'package:vision/widgets/media/webrtc/webrtc_ice_transport_policy.dart';
import 'package:vision/widgets/media/webrtc/webrtc_video_player.dart';

final Ir webRtcLiveVideoPlayer = IrNativeFunc(
  (Ir props) =>
      _createWebRtcVideoPlayer(WidgetProperties(props), createWebRtcLivePlayer),
);

final Ir webRtcSimpleVideoPlayer = IrNativeFunc(
  (Ir props) => _createWebRtcVideoPlayer(
    WidgetProperties(props),
    createWebRtcSimplePlayer,
  ),
);

Eval<Ir> _createWebRtcVideoPlayer(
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
    final widget = WebRtcVideoPlayer<WebRtcPlayer<Ir>>(
      key: props.key,
      playInBackground: props.getBool('play-in-background') ?? false,
      playerPool: webRtcPlayerPool,
      createPlayer: createPlayer,
      session: session,
      timeout:
          props.getValue<Duration>('timeout') ?? const Duration(seconds: 30),
      width: props.width,
      height: props.height,
      fit: props.getValue<BoxFit>('fit') ?? BoxFit.contain,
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
