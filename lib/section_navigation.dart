import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';

/// Only the active page is mounted. Nested horizontal lists and controls
/// enter Flutter's gesture arena first, ahead of the page recognizer.
class SectionSwipe extends StatefulWidget {
  final Widget child;
  final int index, count;
  final bool enabled;
  final ValueChanged<int> onStep;
  const SectionSwipe({
    super.key,
    required this.child,
    required this.index,
    required this.count,
    required this.enabled,
    required this.onStep,
  });
  @override
  State<SectionSwipe> createState() => _SectionSwipeState();
}

class _SectionSwipeState extends State<SectionSwipe>
    with SingleTickerProviderStateMixin {
  late final offset = AnimationController.unbounded(vsync: this);
  Offset? origin;
  Offset distance = Offset.zero;
  bool still = false;

  bool canMove(int step) =>
      widget.index + step >= 0 && widget.index + step < widget.count;

  @override
  void didUpdateWidget(SectionSwipe old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index ||
        old.enabled != widget.enabled ||
        old.count != widget.count) {
      origin = null;
      offset.value = 0;
    }
  }

  void start(DragStartDetails details) {
    origin = details.globalPosition;
    distance = Offset.zero;
    offset.value = 0;
  }

  void update(DragUpdateDetails details) {
    if (origin == null) return;
    distance = details.globalPosition - origin!;
    final x = distance.dx;
    if (!still) {
      offset.value = canMove(x < 0 ? 1 : -1) ? (x * .26).clamp(-56.0, 56.0) : 0;
    }
  }

  void cancel() {
    origin = null;
    if (offset.value == 0) return;
    if (still) {
      offset.value = 0;
    } else {
      offset.animateTo(
        0,
        duration: const Duration(milliseconds: 145),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void end(DragEndDetails details) {
    final x = distance.dx;
    final v = details.primaryVelocity ?? 0;
    final step = x < 0 ? 1 : -1;
    final minDrag = (context.size!.width * .17).clamp(54.0, 104.0);
    final flick = v.abs() >= 700 && v.sign == x.sign && x.abs() >= 32;
    if (origin == null ||
        !canMove(step) ||
        x.abs() < distance.dy.abs() * 1.35 ||
        (!flick && x.abs() < minDrag) ||
        (v.abs() > 350 && v.sign != x.sign)) {
      cancel();
      return;
    }
    origin = null;
    offset.value = 0;
    widget.onStep(step);
  }

  @override
  void dispose() {
    offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    still = MediaQuery.disableAnimationsOf(context);
    final active =
        widget.enabled && !MediaQuery.accessibleNavigationOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      supportedDevices: const {
        PointerDeviceKind.touch,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.invertedStylus,
      },
      dragStartBehavior: DragStartBehavior.down,
      onHorizontalDragStart: active ? start : null,
      onHorizontalDragUpdate: active ? update : null,
      onHorizontalDragEnd: active ? end : null,
      onHorizontalDragCancel: active ? cancel : null,
      child: ClipRect(
        child: AnimatedBuilder(
          animation: offset,
          builder: (_, child) => Transform.translate(
            offset: Offset(active && !still ? offset.value : 0, 0),
            child: child,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
