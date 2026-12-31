import 'dart:ui' show Offset;

typedef _Segment = (Offset, Offset);

/// Split an even-odd polygon into horizontal bands once when building a mesh.
/// Inside a band no edges cross or end, so each pair bounds a trapezoid.
/// This handles concave profiles, bores and notches with the same winding.
void triangulateLoops(
  List<List<Offset>> loops,
  void Function(Offset, Offset, Offset) triangle,
) {
  final levels = <double>{};
  final edges = <_Segment>[];
  for (final loop in loops) {
    var a = loop.last;
    for (final b in loop) {
      levels.add(b.dy);
      if (a.dy < b.dy) edges.add((a, b));
      if (a.dy > b.dy) edges.add((b, a));
      a = b;
    }
  }

  double x(_Segment e, double y) {
    final (a, b) = e;
    if (y == a.dy) return a.dx;
    if (y == b.dy) return b.dx;
    return a.dx + (b.dx - a.dx) * ((y - a.dy) / (b.dy - a.dy));
  }

  edges.sort((a, b) => a.$1.dy.compareTo(b.$1.dy));
  final active = <_Segment>[];
  final ys = levels.toList()..sort();
  var next = 0;
  for (var i = 1; i < ys.length; i++) {
    final low = ys[i - 1], high = ys[i];
    active.removeWhere((e) => e.$2.dy <= low);
    while (next < edges.length && edges[next].$1.dy <= low) {
      active.add(edges[next++]);
    }
    if (high - low < 1e-8) continue;
    final mid = (low + high) / 2;
    active.sort((a, b) => x(a, mid).compareTo(x(b, mid)));
    for (var j = 0; j < active.length; j += 2) {
      final left = active[j], right = active[j + 1];
      final a = Offset(x(left, low), low), b = Offset(x(right, low), low);
      final c = Offset(x(right, high), high), d = Offset(x(left, high), high);
      if (b.dx - a.dx > 1e-8) triangle(a, b, c);
      if (c.dx - d.dx > 1e-8) triangle(a, c, d);
    }
  }
}
