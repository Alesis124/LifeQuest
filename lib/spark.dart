import 'dart:async';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// The counter is independent of today's flame. Pending days keep yesterday's
/// counter. Rest days never advance it. The Android widget uses these indices.
int flameTier(int days) => days >= 1000
    ? 5
    : days >= 730
    ? 4
    : days >= 365
    ? 3
    : days > 150
    ? 2
    : days > 50
    ? 1
    : 0;
const firePalettes = [
  [Color(0xFFFFB648), Color(0xFFFF702C), Color(0xFFFFEF98)],
  [Color(0xFFFF8845), Color(0xFFFE244E), Color(0xFFFFE469)],
  [Color(0xFFFF77CC), Color(0xFF8932FA), Color(0xFFFFD6FB)],
  [Color(0xFF8A61FF), Color(0xFF3933FF), Color(0xFF70FDFF)],
  [Color(0xFFFF4C9A), Color(0xFF6D05E4), Color(0xFFFFEF86)],
  [Color(0xFF10EABA), Color(0xFF853DFF), Color(0xFFFFFFBD)],
];
Color fireColor(int days) => firePalettes[flameTier(days)].first;

class StreakFlame extends StatelessWidget {
  final int days;
  final bool lit;
  final double size;
  final double phase, heat;
  const StreakFlame(
    this.days, {
    super.key,
    required this.lit,
    this.size = 32,
    this.phase = 0,
    this.heat = 0,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: lit ? 'Racha de hoy conseguida' : 'Llama apagada',
    child: CustomPaint(
      size: Size.square(size),
      painter: _Flame(flameTier(days), lit, phase, heat),
    ),
  );
}

class _Flame extends CustomPainter {
  final int tier;
  final bool lit;
  final double phase, heat;
  const _Flame(this.tier, this.lit, this.phase, this.heat);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final wave = phase * 2 * math.pi;
    final bend = lit ? math.sin(3 * wave) * 5 + math.sin(5 * wave) * 2 : 0.0;
    final lift = lit ? 4 * math.sin(4 * wave) + heat * 8 : 0.0;
    final colors = firePalettes[tier];
    if (lit || heat > 0) {
      final center = const Offset(50, 56);
      final radius = 51 + 14 * heat;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              colors[1].withValues(alpha: .21 + .31 * heat),
              colors[1].withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
    final tones = lit
        ? firePalettes[tier]
        : const [Color(0xff9fa9c1), Color(0xff616981), Color(0xffc7cfdf)];
    final path = Path()
      ..moveTo(48 + bend, 6 - lift)
      ..cubicTo(53 + bend, 26 - lift, 27 - bend * .4, 34, 32, 55)
      ..quadraticBezierTo(23, 51, 21 - bend * .44, 39 + lift)
      ..cubicTo(-1, 71, 24, 94, 49, 94)
      ..cubicTo(82, 94, 99, 66, 76 + bend * .4, 31 - lift)
      ..quadraticBezierTo(76, 45, 68, 49)
      ..cubicTo(75, 30, 62 + bend, 12 - lift, 48 + bend, 6 - lift)
      ..close();
    if (lit) {
      canvas.drawPath(
        path,
        Paint()
          ..color = tones[1].withValues(alpha: .21)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tones[0], tones[1]],
        ).createShader(const Rect.fromLTWH(12, 10, 75, 76)),
    );
    final inside = Path()
      ..moveTo(51 - bend * .7, 46 - lift)
      ..cubicTo(48, 60, 32, 64, 35, 78)
      ..cubicTo(39, 94, 62, 94, 66, 77)
      ..quadraticBezierTo(69, 69, 62, 61)
      ..lineTo(57, 69)
      ..quadraticBezierTo(58 - bend, 55, 51 - bend * .7, 46 - lift);
    canvas.drawPath(inside, Paint()..color = tones[2]);
    if (heat > 0 || (lit && phase > 0)) {
      final pen = Paint();
      for (var i = 0; i < 6; i++) {
        final p = (phase * 2 + i * .387) % 1.0;
        final power = math.sin(p * math.pi) * (heat * .76 + (lit ? .24 : 0));
        final x =
            50 + (i.isEven ? 1 : -1) * (29 + 22 * p + 9 * math.sin(5 * p + i));
        final y = 60 - (76 + i * 3) * p;
        pen.color = colors[i % 3].withValues(alpha: power);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(x, y),
            width: 3 + power * 4,
            height: 5 + power * 7,
          ),
          pen,
        );
      }
    }
    if (lit && tier >= 2) {
      for (final o in [
        const Offset(24, 22),
        if (tier >= 3) const Offset(84, 17),
        if (tier >= 4) const Offset(90, 83),
      ]) {
        canvas.drawPath(
          Path()
            ..moveTo(o.dx, o.dy - 9)
            ..lineTo(o.dx + 5, o.dy)
            ..lineTo(o.dx, o.dy + 9)
            ..lineTo(o.dx - 5, o.dy)
            ..close(),
          Paint()..color = tones[2],
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Flame old) =>
      old.lit != lit ||
      old.tier != tier ||
      old.phase != phase ||
      old.heat != heat;
}

/// A one-shot entrance; avoids mounting two copies of a live calendar or editor.
class QuestEntrance extends StatelessWidget {
  final Widget child;
  final bool pop;
  const QuestEntrance({super.key, required this.child, this.pop = false});
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: pop ? 380 : 230),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, v, w) => Opacity(
        opacity: .25 + .75 * v,
        child: pop
            ? Transform.scale(
                scale: 1 - .23 * (1 - v) + .12 * math.sin(math.pi * v),
                child: w,
              )
            : Transform.translate(offset: Offset(0, 12 * (1 - v)), child: w),
      ),
    );
  }
}

