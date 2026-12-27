import 'motion.dart';
import 'progress.dart';

import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'account.dart' show lifeQuestLogoSvg;
import 'i18n.dart';

List<(String, int, int)> get accentChoices => <(String, int, int)>[
  ('Iris', 0xff6641bb, 0xffc1acff),
  (tr('Océano', 'Ocean'), 0xff155ac5, 0xff8dbbff),
  (tr('Turquesa', 'Turquoise'), 0xff006d68, 0xff62e0ce),
  (tr('Bosque', 'Forest'), 0xff23733d, 0xff85da98),
  (tr('Ámbar', 'Amber'), 0xff915200, 0xffffbf58),
  ('Coral', 0xffb13b2c, 0xffff9986),
  (tr('Rosa', 'Pink'), 0xffab2568, 0xffff9bc9),
  (tr('Grafito', 'Graphite'), 0xff434b59, 0xffc9d1de),
];

class QuestPalette extends ThemeExtension<QuestPalette> {
  final bool light, glass, compact, shortNav, contrast;
  final int tone;
  const QuestPalette(
    this.light, {
    this.tone = 0,
    this.glass = false,
    this.compact = false,
    this.shortNav = false,
    this.contrast = false,
  });
  Color get foreground => light ? Colors.black : Colors.white;
  Color get lilac {
    final accent = Color(
      light ? accentChoices[tone].$2 : accentChoices[tone].$3,
    );
    return contrast
        ? Color.alphaBlend(foreground.withValues(alpha: .28), accent)
        : accent;
  }

  Color tint(Color c, double a) =>
      Color.alphaBlend(lilac.withValues(alpha: a), c);
  Color get bg => contrast
      ? (light ? Colors.white : Colors.black)
      : tint(
          light ? const Color(0xfffafbfc) : const Color(0xff0b0d12),
          glass ? 0.065 : .026,
        );
  Color get panelColor => contrast
      ? bg
      : tint(light ? Colors.white : const Color(0xff191b21), .018);
  Color get line => contrast
      ? (light ? const Color(0xff515151) : const Color(0xffbababa))
      : tint(light ? const Color(0xffe6e8ed) : const Color(0xff353840), .07);
  Color get ink => light ? Colors.white : const Color(0xff10151c);
  Color get subtle => contrast
      ? foreground
      : light
      ? const Color(0xff505765)
      : const Color(0xffc2c7d0);
  Color get mint => light ? const Color(0xff00695e) : const Color(0xff79e4cd);
  Color get gold => light ? const Color(0xff875100) : const Color(0xffffca75);
  Color get rail =>
      contrast ? bg : tint(light ? Colors.white : const Color(0xff13151a), .04);
  Color get selected => tint(panelColor, light ? 0.14 : .23);
  Color get surface =>
      glass ? panelColor.withValues(alpha: light ? 0.69 : .58) : panelColor;
  @override
  QuestPalette copyWith({
    bool? light,
    int? tone,
    bool? glass,
    bool? compact,
    bool? shortNav,
    bool? contrast,
  }) => QuestPalette(
    light ?? this.light,
    tone: tone ?? this.tone,
    glass: glass ?? this.glass,
    compact: compact ?? this.compact,
    shortNav: shortNav ?? this.shortNav,
    contrast: contrast ?? this.contrast,
  );
  @override
  QuestPalette lerp(ThemeExtension<QuestPalette>? other, double t) =>
      other is QuestPalette && t >= .5 ? other : this;
}

extension QuestColors on BuildContext {
  QuestPalette get lq =>
      Theme.of(this).extension<QuestPalette>() ??
      QuestPalette(Theme.of(this).brightness == Brightness.light);
}

/// The background is opaque per route. Frosting never reveals a previous page.
class Aura extends StatelessWidget {
  final Widget child;
  const Aura({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final p = context.lq;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (p.glass)
          Positioned.fill(
            child: IgnorePointer(child: CustomPaint(painter: _Glow(p))),
          ),
        child,
      ],
    );
  }
}

class _Glow extends CustomPainter {
  final QuestPalette p;
  const _Glow(this.p);
  @override
  bool shouldRepaint(_Glow old) => old.p != p;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(p.bg, BlendMode.srcOver);
    void bloom(double x, double y, double radius, Color color) {
      final focus = Offset(x * size.width, y * size.height);
      final r = size.shortestSide * radius;
      canvas.drawCircle(
        focus,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: p.light ? 0.32 : .39),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: focus, radius: r)),
      );
    }

    bloom(.88, .16, .96, p.lilac);
    bloom(.06, .59, .78, p.mint);
    bloom(.98, .94, .88, p.lilac);
  }
}

