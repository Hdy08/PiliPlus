import 'dart:async' show scheduleMicrotask;
import 'dart:io' show Platform;

import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerDeviceKind,
        PointerScrollEvent,
        PointerSignalEvent;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart'
    show HardwareKeyboard, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

const Set<PointerDeviceKind> desktopDragDevices = {
  .touch,
  .mouse,
  .trackpad,
  .stylus,
  .invertedStylus,
  .unknown,
};

class CustomScrollBehavior extends MaterialScrollBehavior {
  const CustomScrollBehavior();

  @override
  bool get handlesMouseWheelExternally => true;

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => _SmoothMouseWheel(
    controller: details.controller,
    direction: details.direction,
    pointerAxisModifiers: pointerAxisModifiers,
    nestedScrollView: context.findAncestorStateOfType<NestedScrollViewState>(),
    child: child,
  );

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (Platform.isAndroid) {
      return StretchingOverscrollIndicator(
        axisDirection: details.direction,
        clipBehavior: details.decorationClipBehavior ?? .hardEdge,
        child: child,
      );
    }
    return child;
  }

  @override
  Set<PointerDeviceKind> get dragDevices => desktopDragDevices;
}

/// Handles physical mouse-wheel signals without applying Flutter's immediate
/// pointer-scroll jump before starting the smooth scroll animation.
class _SmoothMouseWheel extends StatelessWidget {
  const _SmoothMouseWheel({
    required this.controller,
    required this.direction,
    required this.pointerAxisModifiers,
    required this.nestedScrollView,
    required this.child,
  });

  final ScrollController? controller;
  final AxisDirection direction;
  final Set<LogicalKeyboardKey> pointerAxisModifiers;
  final NestedScrollViewState? nestedScrollView;
  final Widget child;

  // The widget returned by buildScrollbar can be rebuilt while a ScrollPosition
  // is still alive. Keep the accumulated wheel target with the position rather
  // than with one particular wrapper instance.
  static final Expando<_SmoothWheelState> _states =
      Expando<_SmoothWheelState>();

  void _onPointerSignal(PointerSignalEvent event) {
    final scrollController = controller;
    if (event is! PointerScrollEvent ||
        event.kind != PointerDeviceKind.mouse ||
        scrollController == null ||
        !scrollController.hasClients) {
      return;
    }

    final delta = _pointerSignalEventDelta(event);
    if (delta == 0) return;

    final nested = nestedScrollView;
    final position = _positionFor(scrollController, nested, event);
    if (position == null ||
        !_shouldAcceptUserOffset(position, nested) ||
        !_canConsume(position, delta, nested)) {
      return;
    }

    final state = _stateFor(position);
    final start = _visualOffset(position, nested);
    GestureBinding.instance.pointerSignalResolver.register(event, (
      resolvedEvent,
    ) {
      if (!scrollController.hasClients ||
          !_isPositionAttached(scrollController, position, nested)) {
        return;
      }

      resolvedEvent.respond(allowPlatformDefault: false);
      state.queue(delta, start, (start, delta) {
        if (!scrollController.hasClients ||
            !_isPositionAttached(scrollController, position, nested)) {
          return;
        }

        final target = state._target != null
            ? _clampToScrollRange(
                state._target! + delta,
                _minScrollExtent(position, nested),
                _maxScrollExtent(position, nested),
              )
            : _clampToScrollRange(
                start + delta,
                _minScrollExtent(position, nested),
                _maxScrollExtent(position, nested),
              );
        state.animate(
          position: position,
          start: start,
          target: target,
          nestedScrollView: nested,
        );
      });
    });
  }

  bool _shouldAcceptUserOffset(
    ScrollPosition position,
    NestedScrollViewState? nested,
  ) {
    if (nested == null) {
      return position.physics.shouldAcceptUserOffset(position);
    }
    final outer = nested.outerController.position;
    return position.physics.shouldAcceptUserOffset(position) ||
        outer.physics.shouldAcceptUserOffset(outer);
  }

  ScrollPosition? _positionFor(
    ScrollController scrollController,
    NestedScrollViewState? nested,
    PointerScrollEvent event,
  ) {
    if (nested != null && !nested.mounted) return null;

    final positions =
        nested?.innerController.positions ?? scrollController.positions;
    final position = positions.length == 1
        ? positions.single
        : positions.cast<ScrollPosition?>().firstWhere(
            (candidate) =>
                candidate != null && _containsPointer(candidate, event),
            orElse: () => null,
          );
    if (position == null || !position.haveDimensions) return null;

    if (nested != null) {
      if (nested.outerController.positions.length != 1 ||
          !nested.outerController.position.haveDimensions) {
        return null;
      }
      return position;
    }
    return position;
  }

  bool _containsPointer(ScrollPosition position, PointerScrollEvent event) {
    final renderObject = position.context.notificationContext
        ?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return false;
    final localPosition = renderObject.globalToLocal(event.position);
    return renderObject.size.contains(localPosition);
  }

  bool _isPositionAttached(
    ScrollController scrollController,
    ScrollPosition position,
    NestedScrollViewState? nested,
  ) {
    if (nested != null) {
      return nested.mounted &&
          nested.innerController.positions.contains(position) &&
          nested.outerController.hasClients;
    }
    return scrollController.positions.contains(position);
  }

  bool _canConsume(
    ScrollPosition position,
    double delta,
    NestedScrollViewState? nested,
  ) {
    final current = _visualOffset(position, nested);
    final target = _clampToScrollRange(
      current + delta,
      _minScrollExtent(position, nested),
      _maxScrollExtent(position, nested),
    );
    return target != current;
  }

