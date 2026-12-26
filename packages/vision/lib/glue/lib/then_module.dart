import 'package:glue/module.dart';
import 'package:vision/glue/lib/then/then.dart';

final ModuleInfo thenModule = nativeModule('vision.then', [('then', then)]);
