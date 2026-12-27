import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuthException;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/main.dart' as app;
import 'package:lifequest/account.dart' show LoginPage;
import 'package:lifequest/api.dart';
import 'package:lifequest/cache.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/session.dart';
import 'package:lifequest/lifequest_firebase.dart';
import 'package:lifequest/firebase_options.dart';
import 'update091_test.dart' show closeApp, tap;

class MemoryVault implements SessionStore {
  String? data;
  bool available = true;
  @override
  Future<String?> read() async => data;
  @override
  Future<void> write(String value) async {
    if (!available) throw StateError('locked');
    data = value;
  }

  @override
  Future<void> clear() async {
    data = null;
  }
}

const login = {
  'localId': 'user98',
  'email': 'portatil@example.invalid',
  'displayName': 'Vida',
  'idToken': 'id1',
  'refreshToken': 'refresh1',
  'expiresIn': '3600',
};
const renewed = {
  'user_id': 'user98',
  'id_token': 'id2',
  'refresh_token': 'refresh2',
  'expires_in': '3600',
};
http.Response reply(Object data, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(data)),
  status,
  headers: {'content-type': 'application/json'},
);
void main() {
  test(
    'Android y web autentican en el mismo proyecto que los clientes REST',
    () {
      expect(androidFirebase.projectId, DefaultFirebaseOptions.web.projectId);
      expect(DefaultFirebaseOptions.web.apiKey, isNotEmpty);
    },
  );
  test(
    'Una única renovación aunque lleguen varias consultas y solo persistimos la sesión renovable',
    () async {
      final vault = MemoryVault();
      final a = PortableSession(vault: vault);
      var count = 0;
      await http.runWithClient(
        () async {
          await a.login('portatil@example.invalid', 'contraseña-prueba');
          expect(vault.data, isNot(contains('contraseña-prueba')));
          expect(vault.data, isNot(contains('id1')));
          final b = PortableSession(vault: vault);
          await b.restore();
          final ids = await Future.wait(
            List.generate(8, (_) => b.current!.token()),
          );
          expect(ids, everyElement('id2'));
          expect(count, 1);
          expect(vault.data, contains('refresh2'));
          await b.signOut();
          expect(b.current, isNull);
          expect(vault.data, isNull);
        },
        () => MockClient((request) async {
          expect(request.url.scheme, 'https');
          expect(request.followRedirects, isFalse);
          if (request.url.host == 'identitytoolkit.googleapis.com')
            return reply(login);
          expect(request.url.host, 'securetoken.googleapis.com');
          expect(request.bodyFields['refresh_token'], 'refresh1');
          count++;
          return reply(renewed);
        }),
      );
    },
  );
  test(
    'Si la respuesta de renovación pertenece a otro usuario se cierra la sesión',
    () async {
      final vault = MemoryVault();
      final s = PortableSession(vault: vault);
      await http.runWithClient(
        () async {
          await s.login('portatil@example.invalid', 'test');
          await expectLater(
            s.current!.token(force: true),
            throwsA(isA<FirebaseAuthException>()),
          );
          expect(s.current, isNull);
          expect(vault.data, isNull);
        },
        () => MockClient(
          (req) async => reply(
            req.url.host.startsWith('securetoken')
                ? {...renewed, 'user_id': 'otro'}
                : login,
          ),
        ),
      );
    },
  );
  test('El cierre de sesión invalida una renovación en curso', () async {
    final vault = MemoryVault();
    final s = PortableSession(vault: vault);
    final pending = Completer<http.Response>(), started = Completer<void>();
    await http.runWithClient(
      () async {
        await s.login('portatil@example.invalid', 'test');
        final result = expectLater(
          s.current!.token(force: true),
          throwsA(isA<FirebaseAuthException>()),
        );
        await started.future;
        await s.signOut();
        pending.complete(reply(renewed));
        await result;
        expect(s.current, isNull);
        expect(vault.data, isNull);
      },
      () => MockClient((req) async {
        if (req.url.host.startsWith('securetoken')) {
          started.complete();
          return pending.future;
        }
        return reply(login);
      }),
    );
  });
  test(
    'Un almacén bloqueado permite la sincronización en memoria sin guardar credenciales en preferencias',
    () async {
      final vault = MemoryVault()..available = false;
      final s = PortableSession(vault: vault);
      await http.runWithClient(() async {
        await s.login('portatil@example.invalid', 'test');
        expect(await s.current!.token(), 'id1');
        expect(s.persistent, isFalse);
        expect(vault.data, isNull);
      }, () => MockClient((_) async => reply(login)));
    },
  );
  test('Los errores de red no borran una sesión recuperable', () async {
    final vault = MemoryVault();
    final s = PortableSession(vault: vault);
    await http.runWithClient(
      () async {
        await s.login('portatil@example.invalid', 'test');
        await expectLater(
          s.current!.token(force: true),
          throwsA(predicate((e) => e != null && isConnectionError(e))),
        );
        expect(s.current?.uid, 'user98');
        expect(vault.data, contains('refresh1'));
      },
      () => MockClient((req) async {
        if (req.url.host.startsWith('securetoken'))
          throw http.ClientException('offline');
        return reply(login);
      }),
    );
  });
  testWidgets(
    'La ruta de acceso nativa Android o web conserva Google y la cuenta de invitado',
    (t) async {
      expect(portableAuth, isFalse);
      await t.pumpWidget(MaterialApp(home: LoginPage(guest: () {})));
      await t.pumpAndSettle();
      expect(find.text('Continuar con Google'), findsOneWidget);
      expect(find.text('Usar solo este dispositivo'), findsOneWidget);
      await closeApp(t);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  if (kIsWeb) return;
  testWidgets(
    'Un 401 solo se reintenta una vez. Un conflicto conserva los datos y nunca se envían a otra cuenta',
    (t) async {
      final old = LifeSession.desktop;
      addTearDown(() => LifeSession.desktop = old);
      final s = LifeSession.desktop = PortableSession(vault: MemoryVault());
      final headers = <String>[];
      await http.runWithClient(
        () async {
          await s.login('portatil@example.invalid', 'test');
          await expectLater(
            api('/state', expectedUser: 'other'),
            throwsException,
          );
          expect(headers, isEmpty);
          expect((await api('/state', expectedUser: 'user98'))['revision'], 2);
          expect(headers, ['Bearer id1', 'Bearer id2']);
          await expectLater(
            api(
              '/state',
              method: 'PUT',
              body: {'revision': 1},
              expectedUser: 'user98',
            ),
            throwsException,
          );
          expect(headers.length, 3);
        },
        () => MockClient((r) async {
          if (r.url.host == 'identitytoolkit.googleapis.com')
            return reply(login);
          if (r.url.host == 'securetoken.googleapis.com') return reply(renewed);
          headers.add(r.headers['Authorization']!);
          if (headers.length == 1) return reply({}, 401);
          return r.method == 'PUT' ? reply({}, 409) : reply({'revision': 2});
        }),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    'Windows conserva una marca al perder la red, reintenta y cierra las pantallas privadas si se revoca el acceso',
    (t) async {
      final old = LifeSession.desktop;
      addTearDown(() => LifeSession.desktop = old);
      final session = LifeSession.desktop = PortableSession(
        vault: MemoryVault(),
      );
      SharedPreferences.setMockInitialValues({'language': 'es'});
      final game = Game()
        ..quests.add(
          Quest(id: 'w', title: 'Paseo', start: dayKey(DateTime.now()), xp: 10),
        );
      var state = jsonDecode(game.encode());
      int revision = 1, attempts = 0;
      bool blocked = false;
      await http.runWithClient(
        () async {
          await session.login('portatil@example.invalid', 'test');
          await t.pumpWidget(const SizedBox.shrink());
          await app.main();
          await t.pump();
          await t.pumpAndSettle();
          await t.tap(find.text('Paseo'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 650));
          await t.pumpAndSettle();
          final cache = QuestCache(
            await SharedPreferences.getInstance(),
            'user98',
          );
          expect(attempts, 1);
          expect(cache.read().dirty, isTrue);
          expect(cache.read().game.xp, 10);
          await t.pump(const Duration(minutes: 1));
          await t.pumpAndSettle();
          expect(attempts, 2);
          expect(state['completions'], hasLength(1));
          expect(cache.read().dirty, isFalse);
          expect(cache.read().revision, 2);
          Navigator.of(t.element(find.byType(app.Home))).push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Datos privados')),
            ),
          );
          await t.pumpAndSettle();
          expect(find.text('Datos privados'), findsOneWidget);
          blocked = true;
          await t.pump(const Duration(minutes: 1));
          await t.pumpAndSettle();
          expect(session.current, isNull);
          expect(find.text('Datos privados'), findsNothing);
          expect(find.byType(LoginPage), findsOneWidget);
          await closeApp(t);
        },
        () => MockClient((r) async {
          if (r.url.host == 'identitytoolkit.googleapis.com')
            return reply(login);
          if (r.url.host == 'securetoken.googleapis.com')
            return reply({
              'error': {'message': 'INVALID_REFRESH_TOKEN'},
            }, 400);
          if (blocked) return reply({}, 401);
          if (r.url.path == '/profile')
            return reply({
              'name': 'test98',
              'code': 'AB12CD34EF56',
              'visible': false,
            });
          if (r.url.path == '/state') {
            if (r.method == 'PUT') {
              if (++attempts == 1) throw http.ClientException('offline');
              final body = jsonDecode(utf8.decode(r.bodyBytes));
              expect(body['revision'], revision);
              state = body['state'];
              revision++;
            }
            return reply({'state': state, 'revision': revision});
          }
          return reply([]);
        }),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  for (final (label, target, size) in [
    ('Windows', TargetPlatform.windows, const Size(1366, 768)),
    ('Linux', TargetPlatform.linux, const Size(1920, 1080)),
    ('iPhone', TargetPlatform.iOS, const Size(390, 844)),
    ('iPad', TargetPlatform.iOS, const Size(1180, 820)),
    ('macOS', TargetPlatform.macOS, const Size(1440, 900)),
  ]) {
    testWidgets(
      '$label abre la cuenta, baja la tarea y envía la marca de hoy',
      (t) async {
        final old = LifeSession.desktop;
        addTearDown(() => LifeSession.desktop = old);
        LifeSession.desktop = PortableSession(vault: MemoryVault());
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = size;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        const localKey = 'lifequest-state-7-offline:__offline_v7__';
        SharedPreferences.setMockInitialValues({
          'language': 'es',
          localKey: 'copia local separada',
        });
        final game = Game()
          ..quests.add(
            Quest(
              id: 'z',
              title: 'Leer en el tren',
              start: dayKey(DateTime.now()),
              xp: 25,
            ),
          );
        var data = jsonDecode(game.encode());
        int rev = 1;
        await http.runWithClient(
          () async {
            await t.pumpWidget(const SizedBox.shrink());
            await app.main();
            await t.pump();
            await t.pumpAndSettle();
            expect(find.byType(LoginPage), findsOneWidget);
            expect(find.text('Ya entro con Google'), findsOneWidget);
            await t.enterText(
              find.byKey(const ValueKey('login-email')),
              login['email']!,
            );
            await t.enterText(
              find.byKey(const ValueKey('login-password')),
              'test-password',
            );
            await tap(t, find.text('Iniciar sesión'));
            await t.pumpAndSettle();
            expect(find.text('Leer en el tren'), findsOneWidget);
            expect(t.widget<app.Home>(find.byType(app.Home)).local, isFalse);
            await t.tap(find.text('Leer en el tren'));
            await t.pump();
            await t.pump(const Duration(milliseconds: 700));
            await t.pumpAndSettle();
            expect(rev, 2);
            expect(data['completions'], hasLength(1));
            final prefs = await SharedPreferences.getInstance();
            expect(prefs.getString(localKey), 'copia local separada');
            final state = QuestCache(prefs, 'user98').read();
            expect(state.revision, 2);
            expect(state.dirty, isFalse);
            expect(state.game.xp, 25);
            await closeApp(t);
          },
          () => MockClient((r) async {
            if (r.url.host == 'identitytoolkit.googleapis.com')
              return reply(login);
            expect(r.headers['Authorization'], 'Bearer id1');
            if (r.url.path == '/profile')
              return reply({
                'name': 'test98',
                'code': 'AB12CD34EF56',
                'visible': false,
              });
            if (r.url.path == '/state') {
              if (r.method == 'PUT') {
                final inData = jsonDecode(utf8.decode(r.bodyBytes));
                expect(inData['revision'], rev);
                data = inData['state'];
                rev++;
              }
              return reply({'state': data, 'revision': rev});
            }
            return reply([]);
          }),
        );
      },
      variant: TargetPlatformVariant.only(target),
    );
  }
}
