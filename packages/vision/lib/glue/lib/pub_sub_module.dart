import 'package:glue/module.dart';
import 'package:vision/glue/lib/pub_sub/publish.dart';
import 'package:vision/glue/pub_sub/glue_subscriber.dart';

/// PubSub module exposing server-to-client publications.
ModuleInfo pubSubModule(GlueSubscriber subscriber) {
  return nativeModule('vision.pub-sub', [('publish', publish(subscriber))]);
}