class Frost extends StatelessWidget {
  final Widget child;
  final double radius;
  const Frost({super.key, required this.child, this.radius = 22});
  @override
  Widget build(BuildContext context) {
    final p = context.lq;
    if (!p.glass) return child;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: Colors.white.withValues(alpha: p.light ? 0.88 : .26),
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: p.light ? 0.4 : .10),
                Colors.white.withValues(alpha: .018),
                p.lilac.withValues(alpha: .065),
              ],
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

const weekdays = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];
String capitalize(String t) =>
    t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
const _englishDays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _englishMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _spanishMonths = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];
String pretty(DateTime d) => english
    ? '${_englishDays[d.weekday - 1]}, ${d.day} ${_englishMonths[d.month - 1]}'
    : '${capitalize(weekdays[d.weekday - 1])}, ${d.day} de ${_spanishMonths[d.month - 1]}';
ThemeData lifeTheme([Brightness mode = Brightness.dark, QuestPalette? custom]) {
  final p = custom ?? QuestPalette(mode == Brightness.light);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: p.lilac,
        brightness: mode,
        contrastLevel: p.contrast ? 1 : 0,
      ).copyWith(
        primary: p.lilac,
        onPrimary: p.ink,
        surface: p.bg,
        tertiary: p.mint,
        onSurface: p.contrast
            ? p.foreground
            : p.light
            ? const Color(0xff211e30)
            : const Color(0xfff3f2fc),
        onSurfaceVariant: p.subtle,
        outlineVariant: p.line,
      );
  return ThemeData(
    useMaterial3: true,
    extensions: [p],
    visualDensity: p.compact ? VisualDensity.compact : VisualDensity.standard,
    brightness: mode,
    fontFamily: 'LqSans',
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: p.line),
        borderRadius: BorderRadius.circular(22),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.rail,
      indicatorColor: p.selected,
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(fontWeight: FontWeight.w600, fontSize: 11),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.panelColor),
    dialogTheme: DialogThemeData(backgroundColor: p.panelColor),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.tint(p.bg, .05),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: p.line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        side: BorderSide(color: p.tint(p.line, .32)),
      ),
    ),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SvgPicture.string(
        lifeQuestLogoSvg,
        excludeFromSemantics: true,
        width: 34,
        height: 34,
        colorFilter: ColorFilter.mode(context.lq.lilac, BlendMode.srcIn),
      ),
      const SizedBox(width: 9),
      const Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'LifeQuest',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w900,
              letterSpacing: -.8,
            ),
          ),
        ),
      ),
    ],
  );
}

class Panel extends StatelessWidget {
  final Widget child;
  final double inset;
  const Panel(this.child, {super.key, this.inset = 19});
  @override
  Widget build(BuildContext context) => Frost(
    child: Card(
      child: Padding(
        padding: EdgeInsets.all(context.lq.compact ? inset * .74 : inset),
        child: child,
      ),
    ),
  );
}

class Adventure extends StatelessWidget {
  final int xp, today;
  const Adventure(this.xp, this.today, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = context.lq, v = Progress(xp);
    return Panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Pulse(
                      value: v.level,
                      child: Text(
                        tr('Nivel total ${v.level}', 'Total level ${v.level}'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 26,
                          letterSpacing: -.8,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      tr(
                        '${v.earned} de ${v.needed} XP',
                        '${v.earned} of ${v.needed} XP',
                      ),
                      style: TextStyle(color: p.subtle),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox.square(
                dimension: 62,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: v.fraction),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 460),
                        curve: Curves.easeOutCubic,
                        builder: (c, x, _) => ExcludeSemantics(
                          child: CircularProgressIndicator(
                            value: x,
                            color: p.lilac,
                            backgroundColor: p.selected,
                            strokeCap: StrokeCap.round,
                            strokeWidth: 6,
                          ),
                        ),
                      ),
                    ),
                    Pulse(
                      value: xp,
                      burst: true,
                      child: Icon(Icons.bolt_rounded, size: 35, color: p.lilac),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              Pulse(
                value: today,
                child: _reward(
                  Icons.trending_up_rounded,
                  tr('+$today XP hoy', '+$today XP today'),
                  p.mint,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _reward(IconData icon, String s, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 18, color: color),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          s,
          style: TextStyle(fontWeight: FontWeight.w700, color: color),
        ),
      ),
    ],
  );
}
