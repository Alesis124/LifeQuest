import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/challenges.dart';
import 'package:lifequest/dashboard.dart';
import 'package:lifequest/main.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/style.dart';

import 'update091_test.dart' show closeApp, tap;

Game daily(Iterable<DateTime> done) {
  final q = Quest(
    id: 'd',
    title: 'Diaria',
    start: '2026-12-26',
    frequency: 'repeat',
  );
  final g = Game()..quests.add(q);
  for (final d in done) {
    g.toggle(q, d);
  }
  return g;
}

DateTime day(int n) => DateTime(2026, 12, 25 + n);

Map<String, Object> duel(
  int id, {
  String kind = 'habit',
  String title = 'Correr',
  bool incoming = false,
  bool accepted = true,
  bool over = false,
}) => {
  'id': id,
  'kind': kind,
  'title': kind == 'habit' ? title : '',
  'days': 7,
  'name': 'nombre_de_usuario_largo_$id',
  'incoming': incoming,
  'accepted': accepted,
  'mine': 3,
  'theirs': 5,
  if (accepted) 'start': '2026-12-26',
  if (accepted) 'end': '2027-01-01',
  if (accepted) 'left': over ? 0 : 4,
  if (accepted) 'over': over,
};

void screen(WidgetTester t, Size size) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

