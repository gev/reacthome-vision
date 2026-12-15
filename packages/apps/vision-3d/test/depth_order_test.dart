import 'package:flutter3d/flutter3d.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vision_3d/assembly.dart';
import 'package:vision_3d/depth_order.dart';

void main() {
  test('opaque faces on each side precede faces behind them', () {
    final box = CuboidShape();
    final source = Assembly([
      for (final z in [0.0, -2.0, 2.0])
        Placement(box, Matrix4.translationValues(0, 0, z), null),
    ]);
    final before = source.build();
    final after = DepthOrderedShape(source).build();
    expect(after.vertices, orderedEquals(before.vertices));
    List<(int, int, int)> triangles(MeshData data) {
      final ids = data.indices;
      return [
        for (var i = 0; i < ids.length; i += 3)
          (ids[i], ids[i + 1], ids[i + 2]),
      ];
    }

    expect(triangles(after), unorderedEquals(triangles(before)));
    final stride = after.layout.floatsPerVertex;
    final nz = after.layout.floatOffsetOf('normal') + 2;
    for (final side in [-1, 1]) {
      final depths = [
        for (final (a, _, _) in triangles(after))
          if (after.vertices[a * stride + nz] * side > 0.9)
            after.vertices[a * stride + 2] * side,
      ];
      expect(depths, [2.5, 2.5, 0.5, 0.5, -1.5, -1.5]);
    }
  });
}
