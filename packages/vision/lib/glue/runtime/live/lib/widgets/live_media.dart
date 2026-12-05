import 'package:glue/ir.dart';
import 'package:vision/glue/lib/media/provider.dart';
import 'package:vision/media/media_provider.dart';
import 'package:vision/persistent/assets.dart';

/// Creates media providers backed by the live runtime's asset store.
Ir liveMedia(Assets assets) {
  MediaProvider assetsMedia(String src) =>
      GlueAssetMediaProvider(src, assets.lookup);

  return IrNativeFunc(mediaProviderImpl(assetsMedia));
}