void main() {
  test('Un protector por semana cumplida cubre el día que fallas', () {
    // Siete días seguidos, se falla el octavo y se sigue.
    final g = daily([for (var i = 1; i <= 7; i++) day(i), day(9)]);
    final week = g.run(day(7));
    expect((week.days, week.shields, week.toNext), (7, 1, 7));
    final after = g.run(day(9));
    expect((after.days, after.shields), (8, 0));
    expect(after.saved, {dayKey(day(8))});
    // Sin protectores, el siguiente fallo rompe la racha.
    expect(g.streak(day(11)), 0);
  });

  test('Hoy sin terminar no gasta protector ni rompe la racha', () {
    final g = daily([for (var i = 1; i <= 7; i++) day(i)]);
    final run = g.run(day(8));
    expect((run.days, run.shields, run.saved.length), (7, 1, 0));
  });

  test('Como mucho se guardan dos protectores', () {
    final g = daily([for (var i = 1; i <= 30; i++) day(i)]);
    expect(g.run(day(30)).shields, shieldMax);
    // Dos fallos seguidos cubiertos; el tercero ya no.
    expect(g.run(day(33)).days, 30);
    expect(g.run(day(34)).days, 0);
  });

  test('El reto de la semana es el mismo de lunes a domingo', () {
    final monday = Weekly.at(DateTime(2026, 12, 21, 8));
    final sunday = Weekly.at(DateTime(2026, 12, 27, 23));
    expect(monday.id, 'reto-s2026-12-21');
    expect(sunday.id, monday.id);
    expect(sunday.title, monday.title);
    expect(Weekly.at(DateTime(2026, 12, 28)).title, isNot(monday.title));
    // También antes de la fecha de referencia.
    expect(Weekly.at(DateTime(2025, 3, 3)).title, isNotEmpty);
  });

  test('Cuenta las semanas en las que se llegó al objetivo', () {
    final g = Game();
    final week = Weekly.at(DateTime(2026, 12, 21));
    g.quests.add(week.quest(week.monday));
    for (var i = 0; i < week.target; i++) {
      expect(weeklyWins(g), 0);
      g.toggle(g.quests.single, DateTime(2026, 12, 21 + i));
    }
    expect(week.progress(g), week.target);
    expect(weeklyWins(g), 1);
    expect(g.quests.single.required, isFalse);
  });

  test('Los hábitos aceptados se vuelven tareas y los cancelados se van', () {
    final list = Duel.list([
      duel(1),
      duel(2, kind: 'xp'),
      duel(3, accepted: false, incoming: true),
    ]);
    final first = planDuels([], list, [], '2026-12-26');
    expect(first.fresh.map((q) => q.id), ['reto-f1']);
    expect(first.seen, ['reto-f1']);
    expect(first.gone, isEmpty);
    // Si la borraste, no vuelve.
    expect(planDuels([], list, first.seen, '2026-12-26').fresh, isEmpty);
    // El amigo abandona.
    final gone = planDuels(first.fresh, [], first.seen, '2026-12-28');
    expect(gone.gone.single.id, 'reto-f1');
    // Los ya terminados se quedan en el historial.
    expect(planDuels(first.fresh, [], first.seen, '2027-01-02').gone, isEmpty);
  });

  testWidgets('Apuntarse, marcar, aceptar y retar a un amigo', (t) async {
    screen(t, const Size(360, 780));
    final game = Game();
    final now = DateTime(2026, 12, 26, 12);
    final sent = <(String, Object?)>[];
    var invites = [
      duel(4, accepted: false, incoming: true),
      duel(5, over: true),
    ];
    await t.pumpWidget(
      MaterialApp(
        theme: lifeTheme(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 780),
            textScaler: TextScaler.linear(1.45),
            disableAnimations: true,
          ),
          child: ChallengesPage(
            read: () => game,
            now: () => now,
            online: true,
            add: game.quests.add,
            check: (q) => game.toggle(q, now),
            onDuels: (_) {},
            server: (path, {String method = 'GET', Object? body}) async {
              if (method == 'POST') sent.add((path, body));
              if (path == '/friends') {
                return [
                  {'name': 'Pepe', 'accepted': 1},
                  {'name': 'Pendiente', 'accepted': 0},
                ];
              }
              if (path.endsWith('/accept')) invites = [duel(4)];
              return invites;
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('Apuntarme'));
    await tap(t, find.text('Hecho hoy'));
    expect(game.completions, hasLength(1));
    expect(find.text('Deshacer lo de hoy'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Aceptar'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(t.takeException(), isNull);
    await tap(t, find.text('Aceptar'));
    expect(sent.single.$1, '/challenges/4/accept');
    expect(find.text('Quedan 4 días.'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Retar a un amigo'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(t, find.text('Retar a un amigo'));
    expect(find.text('@Pepe'), findsOneWidget);
    await tap(t, find.text('Enviar'));
    expect(sent.last.$1, '/challenges');
    expect(sent.last.$2, {
      'name': 'Pepe',
      'kind': 'xp',
      'title': '',
      'days': 7,
    });
    expect(t.takeException(), isNull);
  });

  testWidgets('Sin cuenta hay reto semanal desde la pantalla Hoy', (t) async {
    screen(t, const Size(393, 851));
    SharedPreferences.setMockInitialValues({});
    final p = await SharedPreferences.getInstance();
    await t.pumpWidget(LifeQuest(p, local: true));
    await t.pumpAndSettle();
    await tap(t, find.text('Retos'));
    expect(find.text('Reto de la semana'), findsOneWidget);
    expect(
      find.text('Con una cuenta puedes retar a tus amigos.'),
      findsOneWidget,
    );
    await tap(t, find.text('Apuntarme'));
    await tap(t, find.text('Hecho hoy'));
    expect(find.text('Deshacer lo de hoy'), findsOneWidget);
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    // La meta cambia cada semana: hay retos de un solo día.
    expect(
      find.textContaining(RegExp(r'· 1 de \d|conseguido!')),
      findsOneWidget,
    );
    await closeApp(t);
  });

  testWidgets('Un panel nuevo aparece en su sitio en un orden guardado', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({
      'dashboard-u-order': ['Racha', 'Misiones'],
    });
    final p = await SharedPreferences.getInstance();
    await t.pumpWidget(
      MaterialApp(
        theme: lifeTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: DashboardLayout(
              prefs: p,
              uid: 'u',
              panels: const {
                'Nivel': Text('uno'),
                'Retos': Text('dos'),
                'Racha': Text('tres'),
                'Misiones': Text('cuatro'),
              },
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    double top(String s) => t.getTopLeft(find.text(s)).dy;
    expect(top('uno'), lessThan(top('dos')));
    expect(top('dos'), lessThan(top('tres')));
    expect(top('tres'), lessThan(top('cuatro')));
  });
}
