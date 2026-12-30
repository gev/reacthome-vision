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

final class EquipmentPart {
  const EquipmentPart(
    this.width,
    this.endColor,
    this.profile, {
    this.x = 0,
    this.y = 0,
    this.z = 0,
    this.reversed = false,
  });

  final double width, x, y, z;
  final bool reversed;
  final Color endColor;
  final List<SectionEdge> profile;

  double get sign => reversed ? -1.0 : 1.0;

  EquipmentPart place(double dx, double dy, double dz, bool turn) {
    return EquipmentPart(
      width,
      endColor,
      profile,
      x: dx + (turn ? -x : x),
      y: dy + (turn ? -y : y),
      z: dz + z,
      reversed: reversed != turn,
    );
  }
}

final class Equipment {
  Equipment(Iterable<EquipmentPart> parts) : parts = List.unmodifiable(parts);
  final List<EquipmentPart> parts;
}
