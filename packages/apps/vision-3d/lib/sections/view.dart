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
  late SectionGeometry geometry = SectionGeometry(widget.model);
  final _log = EngineLog()..listen((record) => debugPrint('[vision-3d] $record'));
  late final _device = _gpuOnly();
  Scene3DController? _controller;
  TextureHandle? _texture;
  List<Mesh3D> _meshes = const [];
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
        _meshes = const [];
        _texture = null;
      },
      onDeviceRestored: (_) => _prepare(),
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
    if (!identical(widget.model, oldWidget.model)) {
      _viewport = null;
      geometry = SectionGeometry(widget.model);
      _prepare();
    }
  }

  void _prepare() {
    final owner = _controller;
    if (owner == null) return;
    _error = null;
    unawaited(_upload(owner, geometry, ++_revision));
  }

  Future<void> _upload(Scene3DController owner, SectionGeometry next, int revision) async {
    bool current() => mounted && revision == _revision;
    try {
      final device = owner.device as GpuRenderBackend;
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
      final previous = _texture;
      setState(() {
        _texture = texture;
        _meshes = [
          for (final shape in next.shapes)
            Mesh3D(
              key: ValueKey(shape.finish),
              shape: shape,
              // The glass face is opaque. Write its depth before shading any
              // housing or electronics hidden behind it.
              drawOrder: shape.finish == SectionFinish.glass ? -1 : 0,
              material: RenderMaterial(
                albedo: texture,
                metallic: shape.finish == SectionFinish.metal ? 0.88 : 0.0,
                roughness: switch (shape.finish) {
                  SectionFinish.matte => 0.84,
                  SectionFinish.glass => 0.22,
                  SectionFinish.metal => 0.18,
                },
              ),
            ),
        ];
      });
      if (previous != null) owner.renderer.releaseTextureAfterFrame(previous);
    } catch (error, stack) {
      if (!current()) return;
      debugPrint('[vision-3d] $error\n$stack');
      setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    _revision++;
    final texture = _texture;
    if (texture != null) _controller?.renderer.releaseTextureAfterFrame(texture);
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
        radius: geometry.radius,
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
        _controller = controller;
        controller.scene.ambientIntensity = 1400;
        debugPrint('[vision-3d] backend: ${controller.device.backendName}');
        _prepare();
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
        ..._meshes,
      ],
    );
    return Stack(fit: StackFit.expand, children: [
      scene,
      if (_error != null) Center(child: Text('Could not upload the 3D model. $_error')),
    ]);
  });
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
