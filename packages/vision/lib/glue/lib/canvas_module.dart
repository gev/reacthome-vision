import 'package:glue/module.dart';
import 'package:vision/glue/lib/canvas/draw_rect.dart';
import 'package:vision/glue/lib/canvas/enums.dart';
import 'package:vision/glue/lib/canvas/group.dart';
import 'package:vision/glue/lib/canvas/line_to.dart';
import 'package:vision/glue/lib/canvas/move_to.dart';
import 'package:vision/glue/lib/canvas/paint_style.dart';
import 'package:vision/glue/lib/canvas/path.dart';
import 'package:vision/glue/lib/canvas/rect.dart';
import 'package:vision/glue/lib/canvas/relative_arc_to_point.dart';
import 'package:vision/glue/lib/canvas/relative_line_to.dart';
import 'package:vision/glue/lib/canvas/relative_move_to.dart';

final ModuleInfo canvasModule = nativeModule('vision.canvas', [
  ('group', group),
  ('rect-from-ltwh', rectFromLTWH),
  ('rrect-from-rect-and-radius', rrectFromRectAndRadius),
  ('draw-rect', drawRect),
  ('draw-rrect', drawRRect),
  ('paint-style', paintStyle),
  ('path', path),
  ('move-to', moveTo),
  ('line-to', lineTo),
  ('relative-arc-to-point', relativeArcToPoint),
  ('relative-move-to', relativeMoveTo),
  ('relative-line-to', relativeLineTo),

  ('blend-mode', blendMode),
  ('stroke-cap', strokeCap),
  ('stroke-join', strokeJoin),
  ('painting-style', paintingStyle),
  ('filter-quality', filterQuality),
  ('path-fill-type', pathFillType),
  ('clip-op', clipOp),
  ('tile-mode', tileMode),
  ('point-mode', pointMode),
]);
