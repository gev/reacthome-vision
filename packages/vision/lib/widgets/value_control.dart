import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const sliderTouchHoldDuration = Duration(milliseconds: 120);

typedef SliderRange = ({double start, double end});

/// Shared value, gesture, and interaction animation for sliders and closures.
///
/// [valueAt] maps local coordinates to an unclamped normalized value. A null
/// [axis] uses a pan recognizer; linear tracks use an axis-specific recognizer.
class ValueControl extends StatefulWidget {
  final double value, min, max;
  final double? normalizedReference;
  final ValueChanged<double>? onChanged;
  final double? rangeStart;
  final ValueChanged<SliderRange>? onRangeChanged;
  final bool jumpToTap, enableHapticOnTap, enableHapticOnBounds;
  final double interactionExtent, focusedExtent, changeThreshold;
  final Duration animationDuration;
  final Curve animationCurve;
  final Axis? axis;
  final bool relativeDrag;
  final Duration? touchHoldDuration;
  final HitTestBehavior behavior;
  final double Function(Offset start, Offset current)? dragDelta;

  /// Incremental normalized change for paths that wrap, such as a dial.
  final double Function(Offset previous, Offset current)? continuousDragDelta;
  final double Function(Offset) valueAt;
  final Widget Function(
    BuildContext,
    SliderRange values,
    double interactionExtent,
  )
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
    this.rangeStart,
    this.normalizedReference,
    this.onRangeChanged,
    this.axis,
    this.relativeDrag = false,
    this.touchHoldDuration,
    this.behavior = HitTestBehavior.opaque,
    this.dragDelta,
    this.continuousDragDelta,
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
  ({Offset position, double value})? _continuousDrag;
  bool? _dragLowerEnd;
  bool _dragHapticTriggered = false;
  double? _previousReferenceInput;

  double _normalize(double value) => widget.max == widget.min
      ? 0.0
      : ((value.clamp(widget.min, widget.max) - widget.min) /
                (widget.max - widget.min))
            .clamp(0.0, 1.0);

  SliderRange get _normalizedValues => (
    start: _normalize(widget.rangeStart ?? widget.min),
    end: _normalize(widget.value),
  );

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
    if (oldWidget.normalizedReference != widget.normalizedReference ||
        oldWidget.min != widget.min ||
        oldWidget.max != widget.max) {
      _previousReferenceInput = null;
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleInput(Offset position, {bool isDrag = false}) {
    var next = widget.valueAt(position);
    final values = _normalizedValues;
    final rangeStart = widget.rangeStart;
    final deltaAt = widget.continuousDragDelta;
    final previous = _continuousDrag;
    if (isDrag && deltaAt != null && previous != null) {
      next = previous.value + deltaAt(previous.position, position);
      _continuousDrag = (position: position, value: next);
    }
    if (rangeStart != null && _dragLowerEnd == null) {
      final origin = _dragStartPosition;
      if (origin == null || !isDrag) return;
      final delta =
          deltaAt?.call(origin, position) ?? next - widget.valueAt(origin);
      if (delta == 0) return;
      _dragLowerEnd = delta < 0;
      _dragStartValue = _dragLowerEnd! ? values.start : values.end;
    }
    if (isDrag &&
        deltaAt == null &&
        widget.relativeDrag &&
        !widget.jumpToTap &&
        _dragStartValue != null &&
        _dragStartPosition != null) {
      final delta =
          widget.dragDelta?.call(_dragStartPosition!, position) ??
          next - widget.valueAt(_dragStartPosition!);
      next = _dragStartValue! + delta;
    }
    final movesStart = _dragLowerEnd == true;
    final lower = rangeStart != null && !movesStart ? values.start : 0.0;
    final upper = rangeStart != null && movesStart ? values.end : 1.0;
    next = next.clamp(lower, upper);
    final current = movesStart ? values.start : values.end;
    final reference = widget.normalizedReference;
    var crossedReference = false;
    if (reference != null) {
      final previousInput = _previousReferenceInput ?? current;
      crossedReference =
          (previousInput < reference && next >= reference) ||
          (previousInput > reference && next <= reference);
      _previousReferenceInput = next;
      if (crossedReference) HapticFeedback.mediumImpact();
    }
    if ((current - next).abs() <= widget.changeThreshold) return;
    if (!crossedReference &&
        widget.enableHapticOnBounds &&
        (next == lower || next == upper)) {
      HapticFeedback.heavyImpact();
    }
    final value = widget.min + next * (widget.max - widget.min);
    if (rangeStart == null) {
      widget.onChanged?.call(value);
    } else {
      final minimum = movesStart ? widget.min : rangeStart;
      final maximum = movesStart ? widget.value : widget.max;
      final endpoint = next == lower
          ? minimum
          : next == upper
          ? maximum
          : value.clamp(minimum, maximum);
      widget.onRangeChanged?.call(
        movesStart
            ? (start: endpoint, end: widget.value)
            : (start: rangeStart, end: endpoint),
      );
    }
  }

  void _beginInteraction(Offset position) {
    _dragHapticTriggered = false;
    _previousReferenceInput = null;
    final values = _normalizedValues;
    _dragLowerEnd = null;
    if (widget.rangeStart != null) {
      final target = widget.valueAt(position);
      // When both ends coincide under the pointer, let drag direction pick one.
      if (values.start != values.end ||
          (target - values.start).abs() > widget.changeThreshold) {
        _dragLowerEnd = target < (values.start + values.end) / 2;
      }
    }
    final dragStartValue = _dragLowerEnd == true ? values.start : values.end;
    _dragStartValue = dragStartValue;
    _dragStartPosition = position;
    if (widget.continuousDragDelta != null) {
      _continuousDrag = (
        position: position,
        value: widget.jumpToTap ? widget.valueAt(position) : dragStartValue,
      );
    }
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
    _dragStartPosition = null;
    _dragStartValue = null;
    _dragLowerEnd = null;
    _continuousDrag = null;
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
      TweenAnimationBuilder<SliderRange>(
        tween: _SliderRangeTween(_normalizedValues),
        duration: widget.animationDuration,
        curve: widget.animationCurve,
        builder: _buildTrack,
      );

  Widget _buildTrack(BuildContext context, SliderRange values, Widget? child) =>
      widget.builder(
        context,
        values,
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
    if (widget.onChanged == null && widget.onRangeChanged == null) {
      return slider;
    }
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

class _SliderRangeTween extends Tween<SliderRange> {
  _SliderRangeTween(SliderRange end) : super(end: end);

  @override
  SliderRange lerp(double t) {
    final from = begin!;
    final to = end!;
    return (
      start: from.start + (to.start - from.start) * t,
      end: from.end + (to.end - from.end) * t,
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
