import 'dart:async';
// Use FlutterFire's platform interfaces to exercise the SDK branch of
// the production app in Android widget tests and in an actual web browser.
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart'
    as core;
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart'
    as auth;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/main.dart' as app;
import 'package:lifequest/cache.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/session.dart';
import 'package:lifequest/lifequest_firebase.dart';
import 'package:lifequest/firebase_options.dart';

import 'update091_test.dart' show closeApp;

class _Core extends core.FirebasePlatform {
  late core.FirebaseAppPlatform instanceApp;
  @override
  Future<core.FirebaseAppPlatform> initializeApp({
    String? name,
    FirebaseOptions? options,
  }) async {
    return instanceApp = core.FirebaseAppPlatform(
      name ?? core.defaultFirebaseAppName,
      options!,
    );
  }

  @override
  core.FirebaseAppPlatform app([String name = core.defaultFirebaseAppName]) =>
      instanceApp;
}

class _Factor extends auth.MultiFactorPlatform {
  _Factor(super.auth);
}

class _User extends auth.UserPlatform {
  _User(auth.FirebaseAuthPlatform x)
    : super(
        x,
        _Factor(x),
        auth.PigeonUserDetails(
          userInfo: auth.PigeonUserInfo(
            uid: 'same-uid',
            email: 'prueba@example.invalid',
            isAnonymous: false,
            isEmailVerified: true,
          ),
          providerData: [
            {
              'providerId': 'google.com',
              'uid': 'same-google',
              'isAnonymous': false,
              'isEmailVerified': true,
              'email': 'prueba@example.invalid',
            },
          ],
        ),
      );
  @override
  Future<String?> getIdToken(bool forceRefresh) async =>
      forceRefresh ? 'new' : 'regular';
}

class _Auth extends auth.FirebaseAuthPlatform {
  @override
  late final auth.UserPlatform currentUser = _User(this);
  @override
  auth.FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;
  @override
  auth.FirebaseAuthPlatform setInitialValues({
    auth.PigeonUserDetails? currentUser,
    String? languageCode,
  }) => this;
  @override
  Future<void> setLanguageCode(String? languageCode) async {}
  @override
  Stream<auth.UserPlatform?> authStateChanges() => Stream.value(currentUser);
}

