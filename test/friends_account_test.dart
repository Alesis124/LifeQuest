import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lifequest/achievements.dart';
import 'package:lifequest/delete_account.dart';
import 'package:lifequest/friends_page.dart';
import 'package:lifequest/person_profile.dart';
import 'package:lifequest/privacy.dart';
import 'package:lifequest/style.dart';

import 'update091_test.dart' show closeApp, tap;

Widget page(Widget child) => MaterialApp(theme: lifeTheme(), home: child);
Widget panel(Widget child) =>
    page(Scaffold(body: SingleChildScrollView(child: child)));

Map<String, Object> open(String relation) => {
  'name': 'marta',
  'private': false,
  'relation': relation,
  'open': true,
  'bio': 'Corro los domingos',
  'xp': 1100,
  'level': 3,
  'season_xp': 200,
  'season_level': 2,
  'week_xp': 75,
  'completed': 42,
};
const closed = {
  'name': 'marta',
  'private': true,
  'relation': 'none',
  'open': false,
};

void main() {
  test('Se enseñan los logros elegidos y, si no hay, los conseguidos', () {
    final ids = [for (final a in achievements) a.id];
    expect(friendBadges(null), isEmpty);
    expect(
      friendBadges({
        'earned': [ids[1], ids[0]],
      }).map((a) => a.id),
      [ids[0], ids[1]],
    );
    expect(
      friendBadges({
        'earned': ids,
        'pinned': [ids[2], 'no-existe'],
      }).map((a) => a.id),
      [ids[2]],
    );
    expect(friendBadges({'earned': ids}).length, maxPinnedAchievements);
  });

  testWidgets('A un amigo se le ve entero y se le puede quitar', (t) async {
    var relation = 'friend';
    final asked = <String>[], sent = <String>[];
    await t.pumpWidget(
      page(
        PersonProfilePage(
          name: 'marta',
          read: (path) async {
            asked.add(path);
            return open(relation);
          },
          change: (action, name) async {
            sent.add('$action $name');
            relation = 'none';
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(asked, ['/people/marta']);
    expect(find.text('@marta'), findsOneWidget);
    expect(find.text('Corro los domingos'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
    expect(find.text('Enviar solicitud de amistad'), findsNothing);
    await tap(t, find.text('Quitar amigo'));
    await tap(t, find.text('Cancelar'));
    expect(sent, isEmpty);
    await tap(t, find.text('Quitar amigo'));
    await tap(t, find.text('Quitar'));
    expect(sent, ['remove marta']);
    expect(find.text('Quitar amigo'), findsNothing);
    expect(find.text('Enviar solicitud de amistad'), findsOneWidget);
    await closeApp(t);
  });

  testWidgets('Una cuenta privada solo enseña el usuario hasta ser amigos', (
    t,
  ) async {
    var relation = 'none';
    final sent = <String>[];
    await t.pumpWidget(
      page(
        PersonProfilePage(
          name: 'ABCD2345EFGH',
          read: (path) async => {...closed, 'relation': relation},
          change: (action, name) async {
            sent.add('$action $name');
            relation = 'outgoing';
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('@marta'), findsOneWidget);
    expect(find.text('Esta cuenta es privada'), findsOneWidget);
    expect(find.text('Progreso'), findsNothing);
    await tap(t, find.text('Enviar solicitud de amistad'));
    // Se envía al usuario, aunque se haya llegado por el código.
    expect(sent, ['request marta']);
    expect(find.text('Solicitud enviada'), findsOneWidget);
    expect(find.text('Cancelar solicitud'), findsOneWidget);
    await closeApp(t);
  });

  testWidgets('Una solicitud recibida se acepta desde el perfil', (t) async {
    var relation = 'incoming';
    final sent = <String>[];
    await t.pumpWidget(
      page(
        PersonProfilePage(
          name: 'marta',
          read: (path) async => open(relation),
          change: (action, name) async {
            sent.add('$action $name');
            relation = 'friend';
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Rechazar'), findsOneWidget);
    await tap(t, find.text('Aceptar'));
    expect(sent, ['accept marta']);
    expect(find.text('Quitar amigo'), findsOneWidget);
    await closeApp(t);
  });

  testWidgets('Buscar a alguien que no existe se explica', (t) async {
    await t.pumpWidget(
      page(
        PersonProfilePage(
          name: 'nadie',
          read: (path) async =>
              throw Exception('Servidor 404: {"detail":"User not found"}'),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('No hay nadie con ese usuario o código.'), findsOneWidget);
    await closeApp(t);
  });

  testWidgets('La cuenta es pública hasta que se cambia', (t) async {
    final sent = <bool>[];
    await t.pumpWidget(
      page(
        PrivacyPage(
          read: (path) async => {'name': 'vera', 'private': false},
          write: (value) async => sent.add(value),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, false);
    await tap(t, find.byType(SwitchListTile));
    expect(sent, [true]);
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, true);
    expect(find.textContaining('Solo tus amigos ven'), findsOneWidget);
    await closeApp(t);
  });

  testWidgets('Con un servidor antiguo no se enseña un interruptor falso', (
    t,
  ) async {
    await t.pumpWidget(
      page(PrivacyPage(read: (path) async => {'name': 'vera'})),
    );
    await t.pumpAndSettle();
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.textContaining('Falta actualizar el servidor'), findsOneWidget);
    await closeApp(t);
  });

  testWidgets('La puerta de Amigos cuenta amigos y solicitudes', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var opened = 0;
    await t.pumpWidget(
      panel(
        FriendsEntry(
          prefs: prefs,
          local: false,
          onOpen: () => opened++,
          read: (path) async => [
            {'name': 'marta', 'accepted': 1, 'outgoing': 0},
            {'name': 'leo', 'accepted': 0, 'outgoing': 0},
            {'name': 'ana', 'accepted': 0, 'outgoing': 1},
          ],
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('1 amigo · 1 solicitud nueva'), findsOneWidget);
    await tap(t, find.byKey(const ValueKey('friends-entry')));
    expect(opened, 1);
    await closeApp(t);
  });

  testWidgets('Eliminar la cuenta pide confirmar y demostrar quién eres', (
    t,
  ) async {
    final tried = <String?>[];
    bool? gone;
    await t.pumpWidget(
      panel(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              gone = await askDeleteAccount(
                context,
                email: 'ada@example.invalid',
                password: true,
                google: false,
                erase: (password) async {
                  tried.add(password);
                  if (password != 'correcta') {
                    throw FirebaseAuthException(code: 'wrong-password');
                  }
                  return true;
                },
              );
            },
            child: const Text('Empezar'),
          ),
        ),
      ),
    );
    await tap(t, find.text('Empezar'));
    expect(
      find.text('¿Seguro que quieres eliminar tu cuenta?'),
      findsOneWidget,
    );
    await tap(t, find.text('Cancelar'));
    expect(gone, false);
    expect(tried, isEmpty);

    await tap(t, find.text('Empezar'));
    await tap(t, find.text('Sí, eliminar'));
    await tap(t, find.text('Eliminar cuenta'));
    expect(find.text('Escribe tu contraseña.'), findsOneWidget);
    expect(tried, isEmpty);
    await t.enterText(find.byType(TextField), 'otra');
    await tap(t, find.text('Eliminar cuenta'));
    expect(find.text('La contraseña no es correcta.'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'correcta');
    await tap(t, find.text('Eliminar cuenta'));
    expect(tried, ['otra', 'correcta']);
    expect(gone, true);
    await closeApp(t);
  });

  test('Al borrar la cuenta solo se olvida lo suyo en el móvil', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      'lq-card-uid-borrada': '3|2026-12-28',
      'lifequest-state-7-uid-borrada': '{}',
      'lq-card-uid-otra': '1|2026-12-28',
      'idioma': 'es',
    });
    final prefs = await SharedPreferences.getInstance();
    await forgetAccount(prefs, 'uid-borrada');
    expect(prefs.getKeys(), {'lq-card-uid-otra', 'idioma'});
    await forgetAccount(prefs, '');
    expect(prefs.getKeys(), {'lq-card-uid-otra', 'idioma'});
  });
}
