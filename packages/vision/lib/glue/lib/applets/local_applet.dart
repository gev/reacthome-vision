import 'package:glue/env.dart';
import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/runtime/local/dynamic/dynamic_local_applet.dart';

Ir localApplet(Env base, DiscoveryStore store) => IrNativeFunc(
  (Ir props) => _createLocalApplet(base, store, props, WidgetProperties(props)),
);

Eval<Ir> _createLocalApplet(
  Env base,
  DiscoveryStore store,
  Ir args,
  WidgetProperties props,
) {
  final id = props.getString('id');
  if (id == null) {
    return throwError(wrongArgumentType(['Applet `id` required']));
  }
  final widget = makeDynamicLocalApplet(
    id: id,
    base: base,
    key: props.key,
    title: props.getString('title') ?? '',
    codePath: props.getString('code-path') ?? '.',
    discoveryStore: store,
    args: args,
  );
  return Eval.pure(IrNativeValue(Value(widget)));
}
