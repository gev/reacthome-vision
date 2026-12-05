import 'package:glue/ir.dart';
import 'package:vision/glue/lib/media/provider.dart';
import 'package:vision/media/media_provider.dart';

final Ir localMedia = IrNativeFunc(
  mediaProviderImpl(FileMediaProvider.new),
);