/// Only the live streak uses a ticker. Exports and previews stay still.
/// An event is a local completion today, never a rebuild or a tab change.
class LiveFlame extends StatefulWidget {
  final int days, event;
  final bool lit;
  final double size;
  const LiveFlame({
    super.key,
    required this.days,
    required this.event,
    required this.lit,
    this.size = 46,
  });
  @override
  State<LiveFlame> createState() => _LiveFlameState();
}

class _LiveFlameState extends State<LiveFlame>
    with SingleTickerProviderStateMixin {
  late final AnimationController flame = AnimationController(
    vsync: this,
    value: 1,
  )..addStatusListener(_finished);
  Timer? pause;
  bool active = false, reaction = false;
  void _finished(AnimationStatus s) {
    if (s == AnimationStatus.completed) _rest();
  }

  void _rest() {
    pause?.cancel();
    if (active && widget.lit) {
      pause = Timer(const Duration(milliseconds: 860), () {
        if (mounted && active && widget.lit) _start(false);
      });
    }
  }

  void _start(bool burst) {
    pause?.cancel();
    reaction = burst;
    flame.duration = Duration(milliseconds: burst ? 1280 : 2160);
    flame.forward(from: 0);
  }

  void _stop() {
    pause?.cancel();
    reaction = false;
    flame.stop();
    flame.value = 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final moving =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (active == moving) return;
    active = moving;
    if (active && widget.lit) {
      _start(false);
    } else {
      _stop();
    }
  }

  @override
  void didUpdateWidget(LiveFlame old) {
    super.didUpdateWidget(old);
    if (!active) return;
    if (old.event != widget.event) {
      _start(true);
    } else if (old.lit != widget.lit) {
      if (widget.lit) {
        _start(false);
      } else {
        _stop();
      }
    }
  }

  @override
  void dispose() {
    pause?.cancel();
    flame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: flame,
      builder: (context, _) {
        final t = flame.value;
        final heat = reaction && active
            ? (math.sin(math.pi * math.sqrt(t)) * (1 - t) * 1.25).clamp(
                0.0,
                1.0,
              )
            : 0.0;
        final flutter = active && widget.lit
            ? math.sin(6 * math.pi * t) * .035
            : 0.0;
        return Transform.scale(
          scale: 1 + heat * (widget.lit ? .26 : .12) + flutter,
          alignment: Alignment.bottomCenter,
          child: StreakFlame(
            widget.days,
            lit: widget.lit,
            size: widget.size,
            phase: t,
            heat: heat,
          ),
        );
      },
    ),
  );
}
