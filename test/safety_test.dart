import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lifequest/api.dart';
import 'package:lifequest/friend_notices.dart';
import 'package:lifequest/friends.dart';
import 'package:lifequest/person_profile.dart';
import 'package:lifequest/phone.dart';
import 'package:lifequest/privacy.dart';
import 'package:lifequest/style.dart';

import 'update091_test.dart' show closeApp, tap;

Widget page(Widget child) => MaterialApp(theme: lifeTheme(), home: child);

/// Hace de Android: apunta lo que se le pide y rechaza las claves de [stale].
List<Map> android(WidgetTester t, {Set<String> stale = const {}}) {
  final calls = <Map>[];
  final messenger = t.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(appChannel, (MethodCall call) async {
    if (call.method != 'notices') return null;
    final args = call.arguments as Map;
    calls.add(args);
    return !stale.contains(args['key']);
  });
  addTearDown(() => messenger.setMockMethodCallHandler(appChannel, null));
  return calls;
}

void main() {
  testWidgets('Se bloquea desde el menú del perfil y se puede deshacer', (
    t,
  ) async {
    var relation = 'friend';
    final sent = <String>[];
    await t.pumpWidget(
      page(
        PersonProfilePage(
          name: 'marta',
          read: (path) async => {
            'name': 'marta',
            'private': false,
            'relation': relation,
            'open': relation != 'blocked',
          },
          change: (action, name) async {
            sent.add('$action $name');
            relation = action == 'block' ? 'blocked' : 'none';
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('Más opciones'));
    await tap(t, find.text('Bloquear'));
    await tap(t, find.text('Cancelar'));
    expect(sent, isEmpty);
    await tap(t, find.byTooltip('Más opciones'));
    await tap(t, find.text('Bloquear'));
    await tap(t, find.widgetWithText(FilledButton, 'Bloquear'));
    expect(sent, ['block marta']);
    expect(find.text('Has bloqueado a esta persona'), findsOneWidget);
    // No es lo mismo que una cuenta privada, y ya no hay menú.
    expect(find.text('Esta cuenta es privada'), findsNothing);
    expect(find.byTooltip('Más opciones'), findsNothing);
    await tap(t, find.text('Desbloquear'));
    expect(sent, ['block marta', 'unblock marta']);
    expect(find.text('Enviar solicitud de amistad'), findsOneWidget);
    await closeApp(t);
  });

  testWidgets('La lista de bloqueados está en la privacidad de la cuenta', (
    t,
  ) async {
    final undone = <String>[];
    await t.pumpWidget(
      page(
        PrivacyPage(
          read: (path) async => path == '/blocks'
              ? [
                  {'name': 'luis'},
                ]
              : {'private': false},
          unblock: (name) async => undone.add(name),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('Personas bloqueadas'));
    expect(find.text('@luis'), findsOneWidget);
    await tap(t, find.text('Desbloquear'));
    expect(undone, ['luis']);
    expect(find.text('@luis'), findsNothing);
    expect(find.textContaining('No has bloqueado a nadie'), findsOneWidget);
    await closeApp(t);
  });

  test('Los errores de bloqueo y de límites se explican', () {
    expect(
      friendIssue(Exception('Servidor 409: {"detail":"User blocked"}')),
      contains('Desbloquéala'),
    );
    expect(
      friendIssue(
        Exception('Servidor 409: {"detail":"Too many pending requests"}'),
      ),
      contains('sin responder'),
    );
    expect(
      apiErrorMessage(
        Exception('Servidor 429: {"detail":"Too many requests"}'),
      ),
      contains('Demasiados intentos'),
    );
  });

  testWidgets('La clave de avisos se pide una vez y se entrega a Android', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final calls = android(t);
    final asked = <String>[];
    Future<dynamic> send(String path, Object body) async {
      asked.add(path);
      return {'key': 'clave-1'};
    }

    await syncFriendNotices(prefs, 'yo', send: send);
    await syncFriendNotices(prefs, 'yo', send: send);
    expect(asked, ['/notices/key']);
    expect(prefs.getString(noticeKeyPref('yo')), 'clave-1');
    expect(calls.map((c) => c['key']), ['clave-1', 'clave-1']);
    expect(calls.first['url'], apiBase);
    expect(calls.first['english'], false);
  });

  testWidgets('Una clave que el servidor ya no reconoce se cambia', (t) async {
    SharedPreferences.setMockInitialValues({noticeKeyPref('yo'): 'vieja'});
    final prefs = await SharedPreferences.getInstance();
    final calls = android(t, stale: {'vieja'});
    await syncFriendNotices(
      prefs,
      'yo',
      send: (path, body) async => {'key': 'nueva'},
    );
    expect(calls.map((c) => c['key']), ['vieja', 'nueva']);
    expect(prefs.getString(noticeKeyPref('yo')), 'nueva');
  });

  testWidgets('Al apagar los avisos se paran y se anula la clave', (t) async {
    SharedPreferences.setMockInitialValues({
      noticeKeyPref('yo'): 'clave-1',
      friendNoticesPref: false,
    });
    final prefs = await SharedPreferences.getInstance();
    final calls = android(t);
    final sent = <Object>[];
    await syncFriendNotices(
      prefs,
      'yo',
      send: (path, body) async {
        sent.addAll([path, body]);
        return {'ok': true};
      },
    );
    expect(calls.single['key'], isNull);
    expect(sent, [
      '/notices/key/remove',
      {'key': 'clave-1'},
    ]);
    expect(prefs.getString(noticeKeyPref('yo')), isNull);
  });

  testWidgets('Sin conexión no falla y la clave se conserva', (t) async {
    SharedPreferences.setMockInitialValues({noticeKeyPref('yo'): 'clave-1'});
    final prefs = await SharedPreferences.getInstance();
    final calls = android(t);
    await stopFriendNotices(
      prefs,
      'yo',
      send: (path, body) async => throw Exception('SocketException'),
    );
    expect(calls.single['key'], isNull);
    expect(prefs.getString(noticeKeyPref('yo')), 'clave-1');
  });
}
