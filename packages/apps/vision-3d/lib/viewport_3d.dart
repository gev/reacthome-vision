import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter3d/flutter3d.dart';
import 'package:flutter3d_app/flutter3d_app.dart';
import 'package:flutter3d_mesh/flutter3d_mesh.dart';

final class SolidShape extends Shape {
  const SolidShape(this.mesh, this.from, this.to);
  final LinearColor? from, to;
  final EditMesh mesh;

  @override
  String get name => 'Glue solid';

  @override
  MeshData build({VertexLayout layout = VertexLayout.standard}) {
    final data = mesh.toMeshData(layout: layout);
    final a = from, b = to;
    final c = layout.floatOffsetOf('color');
    if (a == null || b == null || c < 0) return data;
    final v = data.vertices, stride = layout.floatsPerVertex;
    final pos = layout.floatOffsetOf('position');
    double axis(int i) => v[i + pos] + v[i + pos + 1] * 0.948;
    var lo = double.infinity, hi = double.negativeInfinity;
    for (var i = 0; i < v.length; i += stride) {
      lo = math.min(lo, axis(i));
      hi = math.max(hi, axis(i));
    }
    for (var i = 0; i < v.length; i += stride) {
      final t = hi == lo ? 0.0 : (axis(i) - lo) / (hi - lo);
      v[i + c] = a.r + (b.r - a.r) * t;
      v[i + c + 1] = a.g + (b.g - a.g) * t;
      v[i + c + 2] = a.b + (b.b - a.b) * t;
      v[i + c + 3] = 1;
    }
    return data;
  }
}

class Viewport3d extends StatefulWidget {
  const Viewport3d({
    required this.shape,
    required this.distance,
    this.yaw = 0.36,
    this.pitch = 0.2,
    super.key,
  });

  final Shape shape;
  final double distance, yaw, pitch;

  @override
  State<Viewport3d> createState() => _Viewport3dState();
}

class _Viewport3dState extends State<Viewport3d> {
  final _log = EngineLog()
    ..listen((record) => debugPrint('[vision-3d] $record'));

  @override
  Widget build(BuildContext context) => OrbitControls(
    distance: widget.distance,
    yaw: widget.yaw,
    pitch: widget.pitch,
    builder: (position) => Scene3D(
      log: _log,
      view: const ViewSettings(frames: FrameDemand.onRequest),
      children: [
        Camera3D(position: position, target: Vector3.zero()),
        Light3D.point(position: Vector3(2, 4, 3), intensity: 165000, range: 30),
        Light3D.point(
          position: Vector3(-3, 1, -3),
          intensity: 85000,
          range: 30,
        ),
        Mesh3D(
          shape: widget.shape,
          material: RenderMaterial(
            lighting: LightingModel.pbr,
            baseColor: switch (widget.shape) {
              SolidShape(from: null) => LinearColor.fromSrgb(
                0.22,
                0.68,
                0.92,
                1,
              ),
              _ => LinearColor(1, 1, 1),
            },
            roughness: 0.38,
          ),
        ),
      ],
    ),
  );
}

class OrbitControls extends StatefulWidget {
  const OrbitControls({
    required this.distance,
    required this.builder,
    this.yaw = 0.36,
    this.pitch = 0.2,
    super.key,
  });
  final double distance, yaw, pitch;
  final Widget Function(Vector3 position) builder;

  @override
  State<OrbitControls> createState() => _OrbitControlsState();
}

class _OrbitControlsState extends State<OrbitControls> {
  late double yaw = widget.yaw;
  late double pitch = widget.pitch;
  double zoom = 1;
  double lastScale = 1;

  void _zoom(double delta, {double scale = 1}) {
    final next = (zoom * math.exp(delta * 0.003) * scale)
        .clamp(0.15, 20.0)
        .toDouble();
    if (next != zoom) setState(() => zoom = next);
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.distance * zoom;
    final horizontal = radius * math.cos(pitch);
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerSignal: (event) {
        if (event is PointerScrollEvent) _zoom(event.scrollDelta.dy);
      },
      // macOS reports precise scrolling as pan, with the opposite sign to wheel events.
      onPointerPanZoomStart: (_) => lastScale = 1,
      onPointerPanZoomUpdate: (event) {
        _zoom(-event.panDelta.dy, scale: lastScale / event.scale);
        lastScale = event.scale;
      },
      onPointerMove: (event) {
        if (event.kind != PointerDeviceKind.mouse ||
            (event.buttons & kPrimaryMouseButton) == 0) {
          return;
        }
        setState(() {
          yaw -= event.delta.dx * 0.01;
          pitch = (pitch + event.delta.dy * 0.01).clamp(-1.55, 1.55).toDouble();
        });
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () => setState(() {
          yaw = widget.yaw;
          pitch = widget.pitch;
          zoom = 1;
        }),
        child: widget.builder(
          Vector3(
            horizontal * math.sin(yaw),
            radius * math.sin(pitch),
            horizontal * math.cos(yaw),
          ),
        ),
      ),
    );
  }
}
