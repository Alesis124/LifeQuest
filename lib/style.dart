import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'account.dart' show lifeQuestLogoSvg;

class QuestPalette {
  final bool light;
  const QuestPalette(this.light);
  Color get bg => light ? const Color(0xfff6f5fc) : const Color(0xff101019);
  Color get panelColor => light ? Colors.white : const Color(0xff1b1c2a);
  Color get line => light ? const Color(0xffdedbea) : const Color(0xff38384d);
  Color get ink => light ? Colors.white : const Color(0xff21183c);
  Color get lilac => light ? const Color(0xff6142b2) : const Color(0xffbfacff);
  Color get subtle => light ? const Color(0xff605d72) : const Color(0xffbabacf);
  Color get mint => light ? const Color(0xff006956) : const Color(0xff75e4c4);
  Color get gold => light ? const Color(0xff875100) : const Color(0xffffca75);
  Color get rail => light ? const Color(0xfffdfcff) : const Color(0xff151521);
  Color get selected =>
      light ? const Color(0xffe7dfff) : const Color(0xff44356b);
}

extension QuestColors on BuildContext {
  QuestPalette get lq =>
      QuestPalette(Theme.of(this).brightness == Brightness.light);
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
String pretty(DateTime d) =>
    '${capitalize(weekdays[d.weekday - 1])}, ${d.day} de ${const ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"][d.month - 1]}';
ThemeData lifeTheme([Brightness mode = Brightness.dark]) {
  final p = QuestPalette(mode == Brightness.light);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff7455c3),
        brightness: mode,
      ).copyWith(
        primary: p.lilac,
        onPrimary: p.ink,
        surface: p.bg,
        tertiary: p.mint,
        onSurface: p.light ? const Color(0xff211e30) : const Color(0xfff3f2fc),
        onSurfaceVariant: p.subtle,
        outlineVariant: p.line,
      );
  return ThemeData(
    useMaterial3: true,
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
      color: p.panelColor,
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
      fillColor: p.light ? const Color(0xfff2f0f9) : const Color(0xff171723),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: p.line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        side: BorderSide(
          color: p.light ? const Color(0xff9189aa) : const Color(0xff686181),
        ),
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
      SvgPicture.string(lifeQuestLogoSvg, width: 34, height: 34),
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
  Widget build(BuildContext context) => Card(
    child: Padding(padding: EdgeInsets.all(inset), child: child),
  );
}

