import 'package:glue/module.dart';
import 'package:vision/glue/lib/then/then.dart';

final ModuleInfo thenModule = nativeModule('ffi.vision.then', [('then', then)]);
