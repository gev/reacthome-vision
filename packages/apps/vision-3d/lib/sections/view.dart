import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter3d/flutter3d.dart';
import 'package:flutter3d_app/flutter3d_app.dart';
import 'package:flutter3d_impeller/flutter3d_impeller.dart'
    show GpuRenderBackend, registerGpuBackend;
import 'package:vision_3d/sections/mesh.dart';
import 'package:vision_3d/sections/model.dart';

/// The orbit changes the camera and lights. Mesh buffers, the texture atlas
/// and the graphics device survive every frame of a drag.
final class SectionView extends StatefulWidget {
  const SectionView({
    required this.model,
    required this.yaw,
    required this.elevation,
    required this.distance,
    required this.centerY,
    required this.zoom,
    required this.moving,
    super.key,
  });

  final SectionScene model;
  final double yaw, elevation, distance, centerY, zoom;
  final bool moving;

  @override
  State<SectionView> createState() => _SectionViewState();
}

final class _SectionViewState extends State<SectionView> {
  final _log = EngineLog()..listen((record) => debugPrint('[vision-3d] $record'));
  late final _device = _gpuOnly();
  SectionModel? _model;
  int _revision = 0;
  Object? _error;
  Size? _viewport;
  late OffAxisProjection _projection;

  DeviceSettings _gpuOnly() {
    final devices = DeviceRegistry<FramePresenter>();
    registerGpuBackend(devices);
    return DeviceSettings(
      devices: devices,
      onDeviceLost: (_) {
        _revision++;
        _model?.dispose();
        _model = null;
      },
      onDeviceRestored: _start,
    );
  }

  @override
  void didUpdateWidget(SectionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.distance != oldWidget.distance ||
        widget.zoom != oldWidget.zoom ||
        widget.centerY != oldWidget.centerY) {
      _viewport = null;
    }
    if (!identical(widget.model, oldWidget.model)) _prepare();
  }

  void _start(Flutter3dEngine engine) {
    _model = SectionModel(engine.scene, engine.renderer);
    _prepare();
  }

  void _prepare() {
    final model = _model;
    if (model == null) return;
    _error = null;
    unawaited(_upload(model, ++_revision));
  }

  Future<void> _upload(SectionModel model, int revision) async {
    bool current() => mounted && revision == _revision;
    try {
      final device = model.renderer.device as GpuRenderBackend;
      final next = SectionGeometry(widget.model);
      final image = await next.atlas.rasterize();
      late final TextureHandle texture;
      try {
        if (!current()) return;
        try {
          texture = device.textureFromPlatformImage(image);
        } on DeviceResourceException {
          // A platform image without shareable storage needs one upload.
          final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
          if (!current()) return;
          if (pixels == null) throw StateError('Cannot read the section atlas');
          texture = device.createTextureFromPixels(
            width: image.width,
            height: image.height,
            format: TextureFormat.r8g8b8a8UNormInt,
            pixels: pixels,
          );
        }
      } finally {
        image.dispose();
      }
      model.replace(next, texture);
      setState(() => _viewport = null);
    } catch (error, stack) {
      if (!current()) return;
      debugPrint('[vision-3d] $error\n$stack');
      setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    _revision++;
    _model?.dispose();
    super.dispose();
  }

  static const _settings = RenderSettings(
    exposure: 1.0,
    clusteredLights: false,
    bloom: BloomSettings(enabled: false),
    antiAlias: AntiAliasSettings(enabled: true),
    shadows: ShadowSettings(
      cascades: 1,
      resolution: 1024,
      viewDistance: 9,
      normalOffset: 0.002,
      bias: 0.0004,
      directionalLightRadius: 0.035,
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final size = constraints.biggest;
    if (!size.isFinite || size.isEmpty) return const SizedBox.shrink();
    if (size != _viewport) {
      _projection = SectionCamera.projection(
        size: size,
        radius: _model?.radius ?? 1.0,
        distance: widget.distance,
        centerY: widget.centerY,
        zoom: widget.zoom,
      );
      _viewport = size;
    }
    final camera = SectionCamera(widget.yaw, widget.elevation);
    final key = camera.view - camera.right * 0.62 + camera.up * 0.76;
    final fill = camera.view * 0.68 + camera.right - camera.up * 0.15;
    final panel = camera.view * 3.4 - camera.right * 1.1 + camera.up * 1.5;
    final scene = Scene3D(
      device: _device,
      log: _log,
      clearColor: LinearColor.transparent,
      onCreated: (controller) {
        controller.scene.ambientIntensity = 1400;
        debugPrint('[vision-3d] backend: ${controller.device.backendName}');
        _start(controller.engine);
      },
      view: ViewSettings(
        frames: FrameDemand.onRequest,
        settings: _settings,
        resolution: widget.moving
            ? const ViewResolution.capped(1920 * 1080)
            : ViewResolution.native,
      ),
      children: [
        Camera3D(
          position: camera.view * widget.distance,
          target: Vector3.zero(),
          projection: _projection,
        ),
        Light3D.directional(
          direction: -key, intensity: 4200, castsShadow: true,
          color: const LinearColor(1.0, 0.95, 0.90),
        ),
        Light3D.directional(
          direction: -fill, intensity: 1600, castsShadow: false,
          color: const LinearColor(0.82, 0.90, 1.0),
        ),
        Light3D.area(
          position: panel, direction: -panel, width: 3.2, height: 1.5,
          intensity: 5000, castsShadow: false,
        ),
      ],
    );
    return Stack(fit: StackFit.expand, children: [
      scene,
      if (_error != null) Center(child: Text('Could not upload the 3D model. $_error')),
    ]);
  });
}