void main() {
  testWidgets(
    kIsWeb
        ? 'Web con SDK simulado lee, escribe y recupera cambios externos'
        : 'Android con SDK simulado lee, escribe y recupera cambios externos',
    (t) async {
      final oldCore = core.FirebasePlatform.instance,
          oldAuth = auth.FirebaseAuthPlatform.instance;
      final boot = _Core();
      core.FirebasePlatform.instance = boot;
      auth.FirebaseAuthPlatform.instance = _Auth();
      addTearDown(() {
        core.FirebasePlatform.instance = oldCore;
        auth.FirebaseAuthPlatform.instance = oldAuth;
      });
      SharedPreferences.setMockInitialValues({'language': 'es'});
      final today = dayKey(DateTime.now());
      final game = Game()
        ..quests.add(
          Quest(id: 'sender', title: 'Un paseo', start: today, xp: 25),
        );
      var state = jsonDecode(game.encode());
      int rev = 1;
      final rankings = <String>[];
      await http.runWithClient(
        () async {
          await t.pumpWidget(const SizedBox.shrink());
          await app.main();
          await t.pump();
          await t.pumpAndSettle();
          expect(
            boot.instanceApp.options.appId,
            kIsWeb ? DefaultFirebaseOptions.web.appId : androidFirebase.appId,
          );
          expect(portableAuth, isFalse);
          expect(LifeSession.current?.uid, 'same-uid');
          expect(LifeSession.current?.providers, contains('google.com'));
          expect(find.text('Un paseo'), findsOneWidget);
          // First visit after launch must load the ranking without a manual retry.
          await t.tap(find.byIcon(Icons.leaderboard_outlined));
          await t.pumpAndSettle();
          expect(find.textContaining('FlutterError'), findsNothing);
          expect(find.text('Reintentar'), findsNothing);
          expect(find.text('Tu progreso'), findsOneWidget);
          expect(rankings, ['day']);
          await t.tap(find.byIcon(Icons.home_rounded));
          await t.pumpAndSettle();
          // A ranking request must not lock later task uploads.
          await t.tap(find.text('Un paseo'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 600));
          await t.pumpAndSettle();
          expect(rev, 2);
          expect(state['completions'], hasLength(1));
          game.quests.add(
            Quest(
              id: 'other',
              title: 'Segunda tarea desde Windows',
              start: today,
              xp: 10,
            ),
          );
          state = jsonDecode(game.encode());
          rev++;
          await t.pump(const Duration(minutes: 1));
          await t.pumpAndSettle();
          final cache = QuestCache(
            await SharedPreferences.getInstance(),
            'same-uid',
          ).read();
          expect(cache.game.quests.last.title, 'Segunda tarea desde Windows');
          expect(cache.game.xp, 0);
          expect(cache.dirty, isFalse);
          expect(cache.revision, 3);
          await closeApp(t);
        },
        () => MockClient((request) async {
          expect(request.headers['Authorization'], 'Bearer regular');
          Object body = [];
          if (request.url.path == '/profile')
            body = {'name': 'test98', 'code': 'AB12CD34EF56', 'visible': false};
          if (request.url.path == '/ranking') {
            rankings.add(request.url.queryParameters['period']!);
            body = [
              {'name': 'test98', 'xp': 25},
            ];
          }
          if (request.url.path == '/state') {
            if (request.method == 'PUT') {
              final payload = jsonDecode(utf8.decode(request.bodyBytes));
              expect(payload['revision'], rev);
              state = payload['state'];
              rev++;
            }
            body = {'revision': rev, 'state': state};
          }
          return http.Response.bytes(
            utf8.encode(jsonEncode(body)),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  for (final outcome in ['ok', 'offline', 'forbidden', 'new', 'another']) {
    testWidgets(
      'Arranque Android · perfil pendiente · $outcome',
      (t) async {
        final oldCore = core.FirebasePlatform.instance,
            oldAuth = auth.FirebaseAuthPlatform.instance;
        core.FirebasePlatform.instance = _Core();
        auth.FirebaseAuthPlatform.instance = _Auth();
        addTearDown(() {
          core.FirebasePlatform.instance = oldCore;
          auth.FirebaseAuthPlatform.instance = oldAuth;
        });
        SharedPreferences.setMockInitialValues({'language': 'es'});
        final prefs = await SharedPreferences.getInstance();
        final uid = outcome == 'another' ? 'someone-else' : 'same-uid';
        final game = Game()
          ..quests.add(
            Quest(
              id: 'z',
              title: 'Mi tarea guardada',
              start: dayKey(DateTime.now()),
              xp: 10,
            ),
          );
        if (outcome != 'new') {
          await prefs.setString('lq-handle-$uid', 'test98');
          await QuestCache(prefs, uid).write(game, 2, false);
        }
        final profile = Completer<http.Response>();
        final state = Completer<http.Response>();
        var profiles = 0;
        final cached = outcome != 'new' && outcome != 'another';
        await http.runWithClient(
          () async {
            await t.pumpWidget(const SizedBox.shrink());
            await app.main();
            await t.pump();
            await t.pump();
            await t.pump(const Duration(milliseconds: 100));
            expect(profiles, 1);
            expect(
              find.text('Mi tarea guardada'),
              cached ? findsOneWidget : findsNothing,
            );
            expect(
              find.byType(app.Home),
              cached ? findsOneWidget : findsNothing,
            );
            if (outcome == 'forbidden') {
              Navigator.of(t.element(find.byType(app.Home))).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: Text('Datos privados')),
                ),
              );
              await t.pumpAndSettle();
            }
            if (outcome == 'offline') {
              profile.completeError(http.ClientException('offline'));
            } else {
              profile.complete(
                http.Response(
                  '{"name":"test98"}',
                  outcome == 'forbidden' ? 403 : 200,
                ),
              );
            }
            state.complete(
              http.Response(
                jsonEncode({'revision': 2, 'state': game.toMap()}),
                200,
              ),
            );
            await t.pump();
            await t.pumpAndSettle();
            expect(find.text('Datos privados'), findsNothing);
            expect(
              find.text('Mi tarea guardada'),
              outcome == 'forbidden' ? findsNothing : findsOneWidget,
            );
            expect(profiles, 1);
            await closeApp(t);
          },
          () => MockClient((req) async {
            if (req.url.path == '/profile') {
              profiles++;
              return profile.future;
            }
            if (req.url.path == '/state') return state.future;
            return http.Response('[]', 200);
          }),
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      skip: kIsWeb,
    );
  }
}
