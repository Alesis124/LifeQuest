import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lifequest/main.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/identity.dart';
import 'package:lifequest/friends.dart';
import 'package:lifequest/progress.dart';
import 'package:lifequest/phone.dart';
import 'package:lifequest/event_editor.dart';
import 'package:lifequest/device_calendar.dart';
import 'package:lifequest/agenda_picker.dart';
import 'update091_test.dart' show open, tap, back, closeApp;

const scope = 'offline:__offline_v7__';

void mockPhone(Future<dynamic> Function(MethodCall) handler) {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const observer = MethodChannel('es.alesis.lifequest/phone/calendar');
  m.setMockMethodCallHandler(phone, handler);
  m.setMockMethodCallHandler(observer, (c) async => null);
  addTearDown(() {
    m.setMockMethodCallHandler(phone, null);
    m.setMockMethodCallHandler(observer, null);
  });
}

Future<void> profile(WidgetTester t) async =>
    tap(t, find.byIcon(Icons.person_outline_rounded));
Future<void> settings(WidgetTester t) async {
  await profile(t);
  await tap(t, find.byTooltip('Ajustes'));
}

void main() {
  test('Los dos niveles conservan los XP en todos los umbrales', () {
    for (final seasonal in [true, false]) {
      var xp = 0;
      for (var i = 1; i <= 2000; i++) {
        final p = Progress(xp, pass: seasonal);
        final cost = 200 + (i - 1) * (seasonal ? 1 : 5);
        expect([p.level, p.earned, p.needed, p.left], [i, 0, cost, cost]);
        expect(Progress(xp + cost - 1, pass: seasonal).left, 1);
        xp += cost;
      }
    }
    expect(Progress(401).level, 2);
    expect(Progress(401, pass: true).level, 3);
    expect(Progress(405).level, 3);
    expect(
      Season.at(DateTime(2026, 12, 1)).id,
      isNot(Season.at(DateTime(2026, 11, 30)).id),
    );
  });
  testWidgets('Perfil, engranaje, búsqueda sin tildes y manual sin conexión', (
    t,
  ) async {
    await open(t);
    await profile(t);
    expect(find.text('Nivel total 1'), findsOneWidget);
    expect(find.text('Nivel de pase 1'), findsNothing);
    expect(find.text('Amigos'), findsOneWidget);
    expect(find.text('Amigos · 0'), findsNothing);
    expect(find.byKey(const ValueKey('friends-entry')), findsOneWidget);
    expect(find.text('Añadir amigo'), findsNothing);
    expect(find.text('Apariencia'), findsNothing);
    expect(find.text('Recordatorios locales'), findsNothing);
    await tap(t, find.byTooltip('Ajustes'));
    await tap(t, find.text('Manual de usuario'));
    final search = find.byType(TextField).first;
    await t.enterText(search, 'camara galeria');
    await t.pumpAndSettle();
    expect(find.text('1 resultado'), findsOneWidget);
    await tap(t, find.text('Fotos, galería y audio'));
    expect(find.textContaining('selector del sistema'), findsOneWidget);
    await t.enterText(search, 'zxwuoinexistente');
    await t.pumpAndSettle();
    expect(find.text('0 resultados'), findsOneWidget);
    await tap(t, find.byTooltip('Limpiar búsqueda'));
    expect(
      find.textContaining('guías disponibles sin conexión'),
      findsOneWidget,
    );
    await back(t);
    await back(t);
    expect(find.byTooltip('Ajustes'), findsOneWidget);
    await closeApp(t);
  });
  testWidgets(
    'El perfil conserva su nombre y contacto y no comparte el correo',
    (t) async {
      final prefs = await open(t);
      await settings(t);
      await tap(t, find.text('Editar perfil'));
      await t.enterText(find.byType(TextField).first, 'Ada');
      await t.enterText(find.byType(TextField).last, 'incompleto');
      await tap(t, find.text('Guardar perfil'));
      expect(find.text('Revisa el correo electrónico.'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, 'ada@example.invalid');
      await tap(t, find.text('Guardar perfil'));
      await back(t);
      expect(find.text('Ada'), findsOneWidget);
      expect(person(true, prefs).email, 'ada@example.invalid');
      await closeApp(t);
      await t.pumpWidget(LifeQuest(prefs, local: true));
      await t.pumpAndSettle();
      await profile(t);
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('ada@example.invalid'), findsNothing);
      final data =
          jsonDecode(
                localCardData(
                  person(true, prefs).name,
                  Progress(1100),
                  Progress(200, pass: true),
                  DateTime.now(),
                ),
              )
              as Map;
      expect(
        data.keys,
        unorderedEquals(['name', 'season', 'at', 'total', 'pass']),
      );
      expect(data['pass'], 2);
      await closeApp(t);
    },
  );
  testWidgets(
    'Solo la cámara pide permiso y cancelar la galería conserva el perfil',
    (t) async {
      final requested = <String>[];
      mockPhone((c) async {
        if (c.method == 'permission') requested.add(c.arguments);
        return false;
      });
      await open(t);
      await settings(t);
      await tap(t, find.text('Editar perfil'));
      await tap(t, find.text('Cambiar foto'), busy: true);
      expect(requested, isEmpty);
      await tap(t, find.text('Elegir de la galería'), busy: true);
      expect(find.text('Abrir galería'), findsOneWidget);
      await tap(t, find.text('Cancelar'), busy: true);
      await t.pumpAndSettle();
      expect(requested, isEmpty);
      await tap(t, find.text('Cambiar foto'), busy: true);
      await tap(t, find.text('Hacer una foto'), busy: true);
      await t.pumpAndSettle();
      expect(requested, ['camera']);
      expect(find.textContaining('La cámara está desactivada'), findsOneWidget);
      await closeApp(t);
    },
  );
  testWidgets('Bloqueo de arranque, contraseña incorrecta y acceso', (t) async {
    mockPhone(
      (c) async =>
          c.method == 'hasLock' ||
          (c.method == 'unlock' && c.arguments == 'ejemplo123'),
    );
    await t.pumpWidget(
      const MaterialApp(home: StartupLock(child: Text('Dentro'))),
    );
    await t.pumpAndSettle();
    expect(find.text('Dentro'), findsNothing);
    await t.enterText(find.byType(TextField), 'ejemplo456');
    await tap(t, find.text('Desbloquear'));
    expect(find.text('Contraseña incorrecta.'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'ejemplo123');
    await tap(t, find.text('Desbloquear'));
    expect(find.text('Dentro'), findsOneWidget);
    await closeApp(t);
  });
  testWidgets(
    'Una tarjeta requiere confirmación, se actualiza sin duplicar y se puede quitar',
    (t) async {
      final now = DateTime.now();
      mockPhone((c) async {
        if (c.method != 'readCard') return false;
        final second = c.arguments == 'LQ2.nueva';
        return {
          'id': 'id-amiga',
          'data': localCardData(
            'Nuria',
            Progress(second ? 405 : 200),
            Progress(200, pass: true),
            second ? now : now.subtract(const Duration(minutes: 10)),
          ),
        };
      });
      final prefs = await open(t);
      await profile(t);
      await tap(t, find.byKey(const ValueKey('friends-entry')));
      Future<void> put(String code) async {
        await tap(t, find.byTooltip('Añadir amigo'));
        await t.enterText(find.byType(TextField).last, code);
        await tap(t, find.text('Revisar tarjeta'), busy: true);
      }

      await put('LQ2.original');
      expect(prefs.getStringList(friendsKey), isNull);
      await tap(t, find.text('Añadir'), busy: true);
      await t.pumpAndSettle();
      expect(find.text('Nuria'), findsOneWidget);
      await put('LQ2.nueva');
      await tap(t, find.text('Actualizar'), busy: true);
      await t.pumpAndSettle();
      expect(prefs.getStringList(friendsKey), hasLength(1));
      expect(find.textContaining('Nivel total 3 · Pase 2'), findsOneWidget);
      await put('LQ2.original');
      await t.pumpAndSettle();
      expect(find.textContaining('Nivel total 3 · Pase 2'), findsOneWidget);
      await tap(t, find.byTooltip('Quitar amigo'));
      await tap(t, find.text('Quitar'));
      expect(prefs.getStringList(friendsKey), isEmpty);
      await closeApp(t);
    },
  );
  testWidgets('Se puede programar una tarea para mañana en dos toques', (
    t,
  ) async {
    final now = DateTime.now();
    final prefs = await open(t);
    await tap(t, find.byTooltip('Nueva tarea'));
    await t.enterText(find.byType(TextField).last, 'Repasar');
    await tap(t, find.byKey(const ValueKey('task-date-1')));
    expect(find.text('Experiencia'), findsNothing);
    await tap(t, find.text('Crear tarea').last);
    await t.pump(const Duration(seconds: 1));
    expect(
      prefs.getString('lifequest-state-7-$scope'),
      contains(dayKey(DateTime(now.year, now.month, now.day + 1))),
    );
    await closeApp(t);
  });
  test('Los eventos validan horas, título y fin exclusivo del día', () {
    final d = DateTime(2026, 3, 29);
    const a = TimeOfDay(hour: 9, minute: 15), b = TimeOfDay(hour: 9, minute: 0);
    expect(
      () => eventFields(d, a, b, all: false, title: 'Concierto'),
      throwsFormatException,
    );
    expect(
      () => eventFields(d, b, a, all: false, title: '  '),
      throwsFormatException,
    );
    final event = eventFields(d, a, b, all: true, title: 'Concierto');
    expect(event['start'], DateTime.utc(2026, 3, 29).millisecondsSinceEpoch);
    expect(event['end'], DateTime.utc(2026, 3, 30).millisecondsSinceEpoch);
    expect(eventOn(event, d), true);
    expect(eventOn(event, DateTime(2026, 3, 30)), false);
    if (DateTime(2026, 3, 29, 2, 30).hour != 2) {
      expect(
        () => eventFields(
          d,
          const TimeOfDay(hour: 2, minute: 30),
          a,
          all: false,
          title: 'Clase',
        ),
        throwsFormatException,
      );
    }
  });
  testWidgets(
    'Evento local sin permisos, persistencia, edición y eliminación',
    (t) async {
      final calls = <String>[];
      mockPhone((c) async {
        calls.add(c.method);
        return null;
      });
      final prefs = await open(t);
      await tap(t, find.byIcon(Icons.calendar_month_outlined));
      await tap(t, find.text('Nuevo evento'));
      await tap(t, find.text('Guardar en el dispositivo'));
      expect(find.text('Escribe un título.'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'Recital');
      await tap(t, find.text('Todo el día'));
      await tap(t, find.text('Guardar en el dispositivo'));
      expect(find.text('Recital'), findsOneWidget);
      expect(
        t.widget<AgendaPicker>(find.byType(AgendaPicker)).eventDays,
        contains(dayKey(DateTime.now())),
      );
      expect(calls, isNot(contains('permission')));
      await closeApp(t);
      await t.pumpWidget(LifeQuest(prefs, local: true));
      await t.pumpAndSettle();
      await tap(t, find.byIcon(Icons.calendar_month_outlined));
      await tap(t, find.text('Recital'));
      await t.enterText(find.byType(TextField).first, 'Ensayo');
      await tap(t, find.text('Guardar en el dispositivo'));
      await tap(t, find.text('Ensayo'));
      await tap(t, find.byTooltip('Eliminar evento'));
      await tap(t, find.text('Eliminar'));
      expect(find.text('Ensayo'), findsNothing);
      expect(
        jsonDecode(prefs.getString('lifequest-events-v1-$scope')!),
        isEmpty,
      );
      await closeApp(t);
    },
  );
  testWidgets(
    'Google Calendar solo escribe en el destino elegido y permite corregir un permiso denegado',
    (t) async {
      const options = [
        {
          'id': 1,
          'label': 'Laboral',
          'account': 'a@a.es',
          'write': true,
          'available': true,
        },
        {
          'id': 2,
          'label': 'Familia',
          'account': 'b@b.es',
          'write': true,
          'available': true,
        },
        {
          'id': 3,
          'label': 'Informativo',
          'account': 'c@c.es',
          'write': false,
          'available': true,
        },
      ];
      bool allowed = false;
      int? opened;
      final writes = <Map>[];
      mockPhone((c) async {
        switch (c.method) {
          case 'openEvent':
            opened = c.arguments['id'];
            return null;
          case 'permission':
            return c.arguments == 'write' && allowed;
          case 'calendars':
            return options;
          case 'day':
            return [
              for (final e in writes)
                if (e['calendar'] == c.arguments['calendar']) {...e, 'id': 54},
            ];
          case 'writeEvent':
            writes.add(c.arguments);
            return 54;
        }
        return null;
      });
      await open(t, initial: {'google-device-v1-$scope': jsonEncode(options)});
      await tap(t, find.byIcon(Icons.calendar_month_outlined));
      await tap(t, find.text('Nuevo evento'));
      await t.enterText(find.byType(TextField).first, 'Concierto de piano');
      await tap(t, find.byKey(const ValueKey('event-calendar')));
      expect(find.textContaining('Informativo'), findsNothing);
      await tap(t, find.textContaining('Familia').last);
      await tap(t, find.text('Añadir a Google Calendar'));
      expect(writes, isEmpty);
      expect(find.text('Concierto de piano'), findsOneWidget);
      allowed = true;
      await tap(t, find.text('Añadir a Google Calendar'));
      expect(writes.single['calendar'], 2);
      expect(writes.single['account'], 'b@b.es');
      expect(writes.single['title'], 'Concierto de piano');
      expect(find.text('Concierto de piano'), findsOneWidget);
      expect(
        t.widget<DeviceCalendar>(find.byType(DeviceCalendar)).game.quests,
        isEmpty,
      );
      await tap(t, find.text('Concierto de piano'));
      expect(opened, 54);
      expect(writes, hasLength(1));
      await closeApp(t);
    },
  );
  testWidgets(
    'Protección local exige confirmación y valida la contraseña al configurarla',
    (t) async {
      Map? request;
      mockPhone((c) async {
        if (c.method == 'hasLock') return false;
        if (c.method == 'setLock') {
          request = c.arguments;
          return true;
        }
        return false;
      });
      await open(t);
      await settings(t);
      await tap(t, find.text('Editar perfil'));
      await tap(t, find.text('Contraseña de apertura'));
      await t.enterText(find.byType(TextField).first, 'ejemplo123');
      await t.enterText(find.byType(TextField).last, 'ejemplo345');
      await tap(t, find.text('Guardar contraseña'));
      expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
      expect(request, isNull);
      await t.enterText(find.byType(TextField).last, 'ejemplo123');
      await tap(t, find.text('Guardar contraseña'));
      expect(request, {'old': '', 'next': 'ejemplo123'});
      expect(find.text('Editar perfil'), findsOneWidget);
      await closeApp(t);
    },
  );
  testWidgets(
    'Ajustes y manual siguen accesibles al girar y con teclado pequeño',
    (t) async {
      await open(t, size: const Size(851, 393));
      await settings(t);
      await tap(t, find.text('Manual de usuario'));
      t.view.viewInsets = const FakeViewPadding(bottom: 155);
      await t.enterText(find.byType(TextField).first, 'copia seguridad');
      await t.pumpAndSettle();
      t.view.viewInsets = FakeViewPadding.zero;
      await t.pumpAndSettle();
      await tap(t, find.text('Copia y restaura tus datos'));
      t.view.physicalSize = const Size(320, 640);
      await t.pumpAndSettle();
      expect(find.textContaining('archivo privado'), findsOneWidget);
      expect(t.takeException(), isNull);
      await closeApp(t);
    },
  );
  testWidgets('Atajo laborable conserva subtareas y opciones avanzadas', (
    t,
  ) async {
    final prefs = await open(t);
    await tap(t, find.byTooltip('Nueva tarea'));
    await t.enterText(find.byType(TextField).last, 'Practicar inglés');
    await tap(t, find.text('Más opciones'));
    await tap(t, find.text('No repetir'));
    await tap(t, find.text('Personalizar días').last);
    await tap(t, find.text('Lunes a viernes'));
    await t.enterText(find.byType(TextField).last, 'Vocabulario\nLectura');
    await tap(t, find.text('Crear tarea').last);
    final state = jsonDecode(
      prefs.getString('lifequest-state-7-$scope')!,
    )['game'];
    final q = state['quests'].single;
    expect(q['weekdays'], [1, 2, 3, 4, 5]);
    expect(q['items'], ['Vocabulario', 'Lectura']);
    await closeApp(t);
  });
}