/// Owns the one model attached to a scene. The view owns the camera and lights.
final class SectionModel {
  SectionModel(this.scene, this.renderer);

  final Scene scene;
  final Renderer renderer;
  SceneNode? _root;
  List<DeviceMesh> _meshes = const [];
  TextureHandle? _texture;
  double _radius = 1;
  double get radius => _radius;

  /// Takes ownership of [texture]. Upload everything off scene so a failed
  /// upload leaves the previous model and its framing intact.
  void replace(SectionGeometry geometry, TextureHandle texture) {
    final root = SceneNode();
    final meshes = <DeviceMesh>[];
    try {
      for (final shape in geometry.shapes) {
        final finish = shape.finish;
        final mesh = DeviceMesh.upload(renderer.device, shape.build());
        meshes.add(mesh);
        final material = RenderMaterial(
          albedo: texture,
          metallic: finish.metallic,
          roughness: finish.roughness,
        );
        // Opaque glass writes depth before the electronics behind it.
        final node = MeshNode(mesh, material);
        if (finish == SectionFinish.glass) node.drawOrder = -1;
        root.add(node);
      }
    } catch (_) {
      for (final mesh in meshes) {
        mesh.dispose();
      }
      texture.dispose();
      rethrow;
    }

    // Scene3D draws during layout, before removed Flutter widgets dispose.
    // Swap the whole subtree synchronously, before the next draw.
    _root?.removeFromParent();
    _root = scene.add(root);
    _radius = geometry.radius;

    // Frames already submitted can still reference the old GPU resources.
    for (final mesh in _meshes) {
      renderer.releaseMeshAfterFrame(mesh);
    }
    final previous = _texture;
    if (previous != null) renderer.releaseTextureAfterFrame(previous);
    _meshes = meshes;
    _texture = texture;
  }

  void dispose() {
    _root?.removeFromParent();
    for (final mesh in _meshes) {
      mesh.dispose();
    }
    _texture?.dispose();
  }
}

/// The orbit changes the camera basis without changing the lens or pivot.
final class SectionCamera {
  SectionCamera(double yaw, double elevation) {
    final c = math.cos(yaw), s = math.sin(yaw);
    final h = math.cos(elevation), v = math.sin(elevation);
    right = Vector3(c, 0, -s);
    up = Vector3(-s * v, h, -c * v);
    view = Vector3(s * h, v, c * h);
  }

  late final Vector3 right, up, view;

  /// Frame the bounding sphere independently of yaw and elevation. At the
  /// default distance of five, its diameter spans about 80% of the short side.
  /// Shift the optical axis so the pivot stays at [centerY] even when zooming.
  static OffAxisProjection projection({
    required Size size,
    required double radius,
    required double distance,
    required double centerY,
    required double zoom,
  }) {
    final scale = radius / (4 * zoom * size.shortestSide);
    final halfWidth = size.width * scale;
    final double height = 2.0 * size.height * scale;
    return OffAxisProjection(
      tanLeft: -halfWidth,
      tanRight: halfWidth,
      tanDown: (centerY - 1) * height,
      tanUp: centerY * height,
      near: math.min(1.0, distance * 0.1),
      far: distance + 1.1 * radius,
    );
  }
}
