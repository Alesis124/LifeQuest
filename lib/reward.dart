import 'dart:async';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'spark.dart';
import 'style.dart';
import 'i18n.dart';

/// Feedback stays visible even when the streak panel is off screen. There is
/// just one transient reward and it never intercepts touches or queues old XP.
class RewardLayer extends StatefulWidget {
  final Widget child;
  const RewardLayer({super.key, required this.child});
  @override
  State<RewardLayer> createState() => RewardLayerState();
}

class RewardLayerState extends State<RewardLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController timeline = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) clear();
    });
  int xp = 0;
  int? streak, remaining;
  String? trophy;
  bool visible = false;
  Timer? timer;
  void clear() {
    timer?.cancel();
    timeline.stop();
    if (visible) setState(() => visible = false);
  }

  void show({required int earned, int? days, int? left, String? trophy}) {
    timer?.cancel();
    setState(() {
      xp = earned;
      streak = days;
      remaining = left;
      this.trophy = trophy;
      visible = true;
    });
    final span = Duration(
      milliseconds: trophy != null
          ? 3400
          : days != null
          ? 2580
          : 1820,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      timer = Timer(span, clear);
    } else {
      timeline.duration = span;
      timeline.forward(from: 0);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    timeline.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (visible)
          Positioned(
            left: 14,
            right: 14,
            bottom: 12,
            child: IgnorePointer(
              child: SafeArea(
                top: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 385),
                    child: RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: timeline,
                        builder: (c, _) {
                          final t = still ? .5 : timeline.value;
                          final enter = Curves.easeOutCubic.transform(
                            (t / .16).clamp(0.0, 1.0),
                          );
                          final exit = Curves.easeInQuad.transform(
                            ((t - .81) / .19).clamp(0.0, 1.0),
                          );
                          final heat = still
                              ? 0.0
                              : math.sin(math.pi * (t * 1.6).clamp(0.0, 1.0));
                          final scale = still
                              ? 1.0
                              : 1 -
                                    (1 - enter) * .16 +
                                    .027 *
                                        math.sin(
                                          math.pi * (t * 4).clamp(0.0, 1.0),
                                        );
                          return Opacity(
                            opacity: enter * (1 - exit),
                            child: Transform.translate(
                              offset: Offset(0, 30 * (1 - enter) - 12 * exit),
                              child: Transform.scale(
                                scale: scale,
                                child: _banner(c, t, heat),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _banner(BuildContext c, double t, double heat) {
    final lit = streak != null;
    final palette = c.lq;
    final accent = lit ? fireColor(streak!) : palette.mint;
    final detail = lit
        ? tr(
            "$streak ${streak == 1 ? 'día' : 'días'} de racha",
            '$streak day streak',
          )
        : remaining == null
        ? tr("Tarea completada", 'Task completed')
        : remaining == 1
        ? tr("Falta 1 tarea para la racha", '1 task left for the streak')
        : tr(
            "Faltan $remaining tareas para la racha",
            '$remaining tasks left for the streak',
          );
    final compact =
        MediaQuery.sizeOf(c).height < 415 ||
        MediaQuery.textScalerOf(c).scale(14) > 23;
    return Semantics(
      liveRegion: true,
      label: tr(
        '${lit ? "¡Racha encendida! " : ""}$detail. +$xp XP'
            '${trophy == null ? "" : ". $trophy"}',
        '${lit ? "Streak lit! " : ""}$detail. +$xp XP${trophy == null ? "" : ". $trophy"}',
      ),
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: accent.withValues(alpha: .46)),
          gradient: LinearGradient(
            colors: [
              Color.alphaBlend(
                accent.withValues(alpha: .18),
                palette.panelColor,
              ),
              palette.panelColor,
            ],
            stops: const [0, .82],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .24),
              offset: const Offset(0, 5),
              blurRadius: 18,
            ),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 14,
            vertical: compact ? 7 : 13,
          ),
          child: Row(
            children: [
              if (lit)
                Transform.scale(
                  scale: 1 + heat * .17,
                  child: StreakFlame(
                    streak!,
                    lit: true,
                    size: compact ? 32 : 44,
                    phase: t * 1.65,
                    heat: heat,
                  ),
                )
              else
                Container(
                  width: 35,
                  height: 35,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent,
                  ),
                  alignment: Alignment.center,
                  child: Transform.scale(
                    scale: 1 + heat * .18,
                    child: Icon(
                      Icons.check_rounded,
                      color: palette.ink,
                      size: 25,
                    ),
                  ),
                ),
              const SizedBox(width: 11),
              Expanded(
                child: FittedBox(
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.scaleDown,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (lit && !compact)
                        Text(
                          tr('¡Racha encendida!', 'Streak lit!'),
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      Text(
                        detail,
                        style: TextStyle(
                          fontSize: lit && !compact ? 14 : 16,
                          fontWeight: lit && !compact
                              ? FontWeight.w500
                              : FontWeight.w700,
                        ),
                      ),
                      if (trophy != null)
                        Text(
                          trophy!,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: palette.gold,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: accent,
                ),
                child: Text(
                  '+$xp XP',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    color:
                        ThemeData.estimateBrightnessForColor(accent) ==
                            Brightness.light
                        ? const Color(0xff171324)
                        : Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
