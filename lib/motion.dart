import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// Animate a changed value only. Scrolling, coming back to a tab and opening
/// today's completed list must not re-trigger a reward.
class Pulse extends StatefulWidget {
  final Widget child;
  final Object value;
  final bool highlight;
  final bool burst;
  const Pulse({
    super.key,
    required this.value,
    required this.child,
    this.highlight = true,
    this.burst = false,
  });
  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 540),
    value: 1,
  );
  bool still = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    still = MediaQuery.disableAnimationsOf(context);
    if (still && anim.isAnimating) {
      anim.stop();
      anim.value = 1;
    }
  }

  @override
  void didUpdateWidget(Pulse old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && !still) anim.forward(from: 0);
  }

  @override
  void dispose() {
    anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: anim,
    child: widget.child,
    builder: (context, child) {
      final t = still ? 1.0 : anim.value;
      final lift = math.sin(math.pi * t) * math.pow(1 - t, 2);
      final accent = Theme.of(context).colorScheme.primary;
      return CustomPaint(
        foregroundPainter: widget.highlight && widget.burst && t < 1
            ? _Rays(t, accent)
            : null,
        child: Transform.scale(
          scale:
              1 + lift * (widget.highlight ? (widget.burst ? .37 : .16) : -.19),
          child: child,
        ),
      );
    },
  );
}

class _Rays extends CustomPainter {
  final double t;
  final Color accent;
  _Rays(this.t, this.accent);
  @override
  void paint(Canvas canvas, Size size) {
    final origin = size.center(Offset.zero);
    final radius = size.shortestSide * .48;
    final glow = math.sin(math.pi * t);
    final base = radius * (.54 + .7 * Curves.easeOutCubic.transform(t));
    final pen = Paint()
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final a = math.pi * (i / 4 + .105 + .08 * t);
      pen.color = (i.isEven ? accent : const Color(0xff32d4b8)).withValues(
        alpha: .95 * glow,
      );
      canvas.drawLine(
        origin + Offset.fromDirection(a, base),
        origin + Offset.fromDirection(a, base + (i.isOdd ? 4 : 6) * glow),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_Rays old) => old.t != t || old.accent != accent;
}

/// Translate just the active month. Old, tappable days never linger over
/// the newly selected year/month, even on successive swipes.
class MonthMotion extends StatefulWidget {
  final int month;
  final Widget child;
  const MonthMotion({super.key, required this.month, required this.child});
  @override
  State<MonthMotion> createState() => _MonthMotionState();
}

class _MonthMotionState extends State<MonthMotion> {
  int direction = 0;
  @override
  void didUpdateWidget(MonthMotion old) {
    super.didUpdateWidget(old);
    if (old.month != widget.month) direction = (widget.month - old.month).sign;
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context) || direction == 0)
      return widget.child;
    return ClipRect(
      child: TweenAnimationBuilder<double>(
        key: ValueKey(widget.month),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        child: widget.child,
        builder: (context, value, w) => Opacity(
          opacity: .55 + .45 * value,
          child: FractionalTranslation(
            translation: Offset(direction * .135 * (1 - value), 0),
            child: w,
          ),
        ),
      ),
    );
  }
}

/// A single active page, even when changing tabs rapidly. The previous
/// page is not kept alive with duplicate focus targets or listeners.
class TabArrival extends StatelessWidget {
  final Widget child;
  final int direction;
  const TabArrival({super.key, required this.direction, required this.child});
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return ClipRect(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        child: child,
        builder: (context, t, w) => Opacity(
          opacity: .25 + .75 * t,
          child: Transform.translate(
            offset: Offset(
              (1 - t) * direction * 58,
              direction == 0 ? 16 * (1 - t) : 0,
            ),
            child: w,
          ),
        ),
      ),
    );
  }
}

class PanelArrival extends StatelessWidget {
  final int index;
  final Widget child;
  const PanelArrival({super.key, required this.index, required this.child});
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 490),
      curve: Interval(index.clamp(0, 4) * .075, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (context, t, w) => Opacity(
        opacity: .28 + .72 * t,
        child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: w),
      ),
    );
  }
}

/// One local flash of colour across the row. Starting with a checked task
/// (e.g. on another device) paints the final style without a flash.
class TaskWash extends StatelessWidget {
  final bool done;
  final Color accent;
  final Widget child;
  const TaskWash({
    super.key,
    required this.done,
    required this.accent,
    required this.child,
  });
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: done ? 1 : 0, end: done ? 1 : 0),
      duration: const Duration(milliseconds: 640),
      child: child,
      builder: (context, t, w) => CustomPaint(
        painter: done && t > 0 && t < 1 ? _Sweep(t, accent) : null,
        child: w,
      ),
    );
  }
}

class _Sweep extends CustomPainter {
  final double t;
  final Color color;
  _Sweep(this.t, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final x = -1.52 + 3.04 * Curves.easeOutQuad.transform(t);
    final clear = color.withValues(alpha: 0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(15)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(x - .76, 1),
          end: Alignment(x + .68, -1),
          colors: [
            clear,
            color.withValues(alpha: .21 * math.sin(math.pi * t)),
            clear,
          ],
        ).createShader(r),
    );
  }

  @override
  bool shouldRepaint(_Sweep old) => old.t != t || old.color != color;
}

/// Tasks are sorted by completion. Ease into the new position without
/// duplicating an interactive row or moving it across the whole screen.
class TaskSlot extends StatelessWidget {
  final int slot;
  final Widget child;
  const TaskSlot({super.key, required this.slot, required this.child});
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: slot.toDouble()),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, current, w) {
        final delta = current - slot;
        final normalized = delta / (delta.abs() + .65);
        return Opacity(
          opacity: 1 - .63 * normalized.abs(),
          child: Transform.translate(
            offset: Offset(0, normalized * 31),
            child: w,
          ),
        );
      },
    );
  }
}
