import 'package:glue/module.dart';
import 'package:vision/glue/lib/navigation/can_pop.dart';
import 'package:vision/glue/lib/navigation/current_route.dart';
import 'package:vision/glue/lib/navigation/jump_ot_push.dart';
import 'package:vision/glue/lib/navigation/navigator.dart';
import 'package:vision/glue/lib/navigation/pop.dart';
import 'package:vision/glue/lib/navigation/pop_until.dart';
import 'package:vision/glue/lib/navigation/push.dart';
import 'package:vision/glue/lib/navigation/push_replacement.dart';
import 'package:vision/glue/lib/navigation/remove_route.dart';

/// Navigation module providing navigation functions
final navigationModule = nativeModule('ffi.vision.navigation', [
  ('push', push(false)),
  ('push-root', push(true)),
  ('push-replacement', pushReplacement(false)),
  ('push-replacement-root', pushReplacement(true)),
  ('jump-or-push', jumpOrPush(false)),
  ('jump-or-push-root', jumpOrPush(true)),
  ('pop', pop(false)),
  ('pop-root', pop(true)),
  ('remove-route', removeRoute(false)),
  ('remove-route-root', removeRoute(true)),
  ('current-route?', currentRoute(false)),
  ('current-route-root?', currentRoute(true)),
  ('pop-until', popUntil(false)),
  ('pop-until-root', popUntil(true)),
  ('can-pop?', canPop(false)),
  ('can-pop-root?', canPop(true)),
  ('navigator', navigator),
]);
