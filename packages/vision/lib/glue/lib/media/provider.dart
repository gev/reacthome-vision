import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:vision/media/media_provider.dart';

Eval<Ir> Function(Ir props) mediaProviderImpl(
  MediaProvider Function(String src) createProvider,
) =>
    (Ir props) {
      final src = _source(WidgetProperties(props).get('src'));
      if (src == null) {
        return throwError(
          wrongArgumentType([
            'Property `src` should be a `String`, `Symbol` or `DottedSymbol`',
          ]),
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
  final src = _source(props.get('src'));
  if (src == null) {
    return throwError(
      wrongArgumentType([
        'Property `src` should be a `String`, `Symbol` or `DottedSymbol`',
      ]),
    );
  }
  return Eval.pure(
    IrNativeValue(
      Value(AssetMediaProvider(src, package: props.getString('package'))),
    ),
  );
});

String? _source(Ir? value) => switch (value) {
  IrString(:final value) ||
  IrSymbol(:final value) ||
  IrDottedSymbol(:final value) => value,
  _ => null,
};
