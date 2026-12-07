import 'package:glue/ir.dart';
import 'package:glue/module.dart';
import 'package:vision/glue/lib/media/player.dart';
import 'package:vision/glue/lib/media/provider.dart';
import 'package:vision/glue/lib/media/status.dart';

ModuleInfo mediaModule({required Ir media}) =>
    nativeModule('ffi.vision.media', [
      ('media-file', mediaFile),
      ('media-network', mediaNetwork),
      ('media-asset', mediaAsset),
      ('load-media', media),
      ('media-status', mediaStatus),
      ('media-player', mediaPlayer),
      ('media-play', mediaPlay),
      ('media-pause', mediaPause),
      ('media-stop', mediaStop),
      ('media-loop', mediaLoop),
      ('media-volume', mediaVolume),
      ('media-video-player', mediaVideoPlayer),
    ]);
