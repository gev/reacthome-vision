import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const sliderTouchHoldDuration = Duration(milliseconds: 120);

/// Shared value, gesture, and interaction animation for sliders and closures.
///
/// [valueAt] maps local coordinates to an unclamped normalized value. A null
/// [axis] uses a pan recognizer; linear tracks use an axis-specific recognizer.
class ValueControl extends StatefulWidget {
  final double value, min, max;
  final ValueChanged<double>? onChanged;
  final bool jumpToTap, enableHapticOnTap, enableHapticOnBounds;
  final double interactionExtent, focusedExtent, changeThreshold;
  final Duration animationDuration;
  final Curve animationCurve;
  final Axis? axis;
  final bool relativeDrag;
  final Duration? touchHoldDuration;
  final HitTestBehavior behavior;
  final double Function(Offset start, Offset current)? dragDelta;
  final double Function(Offset) valueAt;
  final Widget Function(BuildContext, double value, double interactionExtent)
  builder;

  const ValueControl({
    super.key,
    required this.value,
    required this.onChanged,
    required this.min,
    required this.max,
    required this.jumpToTap,
    required this.enableHapticOnTap,
    required this.enableHapticOnBounds,
    required this.interactionExtent,
    required this.focusedExtent,
    required this.animationDuration,
    required this.animationCurve,
    required this.valueAt,
    required this.builder,
    this.axis,
    this.relativeDrag = false,
    this.touchHoldDuration,
    this.behavior = HitTestBehavior.opaque,
    this.dragDelta,
    this.changeThreshold = 0.0001,
  });

  @override
  State<ValueControl> createState() => _ValueControlState();
}

class _ValueControlState extends State<ValueControl>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _animation;
  double? _dragStartValue;
  Offset? _dragStartPosition;
  bool _dragHapticTriggered = false;

  double get _normalizedValue => widget.max == widget.min
      ? 0.0
      : ((widget.value.clamp(widget.min, widget.max) - widget.min) /
                (widget.max - widget.min))
            .clamp(0.0, 1.0);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: widget.animationCurve,
    );
  }

  @override
  void didUpdateWidget(ValueControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = widget.animationDuration;
    _animation.curve = widget.animationCurve;
  }

  @override
  void dispose() {
    _animation.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleInput(Offset position, {bool isDrag = false}) {
    var next = widget.valueAt(position);
    if (isDrag &&
        widget.relativeDrag &&
        !widget.jumpToTap &&
        _dragStartValue != null &&
        _dragStartPosition != null) {
      final delta =
          widget.dragDelta?.call(_dragStartPosition!, position) ??
          next - widget.valueAt(_dragStartPosition!);
      next = _dragStartValue! + delta;
    }
    next = next.clamp(0.0, 1.0);
    final current = _normalizedValue;
    if ((current - next).abs() <= widget.changeThreshold) return;
    if (widget.enableHapticOnBounds &&
        ((next == 0.0 && current > 0.0) || (next == 1.0 && current < 1.0))) {
      HapticFeedback.heavyImpact();
    }
    widget.onChanged?.call(widget.min + next * (widget.max - widget.min));
  }

  void _beginInteraction(Offset position) {
    _dragHapticTriggered = false;
    _dragStartValue = _normalizedValue;
    _dragStartPosition = position;
    _controller.forward();
    if (widget.jumpToTap) _handleInput(position);
    if (widget.enableHapticOnTap) HapticFeedback.selectionClick();
  }

  void _onStart(DragStartDetails details) {
    _handleInput(details.localPosition, isDrag: true);
  }

  void _updateInteraction(Offset position) {
    if (!_dragHapticTriggered && widget.enableHapticOnTap) {
      HapticFeedback.selectionClick();
      _dragHapticTriggered = true;
    }
    _handleInput(position, isDrag: true);
  }

  void _onEnd(DragEndDetails details) => _finishInteraction();

  void _finishInteraction() {
    _controller.reverse();
  }

  Duration? get _touchHoldDuration {
    final duration = widget.touchHoldDuration;
    return duration != null && duration > Duration.zero ? duration : null;
  }

  void _configure(DragGestureRecognizer recognizer) {
    recognizer.supportedDevices = _touchHoldDuration == null
        ? null
        : PointerDeviceKind.values
              .where((kind) => kind != PointerDeviceKind.touch)
              .toSet();
    recognizer.onDown = (details) => _beginInteraction(details.localPosition);
    recognizer.onStart = _onStart;
    recognizer.onUpdate = (details) =>
        _updateInteraction(details.localPosition);
    recognizer.onEnd = _onEnd;
    recognizer.onCancel = _finishInteraction;
  }

  void _configureTouchHold(LongPressGestureRecognizer recognizer) {
    recognizer.onLongPressStart = (details) =>
        _beginInteraction(details.localPosition);
    recognizer.onLongPressMoveUpdate = (details) =>
        _updateInteraction(details.localPosition);
    recognizer.onLongPressEnd = (_) => _finishInteraction();
    recognizer.onLongPressCancel = _finishInteraction;
  }

  Widget _buildValueAnimation(BuildContext context, Widget? child) =>
      TweenAnimationBuilder<double>(
        tween: Tween<double>(end: _normalizedValue),
        duration: widget.animationDuration,
        curve: widget.animationCurve,
        builder: _buildTrack,
      );

  Widget _buildTrack(BuildContext context, double value, Widget? child) =>
      widget.builder(
        context,
        value,
        widget.interactionExtent +
            (widget.focusedExtent - widget.interactionExtent) *
                _animation.value,
      );

  @override
  Widget build(BuildContext context) {
    final slider = AnimatedBuilder(
      animation: _animation,
      builder: _buildValueAnimation,
    );
    if (widget.onChanged == null) return slider;
    final touchHoldDuration = _touchHoldDuration;
    return RawGestureDetector(
      key: ValueKey(touchHoldDuration),
      behavior: widget.behavior,
      gestures: {
        if (touchHoldDuration != null)
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(
                  duration: touchHoldDuration,
                  supportedDevices: const {PointerDeviceKind.touch},
                ),
                _configureTouchHold,
              ),
        if (widget.axis == Axis.horizontal)
          _EagerHorizontalDragGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<
                _EagerHorizontalDragGestureRecognizer
              >(_EagerHorizontalDragGestureRecognizer.new, _configure)
        else if (widget.axis == Axis.vertical)
          _EagerVerticalDragGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<
                _EagerVerticalDragGestureRecognizer
              >(_EagerVerticalDragGestureRecognizer.new, _configure)
        else
          _EagerPanGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<_EagerPanGestureRecognizer>(
                _EagerPanGestureRecognizer.new,
                _configure,
              ),
      },
      child: slider,
    );
  }
}

mixin _EagerDrag on OneSequenceGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _EagerHorizontalDragGestureRecognizer
    extends HorizontalDragGestureRecognizer
    with _EagerDrag {}

class _EagerVerticalDragGestureRecognizer extends VerticalDragGestureRecognizer
    with _EagerDrag {}

class _EagerPanGestureRecognizer extends PanGestureRecognizer with _EagerDrag {
  @override
  String get debugDescription => 'eagerPan';
}
