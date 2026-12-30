import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:vision_3d/equipment/model.dart';
import 'package:vision_3d/equipment/painter.dart';

const _views = [
  ('Объём', 26.0, 32.0),
  ('Спереди', 0.0, 90.0),
  ('Сбоку', 90.0, 0.0),
  ('Клеммы', 0.0, 0.0),
];

class EquipmentView extends StatefulWidget {
  const EquipmentView({required this.model, super.key});
  final Equipment model;

  @override
  State<EquipmentView> createState() => _EquipmentViewState();
}

class _EquipmentViewState extends State<EquipmentView> {
  static const degree = math.pi / 180;
  double yaw = _views.first.$2 * degree;
  double elevation = _views.first.$3 * degree;
  double zoom = 1, initialZoom = 1;
  bool ink = true;
  int preset = 0;

  void select(int i) => setState(() {
    yaw = _views[i].$2 * degree;
    elevation = _views[i].$3 * degree;
    preset = i;
    zoom = 1;
  });

  void scale(double value) => zoom = value.clamp(0.35, 6.0).toDouble();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: Listener(
              onPointerSignal: (event) {
                if (event is PointerScrollEvent) {
                  setState(() => scale(zoom * math.exp(-event.scrollDelta.dy * 0.003)));
                }
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onDoubleTap: () => select(0),
                onScaleStart: (_) => initialZoom = zoom,
                onScaleUpdate: (event) => setState(() {
                  if (event.pointerCount == 1) {
                    final delta = event.focalPointDelta;
                    yaw -= delta.dx * 0.01;
                    elevation = (elevation + delta.dy * 0.01)
                        .clamp(-math.pi / 2, math.pi / 2).toDouble();
                    preset = -1;
                  }
                  scale(initialZoom * event.scale);
                }),
                child: CustomPaint(
                  size: Size.infinite,
                  painter: EquipmentPainter(widget.model, yaw, elevation, zoom, ink),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                for (var i = 0; i < _views.length; i++)
                  ChoiceChip(
                    label: Text(_views[i].$1),
                    selected: preset == i,
                    onSelected: (_) => select(i),
                  ),
                TextButton.icon(
                  icon: Icon(ink ? Icons.check_box : Icons.check_box_outline_blank),
                  label: const Text('Маркировка'),
                  onPressed: () => setState(() => ink = !ink),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
