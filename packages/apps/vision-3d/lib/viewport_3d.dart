import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter3d/flutter3d.dart';
import 'package:flutter3d_app/flutter3d_app.dart';
import 'package:vision_3d/assembly.dart';
import 'package:vision_3d/sections/model.dart';
import 'package:vision_3d/sections/painter.dart';

export 'package:vision_3d/assembly.dart' show SolidShape;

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
  Widget build(BuildContext context) {
    final objects = [
      Light3D.point(position: Vector3(2, 4, 3), intensity: 165000, range: 30),
      Light3D.point(position: Vector3(-3, 1, -3), intensity: 85000, range: 30),
      Mesh3D(
        shape: widget.shape,
        material: RenderMaterial(
          lighting: LightingModel.pbr,
          baseColor: switch (widget.shape) {
            SolidShape(from: null) => LinearColor.fromSrgb(0.22, 0.68, 0.92, 1),
            _ => LinearColor(1, 1, 1),
          },
          roughness: 0.38,
        ),
      ),
    ];
    return OrbitControls(
      distance: widget.distance,
      yaw: widget.yaw,
      pitch: widget.pitch,
      builder: (position, moving) => Scene3D(
        log: _log,
        view: ViewSettings(
          frames: FrameDemand.onRequest,
          resolution: moving
              ? const ViewResolution.capped(1280 * 720)
              : ViewResolution.native,
        ),
        children: [
          Camera3D(position: position, target: Vector3.zero()),
          ...objects,
        ],
      ),
    );
  }
}

/// Use the same orbit as a mesh, with an orthographic projection on Canvas.
Widget sectionViewport(
  SectionScene scene, {
  required double yaw,
  required double pitch,
  required double distance,
  required bool markings,
}) => OrbitControls(
  yaw: yaw,
  pitch: pitch,
  distance: distance,
  builder: (position, _) {
    final horizontal = math.sqrt(
      position.x * position.x + position.z * position.z,
    );
    return CustomPaint(
      size: Size.infinite,
      painter: SectionPainter(
        scene,
        math.atan2(position.x, position.z),
        math.atan2(position.y, horizontal),
        5 / position.length,
        markings,
      ),
    );
  },
);

class OrbitControls extends StatefulWidget {
  const OrbitControls({
    required this.distance,
    required this.builder,
    this.yaw = 0.36,
    this.pitch = 0.2,
    super.key,
  });
  final double distance, yaw, pitch;
  final Widget Function(Vector3 position, bool moving) builder;

  @override
  State<OrbitControls> createState() => _OrbitControlsState();
}

class _OrbitControlsState extends State<OrbitControls> {
  late double yaw = widget.yaw;
  late double pitch = widget.pitch;
  double zoom = 1;
  double lastScale = 1;

  Timer? _settle;

  void _move(VoidCallback update) {
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 160), () {
      setState(() => _settle = null);
    });
    setState(update);
  }

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  void _zoom(double delta, {double scale = 1}) {
    final next = (zoom * math.exp(delta * 0.003) * scale)
        .clamp(0.15, 20.0)
        .toDouble();
    if (next != zoom) _move(() => zoom = next);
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
        _move(() {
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
          _settle != null,
        ),
      ),
    );
  }
}
