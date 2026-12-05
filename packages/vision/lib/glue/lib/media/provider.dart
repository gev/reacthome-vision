import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:vision/media/media_provider.dart';

Eval<Ir> Function(Ir props) mediaProviderImpl(
  MediaProvider Function(String src) createProvider,
) =>
    (Ir props) {
      final src = WidgetProperties(props).getString('src');
      if (src == null) {
        return throwError(
          wrongArgumentType(['Property `src` required for media provider']),
        );
      }
      return Eval.pure(IrNativeValue(Value(createProvider(src))));
    };

final Ir mediaFile = IrNativeFunc(mediaProviderImpl(FileMediaProvider.new));
final Ir mediaNetwork = IrNativeFunc(
  mediaProviderImpl(NetworkMediaProvider.new),
);

final Ir mediaAsset = IrNativeFunc((Ir ir) {
  final props = WidgetProperties(ir);
  final src = props.getString('src');
  if (src == null) {
    return throwError(
      wrongArgumentType(['Property `src` required for media asset']),
    );
  }
  return Eval.pure(
    IrNativeValue(
      Value(AssetMediaProvider(src, package: props.getString('package'))),
    ),
  );
});
