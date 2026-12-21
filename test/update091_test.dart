import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/main.dart';
import 'package:lifequest/cache.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/notes.dart';
import 'package:lifequest/note_data.dart';
import 'package:lifequest/device_calendar.dart';
import 'package:lifequest/agenda_picker.dart';
import 'package:lifequest/calendar_link.dart';
import 'package:lifequest/phone.dart';
import 'package:lifequest/vector.dart';
import 'package:lifequest/style.dart';

const _scope = 'offline:__offline_v7__';

Future<SharedPreferences> open(
  WidgetTester t, {
  Size size = const Size(393, 851),
  Map<String, Object> initial = const {},
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues(initial);
  final prefs = await SharedPreferences.getInstance();
  await t.pumpWidget(LifeQuest(prefs, local: true));
  await t.pumpAndSettle();
  return prefs;
}

Future<void> tap(WidgetTester t, Finder f, {bool busy = false}) async {
  await t.ensureVisible(f.first);
  await t.pumpAndSettleIfIdle(busy);
  await t.tap(f.first);
  await t.pumpAndSettleIfIdle(busy);
}

extension _Pump on WidgetTester {
  Future<void> pumpAndSettleIfIdle(bool busy) async {
    if (!busy) {
      await pumpAndSettle();
      return;
    }
    await pump();
    await pump(const Duration(milliseconds: 500));
  }
}

Future<void> back(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
}

Future<void> closeApp(WidgetTester t) async {
  await t.pumpWidget(const SizedBox.shrink());
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'La nota se conserva antes de salir, al pausar y al pulsar Atrás sin duplicarse',
    (t) async {
      final prefs = await open(t);
      final cache = QuestCache(prefs, _scope);
      await tap(t, find.byIcon(Icons.edit_note_rounded));
      await tap(t, find.text('Texto'));
      final body = find.byType(TextField).last;
      expect(find.text('Guardar'), findsNothing);
      await t.enterText(body, 'Borrador');
      await t.pump(const Duration(milliseconds: 350));
      expect(Memo.read(cache.read().game.notes.single).body, 'Borrador');
      await t.enterText(body, 'Antes de bloquear');
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pump();
      expect(
        Memo.read(cache.read().game.notes.single).body,
        'Antes de bloquear',
      );
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.enterText(body, 'Texto definitivo');
      await back(t);
      expect(find.byType(MemoPage), findsNothing);
      expect(find.text('Texto definitivo'), findsOneWidget);
      expect(
        Memo.read(cache.read().game.notes.single).body,
        'Texto definitivo',
      );
      await tap(t, find.text('Texto definitivo'));
      await t.enterText(find.byType(TextField).first, 'Prueba');
      await tap(t, find.byTooltip('Fijar'));
      await back(t);
      final m = Memo.read(cache.read().game.notes.single);
      expect(m.pinned, isTrue);
      expect(m.title, 'Prueba');
      await tap(t, find.text('Texto'));
      await back(t);
      expect(cache.read().game.notes, hasLength(1));
      await closeApp(t);
    },
  );
  testWidgets('Un error de escritura mantiene el texto y permite reintentar', (
    t,
  ) async {
    var fail = true;
    String? copy;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => Navigator.push<void>(
              c,
              MaterialPageRoute<void>(
                builder: (_) => MemoPage(
                  kind: NoteKind.text,
                  onSave: (s) async {
                    if (fail) throw StateError('Disco');
                    copy = s;
                  },
                ),
              ),
            ),
            child: const Text('Abrir'),
          ),
        ),
      ),
    );
    await tap(t, find.text('Abrir'));
    await t.enterText(find.byType(TextField).last, 'Apuntes');
    await t.pump(const Duration(milliseconds: 350));
    await back(t);
    expect(find.text('Apuntes'), findsOneWidget);
    expect(find.text('Toca para reintentar'), findsOneWidget);
    fail = false;
    await back(t);
    expect(Memo.read(copy!).body, 'Apuntes');
    expect(find.text('Abrir'), findsOneWidget);
    await closeApp(t);
  });
  testWidgets(
    'Atrás espera una escritura en curso y conserva el último carácter',
    (t) async {
      final gate = Completer<void>();
      final saved = <String?>[];
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () => Navigator.push<void>(
                c,
                MaterialPageRoute<void>(
                  builder: (_) => MemoPage(
                    kind: NoteKind.text,
                    onSave: (s) async {
                      await gate.future;
                      saved.add(s);
                    },
                  ),
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      );
      await tap(t, find.text('Abrir'));
      await t.enterText(find.byType(TextField).last, 'Not');
      await t.pump(const Duration(milliseconds: 350));
      await t.enterText(find.byType(TextField).last, 'Nota');
      await t.binding.handlePopRoute();
      await t.pump();
      expect(find.byType(MemoPage), findsOneWidget);
      gate.complete();
      await t.pumpAndSettle();
      expect(Memo.read(saved.last!).body, 'Nota');
      expect(find.text('Abrir'), findsOneWidget);
      await closeApp(t);
    },
  );
  testWidgets(
    'Secuencia de años del Pixel y navegación Agenda → Notas → Atrás',
    (t) async {
      await open(t);
      await tap(t, find.byIcon(Icons.calendar_month_outlined));
      for (final y in [
        2024,
        2026,
        2027,
        2024,
        2024,
        2026,
        2026,
        2027,
        2024,
        2026,
      ]) {
        await tap(t, find.byKey(const ValueKey('change-year')));
        await tap(t, find.byKey(ValueKey('year-$y')));
        await tap(t, find.byKey(const ValueKey('month-4')));
        expect(
          t.widget<AgendaPicker>(find.byType(AgendaPicker)).selected.month,
          4,
        );
        expect(
          t.widget<AgendaPicker>(find.byType(AgendaPicker)).selected.year,
          y,
        );
      }
      await tap(t, find.byIcon(Icons.edit_note_rounded));
      await tap(t, find.byIcon(Icons.shield_outlined));
      await back(t);
      expect(find.byType(NotesBoard), findsOneWidget);
      await back(t);
      expect(find.byType(AgendaPicker), findsOneWidget);
      await back(t);
      expect(find.text('Misiones de hoy'), findsOneWidget);
      await closeApp(t);
    },
  );
  test(
    'Todas las fechas de 1900 a 2200 conservan el año y ajustan el fin de mes',
    () {
      for (int y = 1900; y <= 2200; y++) {
        for (int m = 1; m <= 12; m++) {
          final moved = calendarMove(DateTime(2024, 1, 31), y, m);
          expect(moved, DateTime(y, m + 1, 0));
        }
      }
      expect(
        calendarMove(DateTime(2024, 2, 29), 2026, 2),
        DateTime(2026, 2, 28),
      );
      expect(
        calendarMove(DateTime(2026, 12, 31), 2026, 13),
        DateTime(2027, 1, 31),
      );
    },
  );

  testWidgets('Sistema, claro y oscuro conservan la selección al reiniciar', (
    t,
  ) async {
    final prefs = await open(t);
    Brightness mode() =>
        Theme.of(t.element(find.byType(Scaffold).first)).brightness;
    expect(mode(), Brightness.light);
    await tap(t, find.byIcon(Icons.person_outline_rounded));
    await tap(t, find.byTooltip('Ajustes'));
    await tap(t, find.text('Interfaz'));
    await tap(t, find.byKey(const ValueKey('theme-dark')));
    expect(mode(), Brightness.dark);
    await closeApp(t);
    await t.pumpWidget(LifeQuest(prefs, local: true));
    await t.pumpAndSettle();
    expect(mode(), Brightness.dark);
    await tap(t, find.byIcon(Icons.person_outline_rounded));
    await tap(t, find.byTooltip('Ajustes'));
    await tap(t, find.text('Interfaz'));
    await tap(t, find.byKey(const ValueKey('theme-light')));
    expect(mode(), Brightness.light);
    await tap(t, find.byKey(const ValueKey('theme-system')));
    final platform = t.binding.platformDispatcher;
    platform.platformBrightnessTestValue = Brightness.dark;
    addTearDown(platform.clearPlatformBrightnessTestValue);
    await t.pumpAndSettle();
    expect(mode(), Brightness.dark);
    await closeApp(t);
  });

  for (final size in const [Size(851, 393), Size(640, 320), Size(915, 412)]) {
    testWidgets('Horizontal con recorte, giro y teclado $size', (t) async {
      await open(t, size: size);
      t.view.padding = const FakeViewPadding(left: 32, top: 16, bottom: 15);
      addTearDown(t.view.resetPadding);
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      for (final icon in [
        Icons.calendar_month_outlined,
        Icons.shield_outlined,
        Icons.person_outline_rounded,
        Icons.edit_note_rounded,
      ]) {
        await tap(t, find.byIcon(icon));
        expect(t.takeException(), isNull);
      }
      await tap(t, find.text('Texto'));
      t.view.viewInsets = const FakeViewPadding(bottom: 202);
      await t.enterText(find.byType(TextField).last, 'Con el teclado abierto');
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      t.view.resetViewInsets();
      t.view.resetPadding();
      t.view.physicalSize = Size(size.height, size.width);
      await t.pumpAndSettle();
      await back(t);
      expect(find.text('Con el teclado abierto'), findsOneWidget);
      await back(t);
      expect(find.text('Perfil local'), findsWidgets);
      await closeApp(t);
    });
  }
  testWidgets('Tarea en horizontal con el teclado abierto', (t) async {
    await open(t, size: const Size(640, 320));
    addTearDown(t.view.resetViewInsets);
    await tap(t, find.text('Nueva tarea'));
    t.view.viewInsets = const FakeViewPadding(bottom: 202);
    await t.enterText(find.byType(TextField).first, 'Ir al mercado');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(t.getSize(find.byType(TextField).first).height, greaterThan(40));
    final create = find.descendant(
      of: find.byType(QuestEditor),
      matching: find.text('Crear tarea'),
    );
    await Scrollable.ensureVisible(t.element(create), alignment: 0.5);
    await t.pumpAndSettle();
    expect(create.hitTestable(), findsOneWidget);
    await t.tap(create);
    await t.pumpAndSettle();
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.text('Ir al mercado'), findsWidgets);
    await closeApp(t);
  });
  test('Nueve siluetas de rango distintas incluso sin el color', () {
    final art = <String>{};
    for (final rank in ranks.asMap().keys) {
      final svg = shieldSvg(rank, 'T01', '2026');
      art.add(svg.replaceAll(RegExp('#[0-9a-fA-F]{6}'), '#000000'));
    }
    expect(art.length, ranks.length);
  });
  test('Eventos de varios días y finales exclusivos UTC y locales', () {
    for (final all in [true, false]) {
      final date = all ? DateTime.utc : DateTime.new;
      final e = {
        'start': date(2026, 3, 28, all ? 0 : 22).millisecondsSinceEpoch,
        'end': date(2026, 3, 30).millisecondsSinceEpoch,
        'all': all,
      };
      expect(eventOn(e, DateTime(2026, 3, 27)), false);
      expect(eventOn(e, DateTime(2026, 3, 28)), true);
      expect(eventOn(e, DateTime(2026, 3, 29)), true);
      expect(eventOn(e, DateTime(2026, 3, 30)), false);
    }
  });
  testWidgets(
    'Después de añadir una cuenta se puede elegir su calendario y ver el próximo evento tras girar',
    (t) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const watcher = MethodChannel('es.alesis.lifequest/phone/calendar');
      var added = false;
      final tomorrow = DateTime.now().copyWith(day: DateTime.now().day + 1);
      messenger.setMockMethodCallHandler(watcher, (c) async => null);
      messenger.setMockMethodCallHandler(phone, (c) async {
        switch (c.method) {
          case 'permission':
            return true;
          case 'calendars':
            return [
              if (added)
                {
                  'id': 9,
                  'label': 'Familia',
                  'account': 'test@example.invalid',
                  'write': false,
                  'available': true,
                },
            ];
          case 'addGoogleAccount':
            added = true;
            return true;
          case 'day':
            return [
              {
                ...asEvent(
                  Quest(
                    id: 'z',
                    title: 'Visita al museo',
                    start: dayKey(tomorrow),
                  ),
                ),
                'id': 44,
              },
            ];
        }
        throw StateError(c.method);
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(watcher, null);
        messenger.setMockMethodCallHandler(phone, null);
      });
      await open(t);
      await tap(t, find.byIcon(Icons.calendar_month_outlined));
      await tap(t, find.text('Conectar calendario'), busy: true);
      expect(find.textContaining('No hay cuentas de Google'), findsOneWidget);
      await tap(t, find.text('Añadir cuenta de Google'), busy: true);
      expect(added, isTrue);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettleIfIdle(true);
      await tap(t, find.text('Familia'), busy: true);
      await tap(t, find.text('Aplicar selección'), busy: true);
      await t.pumpAndSettle();
      expect(find.text('Sin eventos para este día.'), findsOneWidget);
      expect(find.textContaining('Próximo evento'), findsOneWidget);
      t.view.physicalSize = const Size(851, 393);
      await t.pumpAndSettle();
      await tap(t, find.text('Visita al museo'));
      expect(
        dayKey(t.widget<AgendaPicker>(find.byType(AgendaPicker)).selected),
        dayKey(tomorrow),
      );
      expect(find.byTooltip('Copiar como tarea'), findsOneWidget);
      expect(find.text('Vincular una tarea'), findsNothing);
      await closeApp(t);
    },
  );
  testWidgets(
    'Migra una cuenta, agrega otra, combina eventos, soporta un fallo y separa los vínculos',
    (t) async {
      const watcher = MethodChannel('es.alesis.lifequest/phone/calendar');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final options = [
        {
          'id': 5,
          'label': 'Oficina',
          'account': 'trabajo@example.invalid',
          'write': true,
        },
        {
          'id': 6,
          'label': 'Personal',
          'account': 'casa@example.invalid',
          'write': true,
        },
        {
          'id': 7,
          'label': 'Desactivado',
          'account': 'casa@example.invalid',
          'write': false,
          'sync': false,
          'available': false,
        },
      ];
      const key = 'google-device-v1-prueba';
      SharedPreferences.setMockInitialValues({key: jsonEncode(options.first)});
      final prefs = await SharedPreferences.getInstance();
      final selected = DateTime(2026, 12, 20);
      final game = Game()
        ..quests.add(
          Quest(id: 'z', title: 'Hacer recado', start: dayKey(selected)),
        );
      final days = <String>{};
      final exports = <int>[];
      bool fail = false;
      messenger.setMockMethodCallHandler(watcher, (c) async => null);
      messenger.setMockMethodCallHandler(phone, (call) async {
        switch (call.method) {
          case 'permission':
          case 'canWrite':
            return true;
          case 'calendars':
            return options;
          case 'day':
            final id = call.arguments['calendar'];
            if (fail && id == 5) throw PlatformException(code: 'operation');
            expect(
              call.arguments['utcEnd'] - call.arguments['utc'],
              greaterThan(30 * 86400000),
            );
            Map event(String name, String date, String time, int id) => {
              ...asEvent(Quest(id: 'q', title: name, start: date, time: time)),
              'id': id,
            };
            return [
              if (id == 5)
                event('Reunión', '2026-12-20', '15:00', 9)
              else
                event('Piscina', '2026-12-20', '10:00', 9),
              event('Mañana', '2026-12-21', '', 12),
            ];
          case 'writeEvent':
            exports.add(call.arguments['calendar']);
            return 42;
          case 'event':
            return {...asEvent(game.quests.first), 'id': 42};
        }
        throw StateError(call.method);
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(phone, null);
        messenger.setMockMethodCallHandler(watcher, null);
      });
      Future<void> mount() async {
        await t.pumpWidget(
          MaterialApp(
            theme: lifeTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: DeviceCalendar(
                  day: selected,
                  game: game,
                  prefs: prefs,
                  scope: 'prueba',
                  revision: 0,
                  changed: (fn) => fn(),
                  onDays: (d) => days
                    ..clear()
                    ..addAll(d),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      await mount();
      expect(find.text('Reunión'), findsOneWidget);
      await tap(t, find.text('Gestionar cuentas'), busy: true);
      await tap(t, find.text('Personal'), busy: true);
      await tap(t, find.text('Aplicar selección'), busy: true);
      await t.pumpAndSettle();
      expect(find.text('2 calendarios · 2 cuentas'), findsOneWidget);
      expect(find.text('Piscina'), findsOneWidget);
      expect(
        t.getTopLeft(find.text('Piscina')).dy,
        lessThan(t.getTopLeft(find.text('Reunión')).dy),
      );
      expect(days, {'2026-12-20', '2026-12-21'});
      await tap(t, find.byTooltip('Copiar como tarea').first);
      expect(find.byTooltip('Copiar como tarea'), findsOneWidget);
      expect(game.quests.last.title, 'Piscina');
      await tap(t, find.text('Vincular una tarea'), busy: true);
      await tap(t, find.text('Hacer recado'), busy: true);
      await tap(t, find.text('Personal'), busy: true);
      await t.pumpAndSettle();
      expect(exports, [6]);
      await closeApp(t);
      fail = true;
      await mount();
      expect(find.text('Piscina'), findsOneWidget);
      expect(find.textContaining('No disponible'), findsOneWidget);
      expect(find.text('Reunión'), findsNothing);
      expect(jsonDecode(prefs.getString(key)!), hasLength(2));
      await closeApp(t);
    },
  );
}
