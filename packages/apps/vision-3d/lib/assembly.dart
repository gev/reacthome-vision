import 'package:flutter3d/flutter3d.dart';

/// Render a collection as one mesh without changing the topology of its parts.
final class Assembly extends Shape {
  Assembly(Iterable<Shape> children) : children = List.unmodifiable(children);

  final List<Shape> children;

  @override
  String get name => 'Glue assembly';

  @override
  MeshData build({VertexLayout layout = VertexLayout.standard}) =>
      MeshData.merge([
        for (final child in children) child.build(layout: layout),
      ]);
}

final class Placement extends Shape {
  const Placement(this.child, this.transform, this.color);

  final Shape child;
  final Matrix4 transform;
  final LinearColor? color;

  @override
  String get name => 'Placed ${child.name}';

  @override
  MeshData build({VertexLayout layout = VertexLayout.standard}) {
    final data = child.build(layout: layout).transformed(transform);
    final offset = layout.floatOffsetOf('color');
    final tint = color;
    if (tint != null && offset >= 0) {
      final v = data.vertices;
      for (var i = offset; i < v.length; i += layout.floatsPerVertex) {
        v[i] = tint.r;
        v[i + 1] = tint.g;
        v[i + 2] = tint.b;
        v[i + 3] = 1;
      }
    }
    return data;
  }
}
