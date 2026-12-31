import 'dart:ui';

typedef Drawing = List<(Color, Path)>;

/// Cross-section in millimetres. The material covers the outgoing edge.
final class SectionEdge {
  const SectionEdge(
    this.y,
    this.z,
    this.color,
    this.drawing,
    this.marking,
    this.pitch,
  );

  final double y, z;
  final Color color;
  final Drawing drawing, marking;
  final double? pitch;
}

sealed class SectionPart {
  const SectionPart(
    this.width,
    this.profile, {
    this.x = 0,
    this.y = 0,
    this.z = 0,
    this.reversed = false,
  });

  final double width, x, y, z;
  final bool reversed;
  final List<SectionEdge> profile;

  double get sign => reversed ? -1.0 : 1.0;

  SectionPart place(double dx, double dy, double dz, bool turn) {
    final px = dx + (turn ? -x : x);
    final py = dy + (turn ? -y : y);
    final pz = dz + z;
    final flip = reversed != turn;
    return switch (this) {
      Extrusion box => Extrusion(
        width, box.endColor, profile,
        radiusZ: box.radiusZ, openings: box.openings, inside: box.inside,
        x: px, y: py, z: pz, reversed: flip,
      ),
      Revolution() => Revolution(
        width, profile, x: px, y: py, z: pz, reversed: flip,
      ),
    };
  }
}

final class Extrusion extends SectionPart {
  const Extrusion(
    super.width,
    this.endColor,
    super.profile, {
    this.radiusZ = 0,
    this.openings,
    this.inside = const [],
    super.x,
    super.y,
    super.z,
    super.reversed,
  });

  final Color endColor;
  final double radiusZ;

  /// Cap coordinates viewed along +Z. Contents use the box's local axes.
  final Path? openings;
  final List<SectionPart> inside;

  List<SectionPart> get contents => [
    for (final part in inside) part.place(x, y, z, reversed),
  ];
}

/// A meridian about Z, including both points on the axis. Y is the radius.
final class Revolution extends SectionPart {
  const Revolution(
    super.width,
    super.profile, {
    super.x,
    super.y,
    super.z,
    super.reversed,
  });
}

final class SectionScene {
  SectionScene(Iterable<SectionPart> parts) : parts = List.unmodifiable(parts);
  final List<SectionPart> parts;
}
