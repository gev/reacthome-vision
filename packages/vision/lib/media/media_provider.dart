import 'package:fvp/mdk.dart' as fvp;

/// A source that can be opened by [MediaPlayer].
abstract interface class MediaProvider {
  Future<void> setSource(fvp.Player player);
}

class FileMediaProvider implements MediaProvider {
  const FileMediaProvider(this.path);

  final String path;

  @override
  Future<void> setSource(fvp.Player player) async {
    player.media = path;
  }
}

class NetworkMediaProvider implements MediaProvider {
  const NetworkMediaProvider(this.uri);

  final String uri;

  @override
  Future<void> setSource(fvp.Player player) async {
    player.media = uri;
  }
}

class AssetMediaProvider implements MediaProvider {
  const AssetMediaProvider(this.asset, {this.package});

  final String asset;
  final String? package;

  @override
  Future<void> setSource(fvp.Player player) async {
    player.setAsset(asset, package: package);
  }
}

class GlueAssetMediaProvider implements MediaProvider {
  const GlueAssetMediaProvider(this.asset, this.resolveAsset);

  final String asset;
  final Future<String> Function(String) resolveAsset;

  @override
  Future<void> setSource(fvp.Player player) async {
    player.media = await resolveAsset(asset);
  }
}