class Adventure extends StatelessWidget {
  final int xp, today, coins;
  const Adventure(this.xp, this.today, this.coins, {super.key});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(23),
    child: CustomPaint(
      painter: const _Landscape(),
      child: LayoutBuilder(
        builder: (c, b) {
          final small = b.maxWidth < 440;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              small ? 19 : 28,
              small ? 21 : 26,
              18,
              small ? 19 : 26,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'TU AVENTURA',
                  style: TextStyle(
                    color: Color(0xffdbd0ff),
                    letterSpacing: 1.75,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Nivel ${1 + xp ~/ 250}',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: small ? 30 : 37,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1,
                  ),
                ),
                const SizedBox(height: 13),
                SizedBox(
                  width: b.maxWidth * .49,
                  child: LinearProgressIndicator(
                    backgroundColor: const Color(0x24ffffff),
                    value: (xp % 250) / 250,
                    borderRadius: BorderRadius.circular(6),
                    minHeight: 7,
                    color: const Color(0xff75e4c4),
                    semanticsLabel: 'Avance al siguiente nivel',
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  '${xp % 250} de 250 XP',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: Color(0xffebe6ff),
                  ),
                ),
                const SizedBox(height: 19),
                Wrap(
                  spacing: 16,
                  runSpacing: 10,
                  children: [
                    reward(
                      Icons.bolt_rounded,
                      '+$today XP hoy',
                      const Color(0xff75e4c4),
                    ),
                    reward(
                      Icons.paid_outlined,
                      '$coins',
                      const Color(0xffffca75),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
  Widget reward(IconData icon, String s, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 17, color: color),
      const SizedBox(width: 5),
      Flexible(
        child: Text(
          s,
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ],
  );
}

class _Landscape extends CustomPainter {
  const _Landscape();
  @override
  bool shouldRepaint(_Landscape oldDelegate) => false;
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width,
        h = s.height,
        rect = Offset.zero & s,
        cx = w * .78,
        cy = h * .50;
    final sc = math.min(w / 348, h / 180);
    final p = Paint();
    canvas.drawRect(
      rect,
      p
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xff3d307c),
            Color(0xff8862cc),
            Color(0xffedaba0),
            Color(0xff534379),
          ],
          stops: [0, .37, .61, 1],
        ).createShader(rect),
    );
    p.shader = null;
    final rand = math.Random(33);
    for (int i = 0; i < 80; i++) {
      final x = rand.nextDouble() * w,
          y = rand.nextDouble() * h * .46,
          r = rand.nextDouble();
      canvas.drawCircle(
        Offset(x, y),
        r * .86 + .32,
        p..color = Color.fromRGBO(255, 244, 221, .4 + .5 * r),
      );
      if (i % 13 == 0) {
        canvas.drawRect(
          Rect.fromCenter(center: Offset(x, y), width: 5, height: 1),
          p,
        );
        canvas.drawRect(
          Rect.fromCenter(center: Offset(x, y), width: 1, height: 5),
          p,
        );
      }
    }
    void polygon(List<double> v, int col) {
      final path = Path()..moveTo(v[0], v[1]);
      for (int i = 2; i < v.length; i += 2) {
        path.lineTo(v[i], v[i + 1]);
      }
      canvas.drawPath(path..close(), p..color = Color(col));
    }

    for (int i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset(cx, cy),
        (52 - 9 * i) * sc,
        p..color = Color([0x19ffda9d, 0x33ffdb9d, 0xffffe2a8][i]),
      );
    }
    for (int i = 0; i < 3; i++) {
      final y = h * (.55 + i * .027);
      canvas.drawRect(
        Rect.fromLTWH(cx - (120 + i * 32) * sc, y, (56 - i * 6) * sc, 1.3 * sc),
        p..color = const Color(0x42ffdbcf),
      );
      canvas.drawRect(
        Rect.fromLTWH(cx + (43 + i * 16) * sc, y - 33 * sc, 38 * sc, sc),
        p,
      );
    }
    polygon([
      0,
      h,
      0,
      h * .53,
      w * .37,
      h * .39,
      w * .56,
      h * .58,
      w * .66,
      h * .49,
      cx,
      h * .62,
      w * .927,
      h * .43,
      w,
      h * .53,
      w,
      h,
    ], 0xff9166ae);
    polygon([
      0,
      h,
      0,
      h * .5,
      w * .38,
      h * .62,
      w * .52,
      h * .5,
      w * .64,
      h * .66,
      w * .72,
      h * .54,
      cx,
      h * .62,
      w * .90,
      h * .56,
      w,
      h * .68,
      w,
      h,
    ], 0xff654b97);
    polygon([
      0,
      h,
      0,
      h * .7,
      w * .34,
      h * .61,
      w * .49,
      h * .70,
      w * .6,
      h * .61,
      w * .72,
      h * .69,
      cx,
      h * .60,
      w * .92,
      h * .65,
      w,
      h * .57,
      w,
      h,
    ], 0xff453271);
    canvas.save();
    canvas.translate(cx, h * .62);
    canvas.scale(sc);
    void box(double x, double y, double a, double b, int col) =>
        canvas.drawRect(Rect.fromLTWH(x, y, a, b), p..color = Color(col));
    void tower(double x, double height, double width) {
      box(x - width / 2, -height, width, height + 2, 0xff29204e);
      box(x, -height, width / 2, height + 2, 0xff4a337c);
      polygon([
        x - width * .7,
        -height,
        x,
        -height - width * 1.52,
        x + width * .7,
        -height,
      ], 0xff191936);
      polygon([
        x,
        -height - width * 1.52,
        x + width * .7,
        -height,
        x,
        -height,
      ], 0xff664b9c);
      for (double y = -height + 4; y < -4; y += 9)
        box(x - 1, y, 1.6, 4, 0xffffd49b);
    }

    box(-18, -16, 36, 19, 0xff28204b);
    box(-.8, -68, 1.4, 29, 0xff221a45);
    polygon([0, -68, 9, -70, 18, -67, 10, -63, 0, -64], 0xffff906f);
    tower(0, 34, 13);
    tower(-12, 23, 9);
    tower(11, 28, 8);
    tower(-19, 16, 6);
    tower(18, 16, 7);
    box(-3, -8, 6, 12, 0xff17172e);
    canvas.restore();
    canvas.drawPath(
      Path()
        ..moveTo(0, h * .76)
        ..quadraticBezierTo(w * .5, h * .84, cx - 17 * sc, h * .61)
        ..lineTo(cx + 17 * sc, h * .61)
        ..lineTo(w, h * .8)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      p..color = const Color(0xff33275f),
    );
    canvas.drawPath(
      Path()
        ..moveTo(cx - 1, h * .62)
        ..cubicTo(
          cx + 44 * sc,
          h * .7,
          cx - 62 * sc,
          h * .76,
          cx - 20 * sc,
          h * .91,
        )
        ..lineTo(cx + 6 * sc, h)
        ..lineTo(cx + 37 * sc, h)
        ..cubicTo(cx - 61 * sc, h * .81, cx + 53 * sc, h * .74, cx + 2, h * .62)
        ..close(),
      p..color = const Color(0xffad86dc),
    );
    for (int i = 0; i < 48; i++) {
      final x = w * (.31 + rand.nextDouble() * .75);
      if ((x - cx).abs() < 55 * sc) continue;
      final base = h * (.75 + rand.nextDouble() * .32),
          t = sc * (12 + rand.nextDouble() * 38);
      final col = i % 2 == 0 ? 0xff1b193c : 0xff27204d;
      polygon([
        x - t * .34,
        base,
        x - t * .15,
        base - t * .38,
        x - t * .26,
        base - t * .38,
        x,
        base - t,
        x + t * .26,
        base - t * .38,
        x + t * .15,
        base - t * .38,
        x + t * .34,
        base,
        x + t * .34,
        h,
        x - t * .34,
        h,
      ], col);
    }
    canvas.drawRect(
      rect,
      p
        ..shader = const LinearGradient(
          colors: [Color(0xff211d46), Color(0xef292353), Color(0x0035286d)],
          stops: [0, .29, .73],
        ).createShader(rect),
    );
  }
}