  double _visualOffset(
    ScrollPosition position,
    NestedScrollViewState? nested,
  ) {
    if (nested == null) return position.pixels;

    final outer = nested.outerController.position;
    if (position.pixels == position.minScrollExtent) {
      return outer.pixels
          .clamp(outer.minScrollExtent, outer.maxScrollExtent)
          .toDouble();
    }
    if (position.pixels < position.minScrollExtent) {
      return position.pixels - position.minScrollExtent + outer.minScrollExtent;
    }
    return position.pixels - position.minScrollExtent + outer.maxScrollExtent;
  }

  double _minScrollExtent(
    ScrollPosition position,
    NestedScrollViewState? nested,
  ) =>
      nested?.outerController.position.minScrollExtent ??
      position.minScrollExtent;

  double _maxScrollExtent(
    ScrollPosition position,
    NestedScrollViewState? nested,
  ) {
    if (nested == null) return position.maxScrollExtent;
    final outer = nested.outerController.position;
    return outer.maxScrollExtent +
        position.maxScrollExtent -
        position.minScrollExtent;
  }

  static _SmoothWheelState _stateFor(ScrollPosition position) {
    final existing = _states[position];
    if (existing != null) return existing;

    final state = _SmoothWheelState();
    _states[position] = state;
    return state;
  }

  static double _clampToScrollRange(double value, double min, double max) =>
      value.clamp(min, max).toDouble();

  double _pointerSignalEventDelta(PointerScrollEvent event) {
    final flipAxes =
        HardwareKeyboard.instance.logicalKeysPressed.any(
          pointerAxisModifiers.contains,
        ) &&
        event.kind == PointerDeviceKind.mouse;
    final axis = flipAxes
        ? flipAxis(axisDirectionToAxis(direction))
        : axisDirectionToAxis(direction);
    final delta = axis == Axis.horizontal
        ? event.scrollDelta.dx
        : event.scrollDelta.dy;
    return axisDirectionIsReversed(direction) ? -delta : delta;
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: _onPointerSignal,
    child: child,
  );
}

class _SmoothWheelState {
  double? _target;
  ScrollPosition? _animatedPosition;
  bool _animationActive = false;
  int _animationGeneration = 0;
  double? _pendingStart;
  double _pendingDelta = 0;
  bool _updateScheduled = false;
  void Function(double start, double delta)? _pendingUpdate;

  void queue(
    double delta,
    double start,
    void Function(double start, double delta) applyPendingUpdate,
  ) {
    _pendingStart ??= start;
    _pendingDelta += delta;
    _pendingUpdate = applyPendingUpdate;
    if (_updateScheduled) return;

    _updateScheduled = true;
    if (_animationActive) {
      SchedulerBinding.instance.scheduleFrameCallback(
        _applyPendingUpdateAtFrame,
      );
    } else {
      scheduleMicrotask(_applyPendingUpdateImmediately);
    }
  }

  void _applyPendingUpdateImmediately() {
    _applyPendingUpdate();
  }

  void _applyPendingUpdateAtFrame(Duration _) {
    _applyPendingUpdate();
  }

  void _applyPendingUpdate() {
    if (!_updateScheduled) return;
    final start = _pendingStart!;
    final delta = _pendingDelta;
    final applyPendingUpdate = _pendingUpdate!;
    _pendingStart = null;
    _pendingDelta = 0;
    _pendingUpdate = null;
    _updateScheduled = false;
    applyPendingUpdate(start, delta);
  }

  void animate({
    required ScrollPosition position,
    required double start,
    required double target,
    required NestedScrollViewState? nestedScrollView,
  }) {
    final generation = ++_animationGeneration;
    final distance = (target - start).abs();

    // Keep the existing short transition and retarget it to the accumulated
    // wheel distance for this pointer event batch.
    const duration = Duration(milliseconds: 110);

    _target = target;
    _animationActive = distance >= 0.01;

    if (!_animationActive) {
      final animatedPosition = _animatedPosition;
      if (animatedPosition != null) {
        animatedPosition.jumpTo(animatedPosition.pixels);
      }
      _animatedPosition = null;
      _target = null;
      return;
    }

    _animateTo(
      position,
      target,
      duration,
      nestedScrollView,
      onComplete: () => _finish(generation),
    );
  }

  void _animateTo(
    ScrollPosition position,
    double target,
    Duration duration,
    NestedScrollViewState? nested, {
    required VoidCallback onComplete,
  }) {
    if (nested == null) {
      _animatedPosition = position;
      position.animateToRetargetable(
        target,
        duration: duration,
        onComplete: onComplete,
      );
      return;
    }

    final outer = nested.outerController.position;
    if (target <= outer.maxScrollExtent) {
      _animatedPosition = outer;
      outer.animateToRetargetable(
        target,
        duration: duration,
        onComplete: onComplete,
      );
      return;
    }

    final innerTarget =
        target - outer.maxScrollExtent + position.minScrollExtent;
    _animatedPosition = position;
    position.animateToRetargetable(
      innerTarget,
      duration: duration,
      onComplete: onComplete,
    );
  }

  void _finish(int generation) {
    if (generation != _animationGeneration) return;
    _animationActive = false;
    if (_updateScheduled) return;
    _target = null;
    _animatedPosition = null;
  }
}

class NoOverscrollIndicator extends CustomScrollBehavior {
  const NoOverscrollIndicator();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
