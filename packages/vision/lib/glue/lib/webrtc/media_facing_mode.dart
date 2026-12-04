import 'package:glue/ir.dart';
import 'package:vision/widgets/media/webrtc/media_facing_mode.dart';

final Ir mediaFacingMode = IrObject({
  'user': IrNativeValue(Value(MediaFacingMode.user)),
  'environment': IrNativeValue(Value(MediaFacingMode.environment)),
  'left': IrNativeValue(Value(MediaFacingMode.left)),
  'right': IrNativeValue(Value(MediaFacingMode.right)),
});
