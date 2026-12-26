import 'package:glue/env.dart';
import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:uuid/uuid.dart';
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/runtime/live/hybrid/hybrid_live_applet.dart';

Ir liveApplet(Env base, DiscoveryStore store) => IrNativeFunc(
  (Ir props) => _createLiveApplet(base, store, props, WidgetProperties(props)),
);

Eval<Ir> _createLiveApplet(
  Env base,
  DiscoveryStore store,
  Ir args,
  WidgetProperties props,
) {
  final id = props.getString('id');
  if (id == null) {
    return throwError(wrongArgumentType(['Applet `id` required']));
  }
  try {
    final peer = Uuid.parseAsByteList(id);
    final title = props.getString('title') ?? '';
    final widget = makeHybridLiveApplet(
      id: id,
      base: base,
      title: title,
      peer: peer,
      discoveryStore: store,
      args: args,
      key: props.key,
    );
    return Eval.pure(IrNativeValue(Value(widget)));
  } catch (e) {
    return throwError(wrongArgumentType(['Applet `id` must be a valid UUID']));
  }
}
