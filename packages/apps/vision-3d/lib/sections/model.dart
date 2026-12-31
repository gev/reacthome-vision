import 'dart:math' as math;
import 'dart:ui';

typedef Drawing = List<(Color, Path)>;

/// A shared decoded image. Insets are millimetres in face coordinates.
final class FaceImage {
  const FaceImage(this.image, this.left, this.top, this.right, this.bottom);

  final Image image;
  final double left, top, right, bottom;

  Rect destination(double width, double height) {
    final box = Rect.fromLTRB(left, top, width - right, height - bottom);
    if (box.isEmpty) throw const FormatException('Image insets must fit the face');
    final scale = math.min(box.width / image.width, box.height / image.height);
    return Rect.fromCenter(
      center: box.center,
      width: image.width * scale,
      height: image.height * scale,
    );
  }

  void draw(Canvas canvas, double width, double height) {
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      destination(width, height),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }
}

enum FaceMaterial {
  matte, glass, metal, anodizedAluminum, aluminum, plastic, copper, steel,
}

/// Nested contours in the face's UV plane. Every depth is in millimetres
/// measured inward from the original face, including raised inserts.
final class FaceRelief {
  const FaceRelief(this.ring, this.depth, this.color, this.wall, this.material,
      this.wallMaterial, this.children);

  final List<Offset> ring;
  final double depth;
  final Color color, wall;
  final FaceMaterial material, wallMaterial;
  final List<FaceRelief> children;

  bool get metallic => switch (material) {
    FaceMaterial.matte || FaceMaterial.glass || FaceMaterial.plastic => false,
    _ => true,
  };
}

/// Cross-section in millimetres. The material covers the outgoing edge.
final class SectionEdge {
  const SectionEdge(
    this.y,
    this.z,
    this.color,
    this.drawing,
    this.marking,
    this.pitch, [
    this.image,
    this.material = FaceMaterial.matte,
    this.relief = const [],
  ]);

  final double y, z;
  final Color color;
  final Drawing drawing, marking;
  final FaceMaterial material;
  final List<FaceRelief> relief;
  final double? pitch;
  final FaceImage? image;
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
        radiusZ: box.radiusZ, openingLoops: box.openingLoops, inside: box.inside,
        footprint: box.footprint, endMaterial: box.endMaterial,
        x: px, y: py, z: pz, reversed: flip,
      ),
      Revolution(:final metallic) => Revolution(
        width, profile, x: px, y: py, z: pz, reversed: flip, metallic: metallic,
      ),
    };
  }
}

final class Extrusion extends SectionPart {
  const Extrusion(
    super.width,
    this.endColor,
    super.profile, {
    this.endMaterial = FaceMaterial.matte,
    this.radiusZ = 0,
    this.footprint,
    this.openingLoops = const [],
    this.inside = const [],
    super.x,
    super.y,
    super.z,
    super.reversed,
  });

  final Color endColor;
  final FaceMaterial endMaterial;
  final double radiusZ;

  /// Local XY loops for Z extrusion. The outer loop is counterclockwise
  /// and each bore is clockwise so its inner wall faces the opening.
  final List<List<Offset>>? footprint;

  Path capPath() {
    final path = Path()..fillType = PathFillType.evenOdd;
    final origin = Offset(width / 2, profile[1].y);
    for (final ring in footprint!) {
      path.addPolygon([
        for (final p in ring) origin + Offset(p.dx, -p.dy),
      ], true);
    }
    return path;
  }

  /// Cap coordinates viewed along +Z. Contents use the box's local axes.
  final List<List<Offset>> openingLoops;

  Path? get openings {
    if (openingLoops.isEmpty) return null;
    final path = Path()..fillType = PathFillType.evenOdd;
    for (final loop in openingLoops) {
      path.addPolygon(loop, true);
    }
    return path;
  }

  final List<SectionPart> inside;

  List<SectionPart> get contents => [
    for (final part in inside) part.place(x, y, z, reversed),
  ];
}

/// A meridian about Z, including both points on the axis. Y is the radius.
final class Revolution extends SectionPart {
  final bool metallic;

  const Revolution(
    super.width,
    super.profile, {
    this.metallic = false,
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
