import 'package:glue/ir.dart';
import 'package:vision/media/media_player.dart';

final Ir mediaStatus = IrObject({
  for (final status in MediaPlaybackStatus.values)
    status.name: IrNativeValue(Value(status)),
});
