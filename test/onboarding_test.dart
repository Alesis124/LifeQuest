import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/account.dart' show WelcomeProfile;
import 'package:lifequest/birthdays.dart';
import 'package:lifequest/calendar_link.dart';
import 'package:lifequest/calendar_memory.dart';
import 'package:lifequest/onboarding.dart';
import 'package:lifequest/phone.dart';
import 'package:lifequest/session.dart';
import 'package:lifequest/style.dart';

import 'session098_test.dart' show MemoryVault, login, reply;
import 'update091_test.dart' show closeApp, tap;

void mockPhone(Future<Object?> Function(MethodCall) handler) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(phone, handler);
  addTearDown(() => messenger.setMockMethodCallHandler(phone, null));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Reconoce de quién es cada cumpleaños', () {
    expect(birthdayName('Cumpleaños de Ana López'), 'Ana López');
    expect(birthdayName('cumple Marcos'), 'Marcos');
    expect(birthdayName('🎂 Cumple de la abuela'), 'la abuela');
    expect(birthdayName('Cumpleaños: Lucía (30)'), 'Lucía');
    expect(birthdayName('Pedro - cumpleaños'), 'Pedro');
    expect(birthdayName("Sam's birthday"), 'Sam');
    expect(birthdayName('Marta', birthdayCalendar: true), 'Marta');
    expect(
      birthdayTitle(birthdayName('Cumple del abuelo')!),
      'Felicitar al abuelo',
    );
    // No son cumpleaños de otra persona.
    expect(birthdayName('Reunión de equipo'), isNull);
    expect(birthdayName('Cumplemes del proyecto'), isNull);
    expect(birthdayName('Mi cumpleaños'), isNull);
    expect(birthdayName('¡Feliz cumpleaños!', birthdayCalendar: true), isNull);
    expect(birthdayName('Cumpleaños'), isNull);
  });

  test('Propone un usuario válido a partir de la cuenta', () {
    expect(suggestUsername('Álvaro Núñez', null), 'AlvaroNunez');
    expect(suggestUsername('', 'ana.perez@example.invalid'), 'anaperez');
    expect(suggestUsername(null, null), 'aventurero');
    expect(suggestUsername('A' * 60, null).length, 24);
  });

  test('Los cumpleaños cercanos se convierten en tareas opcionales', () async {
    const space = 'u1';
    SharedPreferences.setMockInitialValues({
      selectionKey(space): jsonEncode([
        {'id': 4, 'account': 'a@b.es', 'label': 'Personal'},
      ]),
    });
    final prefs = await SharedPreferences.getInstance();
    int day(int d) => DateTime.utc(2026, 12, d).millisecondsSinceEpoch;
    mockPhone((c) async {
      if (c.method == 'calendars') {
        return [
          {'id': 4, 'account': 'a@b.es', 'label': 'Personal'},
        ];
      }
      return [
        {
          'title': 'Cumple de Ana',
          'start': day(28),
          'end': day(29),
          'all': true,
        },
        {
          'title': 'Cumple de Luis',
          'start': day(28),
          'end': day(29),
          'all': false,
        },
        {'title': 'Comida', 'start': day(27), 'end': day(28), 'all': true},
      ];
    });
    final found = await upcomingBirthdays(prefs, space, DateTime(2026, 12, 26));
    expect(found.single.title, 'Felicitar a Ana');
    expect(found.single.start, '2026-12-28');
    expect(found.single.required, isFalse);
    expect(found.single.id, birthdayId('ana', DateTime(2026, 12, 28)));
    await prefs.setBool(birthdaysKey(space), false);
    expect(
      await upcomingBirthdays(prefs, space, DateTime(2026, 12, 26)),
      isEmpty,
    );
  });

  test(
    'Al reinstalar vuelven los calendarios sin elegirlos otra vez',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final same = {'title': 'Taller', 'start': 1, 'end': 2, 'all': false};
      mockPhone(
        (c) async => switch (c.method) {
          'permission' => true,
          'calendars' => [
            {'id': 9, 'account': 'a@b.es', 'label': 'Personal'},
          ],
          'event' =>
            c.arguments['id'] == 1
                ? {...same, 'id': 1}
                : {...same, 'id': 2, 'title': 'Otro evento'},
          _ => null,
        },
      );
      final restored = await restoreCalendars(
        prefs,
        'u1',
        server: (path, {method = 'GET', body}) async => {
          'settings': {
            'birthdays': false,
            'calendars': [
              {
                'id': 3,
                'account': 'a@b.es',
                'label': 'Personal',
                'links': {
                  'tarea': {'event': 1, 'remote': eventStamp(same)},
                  // En este teléfono ese número es de otro evento.
                  'ajena': {'event': 2, 'remote': eventStamp(same)},
                },
              },
              {'id': 5, 'account': 'x@y.es', 'label': 'Ya no existe'},
            ],
          },
        },
      );
      expect(restored, isTrue);
      expect(selectedCalendars(prefs, 'u1').single['id'], 9);
      expect(prefs.getBool(birthdaysKey('u1')), isFalse);
      final saved = calendarSettings(prefs, 'u1')['calendars'] as List;
      expect((saved.single['links'] as Map).keys, ['tarea']);
    },
  );

  test('Sin cuenta no se sube nada', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var calls = 0;
    Future<dynamic> server(
      String p, {
      String method = 'GET',
      Object? body,
    }) async {
      calls++;
      return {'ok': true};
    }

    await rememberCalendars(prefs, 'offline:x', server: server);
    expect(calls, 0);
    await rememberCalendars(prefs, 'u1', server: server);
    expect(calls, 1);
  });

  testWidgets(
    'La bienvenida propone usuario, avisa si está ocupado y sigue con la foto',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final old = LifeSession.desktop;
      addTearDown(() => LifeSession.desktop = old);
      final session = LifeSession.desktop = PortableSession(
        vault: MemoryVault(),
      );
      final sent = <String>[];
      var done = false;
      await http.runWithClient(
        () async {
          await session.login('portatil@example.invalid', 'test');
          session.current!.providers.add('google.com');
          await t.pumpWidget(
            MaterialApp(
              theme: lifeTheme(),
              home: WelcomeProfile(
                user: session.current!,
                onDone: () => done = true,
              ),
            ),
          );
          await t.pumpAndSettle();
          // «Vida» está ocupado, así que propone el siguiente libre.
          expect(find.text('Vida2'), findsOneWidget);
          expect(find.text('Disponible'), findsOneWidget);
          final username = find.byType(TextField).last;
          await t.enterText(username, 'Ocupado');
          await t.pump(const Duration(milliseconds: 600));
          await t.pumpAndSettle();
          expect(
            find.text('Ese nombre de usuario ya está ocupado.'),
            findsOneWidget,
          );
          await t.enterText(username, 'Libre_1');
          await t.pump(const Duration(milliseconds: 600));
          await t.pumpAndSettle();
          await tap(t, find.text('Continuar'));
          expect(sent, ['Libre_1']);
          expect(find.text('Elige tu idioma'), findsOneWidget);
          await tap(t, find.text('Continuar'));
          expect(find.text('Tu foto de perfil'), findsOneWidget);
          expect(find.byKey(const ValueKey('avatar-Zorro')), findsOneWidget);
          await tap(t, find.text('Continuar'));
          expect(done, isTrue);
        },
        () => MockClient((r) async {
          if (r.url.host == 'identitytoolkit.googleapis.com') {
            return reply(login);
          }
          final path = r.url.path;
          if (path.startsWith('/username/')) {
            final name = path.split('/').last;
            return reply({'available': name != 'Vida' && name != 'Ocupado'});
          }
          if (path == '/profile') {
            sent.add(jsonDecode(r.body)['name']);
            return reply({'ok': true});
          }
          return reply({'avatar_base64': null});
        }),
      );
      await closeApp(t);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
    skip: kIsWeb,
  );
}
