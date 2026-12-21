import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lifequest/account.dart';
import 'package:lifequest/agenda_picker.dart';
import 'package:lifequest/editor.dart';
import 'package:lifequest/integrations.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/manual.dart';
import 'package:lifequest/note_data.dart';
import 'package:lifequest/spark.dart';
import 'package:lifequest/style.dart';
import 'package:lifequest/task_sync.dart';
import 'update091_test.dart' show open, tap, back, closeApp;
import 'update092_test.dart' show settings, profile;

void main() {
  final d = DateTime(2026, 12, 20);
  final prev = DateTime(2026, 12, 19);
  Quest recurring() => Quest(
    id: 'p',
    title: 'Caminar',
    frequency: 'repeat',
    xp: 5000,
    start: dayKey(prev),
  );
  test(
    'Llama apagada mantiene el contador. Una opcional no impide encenderlo.',
    () {
      final q = recurring(), g = Game();
      g.quests.addAll([
        q,
        Quest(id: 'opt', title: 'Leer', required: false, start: dayKey(d)),
      ]);
      g.toggle(q, prev);
      Map view() => QuestWidget.snapshot(g, d, titles: true)['days'][dayKey(d)];
      expect(view()['lit'], false);
      expect(view()['streak'], 1);
      expect(
        (view()['tasks'] as String).split('\n'),
        unorderedEquals(['Caminar', 'Leer']),
      );
      g.toggle(q, d);
      expect(view()['lit'], true);
      expect(view()['streak'], 2);
      expect(view()['pending'], 1);
      expect(view()['tasks'], 'Leer');
      expect(view()['rank'], rankIndex(view()['level']));
      expect(view()['shield'], ranks[view()['rank']]);
      g.toggle(g.quests.last, d);
      expect(view()['pending'], 0);
      expect(view()['tasks'], '');
      expect(view()['lit'], true);
      g.toggle(q, d);
      expect(view()['lit'], false);
      expect(view()['streak'], 1);
      expect(QuestWidget.providers.length, 5);
    },
  );
  test('Día libre, nueva temporada y paletas de racha', () {
    final g = Game();
    final q = recurring()..end = dayKey(prev);
    g.quests.add(q);
    g.toggle(q, prev);
    final day = QuestWidget.snapshot(g, d)['days'][dayKey(d)];
    expect(day['rest'], true);
    expect(day['lit'], false);
    expect(day['streak'], 1);
    expect([0, 50, 51, 150, 151, 364, 365, 730, 1000, 3660].map(flameTier), [
      0,
      0,
      1,
      1,
      2,
      2,
      3,
      4,
      5,
      5,
    ]);
    final start = DateTime(2026, 11, 30);
    final a = recurring()..start = dayKey(start);
    final timeline = Game()
      ..quests.add(a)
      ..toggle(a, start);
    final many = QuestWidget.snapshot(timeline, start)['days'];
    expect(many['2026-11-30']['level'], greaterThan(1));
    expect(many['2026-12-01']['level'], 1);
  });
  test(
    'Solo se puede importar una cuenta vacía. Se conservan tareas, fechas, XP e insignias antiguas.',
    () {
      final q = recurring();
      final g = Game()
        ..quests.add(q)
        ..toggle(q, prev);
      g.notes.add(
        (Memo()
              ..title = 'Compras'
              ..photo = 'privado.jpg')
            .encode(),
      );
      final data = jsonDecode(g.encode())
        ..['spent'] = 10
        ..['passes'] = ['T1']
        ..['claimed'] = ['T1|1|2026'];
      final copy = prepareImport(jsonEncode({'game': data}));
      expect(copy.notes.first, isNot(contains('privado.jpg')));
      expect(copy.claimed.single, 'T1|1|2026');
      expect(copy.done(copy.quests.single, prev), true);
      expect(copy.done(copy.quests.single, d), false);
      expect(copy.xp, 5000);
      expect(canImportState(0, Game(), dirty: false), true);
      expect(canImportState(0, g, dirty: false), false);
      expect(canImportState(1, Game(), dirty: false), false);
      expect(canImportState(0, Game(), dirty: true), false);
    },
  );
  test(
    'Una respuesta vacía, antigua o inválida no sustituye un estado ya sincronizado',
    () {
      expect(
        () => decodeState({'revision': 4, 'state': null}, previous: 4),
        throwsFormatException,
      );
      expect(
        () => decodeState({'revision': 0, 'state': null}, previous: 1),
        throwsStateError,
      );
      expect(
        () => decodeState(
          {'revision': 0, 'state': null},
          previous: 0,
          wrote: true,
        ),
        throwsFormatException,
      );
      expect(
        () => decodeState({'revision': 5}, previous: 4),
        throwsFormatException,
      );
      final game = Game()..quests.add(recurring());
      final state = decodeState(
        {'revision': 6, 'state': jsonDecode(game.encode())},
        previous: 5,
        wrote: true,
      );
      expect(state.game!.quests.single.title, 'Caminar');
    },
  );
  testWidgets(
    'No cambia el día al cancelar el mes y limita el 31 al fin de febrero',
    (t) async {
      var selected = DateTime(2025, 1, 31);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AgendaPicker(selected: selected, onDay: (d) => selected = d),
          ),
        ),
      );
      await tap(t, find.byKey(const ValueKey('change-year')));
      await tap(t, find.byKey(const ValueKey('year-2024')));
      expect(selected, DateTime(2025, 1, 31));
      await tap(t, find.text('Cancelar'));
      expect(selected, DateTime(2025, 1, 31));
      await tap(t, find.byKey(const ValueKey('change-year')));
      await tap(t, find.text('2024'));
      await tap(t, find.byTooltip('Volver al año'));
      await tap(t, find.text('2024'));
      await tap(t, find.text('Febrero'));
      expect(selected, DateTime(2024, 2, 29));
    },
  );
  testWidgets(
    'Los ajustes de cuenta solo se abren con el engranaje. El pase se reclama por nivel.',
    (t) async {
      await open(t);
      await profile(t);
      expect(find.text('Mi cuenta'), findsNothing);
      expect(find.text('Cerrar sesión'), findsNothing);
      await tap(t, find.byIcon(Icons.shield_outlined));
      expect(find.textContaining('QuestCoins'), findsNothing);
      expect(find.text('Reclamar'), findsOneWidget);
      await tap(t, find.text('Reclamar'));
      expect(find.text('Reclamar'), findsNothing);
      await closeApp(t);
    },
  );
  testWidgets(
    'Botón del manual abre el editor de hábitos y no añade nada sin confirmar',
    (t) async {
      await open(t);
      await settings(t);
      await tap(t, find.byTooltip('Ayuda'));
      await tap(t, find.text('Repite un hábito'));
      await tap(t, find.byKey(const ValueKey('guide-habito')));
      expect(
        t.widget<QuestEditor>(find.byType(QuestEditor)).startRepeat,
        isTrue,
      );
      await back(t);
      expect(find.text('Misiones de hoy'), findsOneWidget);
      await closeApp(t);
    },
  );
  testWidgets('Acceso directo a Interfaz y reducir movimiento', (t) async {
    final p = await open(t);
    await settings(t);
    await tap(t, find.text('Manual de usuario'));
    await t.enterText(find.byType(TextField).first, 'personaliza la');
    await t.pumpAndSettle();
    await tap(t, find.text('Personaliza la interfaz'));
    await tap(t, find.byKey(const ValueKey('guide-interfaz')));
    expect(find.byType(UserManual), findsNothing);
    await tap(t, find.text('Reducir movimiento'));
    expect(p.getBool('look-still'), true);
    await back(t);
    await back(t);
    await tap(t, find.byIcon(Icons.home_rounded));
    expect(find.byType(StreakFlame), findsOneWidget);
    await closeApp(t);
  });
  testWidgets(
    'Pantalla de cuenta con registro, correo inválido y perfil local',
    (t) async {
      var guest = false;
      await t.pumpWidget(
        MaterialApp(
          theme: lifeTheme(),
          home: LoginPage(guest: () => guest = true),
        ),
      );
      await t.pumpAndSettle();
      await tap(t, find.text('Crear una cuenta'));
      expect(find.text('Crear cuenta'), findsOneWidget);
      await tap(t, find.text('Crear cuenta'));
      expect(
        find.text('Escribe un correo electrónico válido.'),
        findsOneWidget,
      );
      await tap(t, find.text('Usar solo este dispositivo'));
      expect(guest, true);
    },
  );
}
