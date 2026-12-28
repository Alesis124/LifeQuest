import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lifequest/main.dart';
import 'package:lifequest/identity.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/friends.dart';
import 'package:lifequest/note_data.dart';
import 'package:lifequest/integrations.dart';
import 'package:lifequest/progress.dart';
import 'package:lifequest/reminders.dart';
import 'package:lifequest/style.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'update091_test.dart' show open, tap, back, closeApp;
import 'update092_test.dart' show mockPhone, profile, settings, scope;

void main() {
  setUpAll(tzdata.initializeTimeZones);
  setUp(() {
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const widgets = MethodChannel('home_widget');
    const events = MethodChannel('home_widget/updates');
    m.setMockMethodCallHandler(
      widgets,
      (c) async => c.method == 'initiallyLaunchedFromHomeWidget' ? null : true,
    );
    m.setMockMethodCallHandler(events, (c) async => null);
    addTearDown(() {
      m.setMockMethodCallHandler(widgets, null);
      m.setMockMethodCallHandler(events, null);
    });
  });
  test(
    'Doce caracteres estables, con letras y cifras, en 3000 tarjetas distintas',
    () {
      final codes = <String>{};
      for (var i = 0; i < 3000; i++) {
        final c = friendCode('friend$i');
        expect(c, matches(RegExp(r'^(?=.*[A-Z])(?=.*[0-9])[A-Z0-9]{12}$')));
        expect(cleanCode(codeLabel(c).toLowerCase()), friendCode('friend$i'));
        expect(codeValid(c), isTrue);
        codes.add(c);
      }
      expect(codes, hasLength(3000));
      expect(codeValid('ABCD12'), isFalse);
      expect(codeValid('LQ2.original'), isFalse);
    },
  );
  test(
    'Las 60 próximas alarmas están ordenadas incluso con más de 60 en un día',
    () {
      final now = tz.TZDateTime(
        tz.getLocation('Europe/Madrid'),
        2026,
        12,
        20,
        7,
        30,
      );
      final g = Game();
      for (var i = 89; i >= 0; i--) {
        g.quests.add(
          Quest(
            id: '$i',
            title: 'Entrada $i',
            start: dayKey(now),
            time: '${8 + i ~/ 60}:${(i % 60).toString().padLeft(2, '0')}',
          ),
        );
      }
      final plan = reminderPlan(g, now);
      expect(plan, hasLength(60));
      expect(plan.first.body, 'Entrada 0');
      expect(plan.last.body, 'Entrada 59');
      expect(
        plan.map((n) => n.when.millisecondsSinceEpoch),
        orderedEquals(
          plan.map((a) => a.when.millisecondsSinceEpoch).toList()..sort(),
        ),
      );
    },
  );
  test('Salta tareas acabadas, oculta la medicación, programa más de 7 días y respeta el cambio de hora', () {
    final loc = tz.getLocation('Europe/Madrid');
    final now = tz.TZDateTime(loc, 2026, 3, 23, 10, 30);
    final g = Game()
      ..quests.addAll([
        Quest(
          id: '1',
          title: 'Privado',
          start: dayKey(now),
          frequency: 'repeat',
          time: '09:45',
          medication: true,
        ),
        Quest(id: '2', title: 'terminada', start: dayKey(now), time: '12:00'),
        Quest(id: '3', title: 'sin hora', start: dayKey(now)),
      ]);
    g.toggle(g.quests[1], now);
    final plan = reminderPlan(g, now, review: false);
    expect(plan, hasLength(60));
    expect(plan.first.when.day, 24);
    expect(
      plan.first.when.timeZoneOffset,
      isNot(plan.last.when.timeZoneOffset),
    );
    for (final a in plan) {
      expect(a.body, 'Tienes un registro personal pendiente.');
      expect(a.when.hour, 9);
      expect(a.when.minute, 45);
    }
    expect(reminderPlan(g, now).first.when.hour, 22);
  });
  test('El widget oculta títulos por defecto y nunca envía cuerpo, audio ni medicación', () {
    final day = DateTime(2026, 12, 20);
    final game = Game()
      ..quests.addAll([
        Quest(id: 'a', title: 'Secreto', medication: true, start: dayKey(day)),
        Quest(id: 'b', title: 'Comprar pan', start: dayKey(day)),
      ]);
    game.notes.addAll([
      (Memo()
            ..title = 'Prioridad'
            ..pinned = true
            ..body = 'Contenido privado')
          .encode(),
      (Memo()
            ..title = 'Otra'
            ..voice = 'fichero privado')
          .encode(),
    ]);
    final small = QuestWidget.snapshot(game, day);
    expect(small['days'][dayKey(day)]['pending'], 2);
    expect(small['days']['2026-12-21']['pending'], 0);
    expect(small['notes'], '');
    expect(jsonEncode(small), isNot(contains('Comprar pan')));
    final rich = QuestWidget.snapshot(game, day, titles: true, notes: true);
    expect(rich['notes'], 'Prioridad\nOtra');
    expect(jsonEncode(rich), contains('Comprar pan'));
    expect(jsonEncode(rich), isNot(contains('privado')));
    expect(jsonEncode(rich), isNot(contains('Secreto')));
  });
  testWidgets(
    'Ajustes busca sin acentos y conserva color y cristal entre sesiones',
    (t) async {
      final prefs = await open(t);
      await settings(t);
      await t.enterText(find.byType(TextField).first, 'notifica');
      await t.pumpAndSettle();
      expect(find.text('Notificaciones'), findsOneWidget);
      expect(find.text('Editar perfil'), findsNothing);
      await tap(t, find.byTooltip('Borrar búsqueda'));
      await tap(t, find.text('Interfaz'));
      await tap(t, find.byTooltip('Turquesa'));
      await tap(t, find.text('Efecto cristal'));
      await tap(t, find.text('Diseño compacto'));
      await tap(t, find.text('Solo la etiqueta activa'));
      expect(prefs.getInt('look-tone'), 2);
      await closeApp(t);
      await t.pumpWidget(LifeQuest(prefs, local: true));
      await t.pumpAndSettle();
      final p = t.element(find.byType(Scaffold).first).lq;
      expect([p.tone, p.glass, p.compact, p.shortNav], [2, true, true, true]);
      await closeApp(t);
    },
  );
  testWidgets(
    'La tarjeta y la imagen se identifican con el usuario, sin nombre ni correo',
    (t) async {
      String? data;
      mockPhone((c) async {
        if (c.method == 'signCard') {
          data = c.arguments as String;
          return 'LQ2.mockkey.card.sig';
        }
        return null;
      });
      final prefs = await open(t);
      await settings(t);
      await tap(t, find.text('Editar perfil'));
      await t.enterText(find.byType(TextField).first, 'Dato Personal');
      await t.enterText(find.byType(TextField).at(1), 'mal escrito');
      await tap(t, find.text('Guardar perfil'));
      expect(find.textContaining('Usa entre 3 y 32'), findsOneWidget);
      await t.enterText(find.byType(TextField).at(1), 'mercurio_3');
      await t.enterText(find.byType(TextField).last, 'ejemplo@example.invalid');
      await tap(t, find.text('Guardar perfil'));
      expect(person(true, prefs).handle, 'mercurio_3');
      await back(t);
      await tap(t, find.text('Compartir progreso'));
      expect(find.text('@mercurio_3'), findsOneWidget);
      expect(find.text('Dato Personal'), findsNothing);
      expect(find.textContaining('example.invalid'), findsNothing);
      await tap(t, find.text('Incluir foto de perfil'));
      expect(find.text('M'), findsOneWidget);
      await back(t);
      await tap(t, find.byKey(const ValueKey('friends-entry')));
      await tap(t, find.text('Mi tarjeta'));
      expect(jsonDecode(data!)['name'], '@mercurio_3');
      expect(data, isNot(contains('Dato Personal')));
      expect(find.byTooltip('Copiar código'), findsOneWidget);
      expect(find.text('Compartir QR'), findsOneWidget);
      await back(t);
      await closeApp(t);
    },
  );
  testWidgets(
    'Solo acepta por Wi-Fi la tarjeta de la identidad buscada y exige confirmación',
    (t) async {
      var alias = 'otra';
      String? asked;
      mockPhone((c) async {
        if (c.method == 'findFriend') {
          asked = c.arguments as String;
          return 'LQ2.demo.data.sig';
        }
        if (c.method == 'readCard')
          return {
            'id': alias,
            'data': localCardData(
              '@lucero',
              Progress(400),
              Progress(100, pass: true),
              DateTime.now(),
            ),
          };
        return null;
      });
      final prefs = await open(t);
      await profile(t);
      await tap(t, find.byKey(const ValueKey('friends-entry')));
      Future<void> put() async {
        await tap(t, find.byTooltip('Añadir amigo'));
        await t.enterText(
          find.byType(TextField).last,
          codeLabel(friendCode('correcta')).toLowerCase(),
        );
        await tap(t, find.text('Revisar tarjeta'), busy: true);
      }

      await put();
      await t.pumpAndSettle();
      expect(asked, friendCode('correcta'));
      expect(find.text('Añadir'), findsNothing);
      expect(prefs.getStringList(friendsKey), isNull);
      alias = 'correcta';
      await put();
      expect(prefs.getStringList(friendsKey), isNull);
      await tap(t, find.text('Añadir'), busy: true);
      await t.pumpAndSettle();
      expect(prefs.getStringList(friendsKey), hasLength(1));
      await closeApp(t);
    },
  );
  testWidgets(
    'La preferencia de Google se elige y se retira sin modificar el contacto ni las citas',
    (t) async {
      mockPhone(
        (call) async =>
            call.method == 'chooseGoogle' ? 'agenda@example.invalid' : null,
      );
      final prefs = await open(
        t,
        initial: {'lifequest-events-v1-$scope': '[]'},
      );
      await settings(t);
      await tap(t, find.text('Vincular con Google'));
      await tap(t, find.text('Elegir cuenta'));
      expect(prefs.getString(localGoogleKey), 'agenda@example.invalid');
      expect(person(true, prefs).email, '');
      await tap(t, find.text('Cuenta de Google'));
      await tap(t, find.text('Desvincular'));
      expect(prefs.getString(localGoogleKey), isNull);
      expect(prefs.getString('lifequest-events-v1-$scope'), '[]');
      await closeApp(t);
    },
  );
  testWidgets(
    'Salir persiste al reiniciar, oculta el perfil y conserva sus datos',
    (t) async {
      final prefs = await open(
        t,
        initial: {
          localProfileKey: jsonEncode({'name': 'Sol', 'handle': 'sol_1'}),
        },
      );
      await settings(t);
      await tap(t, find.text('Cerrar sesión'));
      await tap(t, find.widgetWithText(FilledButton, 'Cerrar sesión'));
      expect(find.text('Sesión cerrada'), findsOneWidget);
      expect(prefs.getBool(localOutKey), true);
      await closeApp(t);
      await t.pumpWidget(LifeQuest(prefs, local: true));
      await t.pumpAndSettle();
      await tap(t, find.text('Abrir perfil local'));
      await profile(t);
      expect(find.text('@sol_1'), findsOneWidget);
      await closeApp(t);
    },
  );
  testWidgets('Las guías de usuario tienen capturas locales con zoom', (
    t,
  ) async {
    await open(t);
    await settings(t);
    await tap(t, find.byTooltip('Ayuda'));
    await tap(t, find.text('Organiza tu día'));
    await tap(t, find.text('Ampliar captura'));
    expect(find.byType(InteractiveViewer), findsOneWidget);
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final help = manifest.listAssets().where(
      (n) => n.startsWith('assets/help/'),
    );
    expect(help, hasLength(17));
    expect(help, contains('assets/help/accesibilidad.png'));
    await closeApp(t);
  });
  testWidgets(
    'Android recibe la petición de anclaje por clase y respeta los títulos opcionales',
    (t) async {
      final calls = <MethodCall>[];
      const channel = MethodChannel('home_widget');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (c) async {
        calls.add(c);
        if (c.method == 'initiallyLaunchedFromHomeWidget')
          throw MissingPluginException();
        return true;
      });
      const updates = MethodChannel('home_widget/updates');
      messenger.setMockMethodCallHandler(updates, (c) async => null);
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        messenger.setMockMethodCallHandler(updates, null);
      });
      final prefs = await open(t);
      await settings(t);
      await tap(t, find.text('Widgets'));
      await tap(t, find.text('Mostrar títulos de notas'));
      expect(prefs.getBool('widget-notes-$scope'), isTrue);
      await tap(t, find.byTooltip('Añadir Notas'));
      final call = calls.firstWhere((c) => c.method == 'requestPinWidget');
      expect(
        call.arguments['qualifiedAndroidName'],
        'es.alesis.lifequest.NotesWidgetProvider',
      );
      await closeApp(t);
    },
  );
  testWidgets(
    'Los recordatorios solo piden permiso al activarse y no envían avisos inmediatos',
    (t) async {
      mockPhone((c) async => c.method == 'timeZone' ? 'Europe/Madrid' : null);
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      Reminders.ready = false;
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (c) async {
        calls.add(c);
        if ([
          'getNotificationChannels',
          'pendingNotificationRequests',
        ].contains(c.method))
          return [];
        return true;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        Reminders.ready = false;
      });
      final prefs = await open(t);
      await settings(t);
      await tap(t, find.text('Notificaciones'));
      expect(
        calls.any((c) => c.method == 'requestNotificationsPermission'),
        isFalse,
      );
      expect(find.text('Enviar aviso de prueba'), findsNothing);
      expect(prefs.getBool('reminders-$scope'), isNot(isTrue));
      await tap(t, find.text('Recordatorios locales'));
      expect(prefs.getBool('reminders-$scope'), isTrue);
      await tap(t, find.text('Nombrar la última tarea'));
      expect(prefs.getBool('review-names-$scope'), isFalse);
      await tap(t, find.text('Hora de revisión'));
      expect(find.byType(TimePickerDialog), findsOneWidget);
      await back(t);
      await tap(t, find.text('Revisión de las 22:30'));
      expect(prefs.getBool('review-$scope'), isFalse);
      await tap(t, find.text('Recordatorios locales'));
      expect(prefs.getBool('reminders-$scope'), isFalse);
      expect(
        calls.where((c) => c.method == 'requestNotificationsPermission'),
        hasLength(1),
      );
      expect(calls.any((c) => c.method == 'show'), isFalse);
      await closeApp(t);
    },
  );
  testWidgets('Programar, reprogramar y desactivar no borra avisos ajenos', (
    t,
  ) async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    Reminders.ready = false;
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final planned = <int, Map>{
      100: {'id': 100, 'title': 'Antiguo', 'body': 'Revisión'},
      900: {'id': 900, 'title': 'Otro', 'body': 'Otro'},
    };
    final modes = <String>[];
    var schedules = 0, exact = true;
    m.setMockMethodCallHandler(channel, (c) async {
      if (c.method == 'pendingNotificationRequests')
        return planned.values.toList();
      if (c.method == 'getNotificationChannels') return [];
      if (c.method == 'canScheduleExactNotifications') return exact;
      if (c.method == 'cancel') {
        planned.remove(c.arguments['id']);
        return null;
      }
      if (c.method == 'zonedSchedule') {
        final x = c.arguments as Map;
        schedules++;
        modes.add(x['platformSpecifics']['scheduleMode'].toString());
        planned[x['id']] = {
          'id': x['id'],
          'title': x['title'],
          'body': x['body'],
          'payload': x['payload'],
        };
        return null;
      }
      return true;
    });
    mockPhone((c) async => c.method == 'timeZone' ? 'Europe/Madrid' : null);
    addTearDown(() {
      Reminders.ready = false;
      m.setMockMethodCallHandler(channel, null);
    });
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final g = Game()
      ..quests.add(
        Quest(
          id: 'test',
          title: 'Clase',
          time: '13:10',
          start: dayKey(tomorrow),
        ),
      );
    await Reminders.refresh(g, enabled: true, review: false);
    expect(planned.keys, unorderedEquals([1, 900]));
    expect(planned[1]!['body'], 'Clase');
    await Reminders.refresh(g, enabled: true, review: false);
    expect(schedules, 1);
    exact = false;
    await Reminders.refresh(g, enabled: true, review: false);
    expect(schedules, 2);
    expect(modes.first, isNot(modes.last));
    g.quests.first.title = 'Clase modificada';
    await Reminders.refresh(g, enabled: true, review: false);
    expect(planned[1]!['body'], 'Clase modificada');
    await Reminders.refresh(g, enabled: true);
    expect(planned.keys, unorderedEquals([1, 2, 900]));
    expect(planned[2]!['body'], contains('«Clase modificada»'));
    await Reminders.refresh(g, enabled: true, showTitle: false);
    expect(planned[2]!['body'], isNot(contains('Clase modificada')));
    g.toggle(g.quests.first, tomorrow);
    await Reminders.refresh(g, enabled: true);
    expect(planned.keys, [900]);
    g.toggle(g.quests.first, tomorrow);
    await Reminders.refresh(g, enabled: true);
    expect(planned.keys, unorderedEquals([1, 2, 900]));
    await Reminders.refresh(g, enabled: false);
    expect(planned.keys, [900]);
  });
}
