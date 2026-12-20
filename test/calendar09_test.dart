import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/calendar_link.dart';
import 'package:lifequest/phone.dart';
import 'package:lifequest/device_calendar.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/style.dart';

void main() {
  Quest sample() => Quest(
    id: 'q',
    title: 'Preparar reunión',
    start: '2026-12-18',
    time: '13:10',
    deadline: '14:30',
    items: ['Revisar'],
  );
  test('Todo el día usa medianoche UTC incluso al cambiar la hora', () {
    for (final d in ['2026-03-29', '2026-10-25']) {
      final e = asEvent(
        sample()
          ..time = ''
          ..start = d,
      );
      expect(
        e['start'],
        DateTime.parse('${d}T00:00:00Z').millisecondsSinceEpoch,
      );
      expect(e['end'] - e['start'], 86400000);
      expect(asTask(e, id: 'copy').time, isEmpty);
      expect(asTask(e, id: 'copy').start, d);
    }
  });
  test('La hora de fin y los detalles propios de LifeQuest se conservan', () {
    final q = sample();
    final e = asEvent(q);
    expect(e['end'] - e['start'], 80 * 60000);
    final imported = asTask(e, old: q);
    expect(imported.toJson(), q.toJson());
    expect(asEvent(q..deadline = '')['end'] - e['start'], 30 * 60000);
  });
  test('Cambios en ambos extremos y eventos eliminados no se pisan', () {
    final q = sample();
    final e = asEvent(q);
    final l = {'task': questStamp(q), 'remote': eventStamp(e)};
    expect(direction(l, q, e), Direction.none);
    q.title = 'Nuevo';
    expect(direction(l, q, e), Direction.toGoogle);
    e['title'] = 'Otra edición';
    expect(direction(l, q, e), Direction.conflict);
    expect(direction(l, sample(), e), Direction.fromGoogle);
    expect(direction(l, q, null), Direction.unavailable);
    expect(direction(l, q, {...e, 'series': true}), Direction.unavailable);
    expect(direction(l, q, {...e, 'other': true}), Direction.unavailable);
  });
  test('Mover fecha conserva subtareas y no reescribe XP', () {
    final q = sample();
    final g = Game()..quests.add(q);
    g.setChecked(q, DateTime(2026, 12, 18), 0, true);
    applyRemote(g, q, asEvent(sample()..start = '2026-12-19'));
    final next = g.quests.single;
    expect(g.checked(next, DateTime(2026, 12, 19)), isTrue);
    g.toggle(next, DateTime(2026, 12, 19));
    expect(() => applyRemote(g, next, asEvent(q)), throwsFormatException);
    expect(g.xp, 25);
    expect(g.quests.single.start, '2026-12-19');
  });
  testWidgets(
    'Conexión a petición, copia de evento, envío, vuelta y conflicto',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final g = Game()..quests.add(sample());
      const watcher = MethodChannel('es.alesis.lifequest/phone/calendar');
      messenger.setMockMethodCallHandler(watcher, (c) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(watcher, null));
      final calls = <String>[];
      final events = <Map>[
        {...asEvent(sample()..title = 'Taller de radio'), 'id': 6},
      ];
      messenger.setMockMethodCallHandler(phone, (c) async {
        calls.add(c.method);
        switch (c.method) {
          case 'permission':
          case 'canWrite':
            return true;
          case 'calendars':
            return [
              {
                'id': 3,
                'account': 'test@example.invalid',
                'label': 'Personal',
                'write': true,
              },
            ];
          case 'day':
            return events;
          case 'event':
            return events.singleWhere((e) => e['id'] == c.arguments['id']);
          case 'writeEvent':
            final args = c.arguments as Map;
            expect(args['calendar'], 3);
            if (args.containsKey('id')) {
              expect(args['wasTitle'], events.last['title']);
              events.last.addAll(args);
            } else {
              events.add({...args, 'id': 7});
            }
            return 7;
        }
        throw StateError(c.method);
      });
      addTearDown(() => messenger.setMockMethodCallHandler(phone, null));
      await t.pumpWidget(
        MaterialApp(
          theme: lifeTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: DeviceCalendar(
                day: DateTime(2026, 12, 18),
                game: g,
                prefs: prefs,
                scope: 'perfil',
                revision: 0,
                changed: (f) => f(),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(calls, isEmpty);
      Future<void> tap(Finder f, {bool sheet = false}) async {
        await t.ensureVisible(f);
        await t.tap(f);
        // The progress bar remains active while the selector is open.
        if (sheet) {
          await t.pump();
          await t.pump(const Duration(milliseconds: 500));
          return;
        }
        await t.pumpAndSettle();
      }

      await tap(find.text('Conectar calendario'), sheet: true);
      await tap(find.text('Personal'), sheet: true);
      await tap(find.text('Aplicar selección'), sheet: true);
      await t.pumpAndSettle();
      expect(find.text('Taller de radio'), findsOneWidget);
      expect(calls.contains('writeEvent'), isFalse);
      await tap(find.byTooltip('Copiar como tarea'));
      expect(g.quests.last.title, 'Taller de radio');
      expect(find.byTooltip('Copiar como tarea'), findsNothing);
      await tap(find.text('Vincular una tarea'), sheet: true);
      await tap(find.text('Preparar reunión'));
      expect(events.length, 2);
      expect(events.last['title'], 'Preparar reunión');
      g.quests.first.title = 'Informe de ventas';
      await tap(find.byTooltip('Actualizar'));
      expect(events.last['title'], 'Informe de ventas');
      expect(events.length, 2);
      events.last['title'] = 'Resumen anual';
      await tap(find.byTooltip('Actualizar'));
      expect(g.quests.first.title, 'Resumen anual');
      g.quests.first.title = 'Llamar';
      events.last['title'] = 'Revisar';
      await tap(find.byTooltip('Actualizar'));
      expect(find.textContaining('Hay cambios'), findsOneWidget);
      expect(g.quests.first.title, 'Llamar');
      expect(events.last['title'], 'Revisar');
      await tap(find.text('Desconectar'));
      expect(find.text('Conectar calendario'), findsOneWidget);
      expect(prefs.containsKey('google-device-v1-perfil'), isFalse);
    },
  );
}
