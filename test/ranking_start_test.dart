import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lifequest/cache.dart';
import 'package:lifequest/main.dart' as app;
import 'package:lifequest/model.dart';
import 'package:lifequest/ranking.dart';
import 'package:lifequest/session.dart';

import 'session098_test.dart' show MemoryVault, login, renewed, reply;
import 'social095_test.dart' as social;
import 'update091_test.dart' show closeApp;

void main() {
  testWidgets(
    'La primera carga espera al padre y comparte el perfil al cambiar de periodo',
    (t) async {
      final profile = Completer<Map>();
      final paths = <String>[];
      var syncs = 0;
      await t.pumpWidget(
        social.app(
          StatefulBuilder(
            builder: (context, updateParent) => SocialPage(
              sync: () async {
                updateParent(() => syncs++);
              },
              read: (path) async {
                paths.add(path);
                if (path == '/profile') return profile.future;
                return [social.entry('Vera', 85)];
              },
            ),
          ),
        ),
      );
      await t.pump();
      expect(find.text('Reintentar'), findsNothing);
      expect(
        find.text('Todavía no hay resultados para este periodo.'),
        findsNothing,
      );
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(paths, ['/profile']);
      await t.tap(find.text('Semana'));
      await t.pump();
      await t.tap(find.text('Mes'));
      await t.pump();
      expect(paths, ['/profile']);
      profile.complete(social.own);
      await t.pumpAndSettle();
      expect(paths, ['/profile', '/ranking?period=month']);
      expect(syncs, 1);
      expect(find.text('85 XP'), findsOneWidget);
      expect(t.takeException(), isNull);
      await closeApp(t);
    },
  );

  testWidgets(
    'Salir antes de que termine la sincronización evita lecturas tardías',
    (t) async {
      final sync = Completer<void>();
      final paths = <String>[];
      await t.pumpWidget(
        social.app(
          SocialPage(
            sync: () => sync.future,
            read: (path) async => paths.add(path),
          ),
        ),
      );
      await t.pump();
      await closeApp(t);
      sync.complete();
      await t.pumpAndSettle();
      expect(paths, isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Un error real permite reintentar sin repetir automáticamente la operación',
    (t) async {
      var attempts = 0;
      final calls = <String>[];
      await t.pumpWidget(
        social.app(
          SocialPage(
            sync: () async {
              attempts++;
            },
            read: (path) async {
              calls.add(path);
              if (attempts == 1) throw http.ClientException('offline');
              if (path == '/profile') return social.own;
              return [social.entry('Vera', 40)];
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.textContaining('Sin conexión'), findsOneWidget);
      expect(attempts, 1);
      await t.tap(find.text('Reintentar'));
      await t.pumpAndSettle();
      expect(attempts, 2);
      expect(calls, ['/profile', '/profile', '/ranking?period=day']);
      expect(find.text('40 XP'), findsOneWidget);
      expect(find.text('Reintentar'), findsNothing);
      await closeApp(t);
    },
  );

  if (!kIsWeb)
    testWidgets(
      'Reabrir con sesión y envío pendiente: Ranking espera, incluso al ir a Pase y volver',
      (t) async {
        final previous = LifeSession.desktop;
        addTearDown(() => LifeSession.desktop = previous);
        final vault = MemoryVault();
        SharedPreferences.setMockInitialValues({'language': 'es'});
        final prefs = await SharedPreferences.getInstance();
        final cache = QuestCache(prefs, 'user98');
        final now = DateTime.now();
        final game = Game()
          ..quests.add(
            Quest(id: 'w', title: 'Caminar', start: dayKey(now), xp: 30),
          );
        game.toggle(game.quests.first, now);
        await cache.write(game, 5, true);

        final upload = Completer<void>();
        int writes = 0, reads = 0;
        final periods = <String>[];
        Future<void> switchTo(IconData icon) async {
          await t.tap(find.byIcon(icon));
          await t.pump();
          await t.pump(const Duration(milliseconds: 500));
        }

        await http.runWithClient(
          () async {
            final original = PortableSession(vault: vault);
            await original.login('pruebas@example.invalid', 'test');
            // Restart with only the saved identity, not the live token.
            LifeSession.desktop = PortableSession(vault: vault);
            await t.pumpWidget(const SizedBox.shrink());
            await app.main();
            await t.pump();
            await t.pump(const Duration(milliseconds: 500));
            expect(writes, 1);
            expect(find.text('Caminar'), findsOneWidget);
            await switchTo(Icons.leaderboard_outlined);
            expect(find.text('Reintentar'), findsNothing);
            expect(periods, isEmpty);
            await switchTo(Icons.shield_outlined);
            await switchTo(Icons.leaderboard_outlined);
            expect(reads, 0);
            expect(writes, 1);
            expect(periods, isEmpty);
            await t.tap(find.text('Semana'));
            await t.pump();
            upload.complete();
            await t.pumpAndSettle();
            expect(periods, ['week']);
            expect(find.text('30 XP'), findsOneWidget);
            expect(cache.read().dirty, isFalse);
            expect(cache.read().revision, 6);
            expect(cache.read().game.xp, 30);
            expect(writes, 1);
            expect(t.takeException(), isNull);
            await closeApp(t);
          },
          () => MockClient((request) async {
            if (request.url.host == 'identitytoolkit.googleapis.com')
              return reply(login);
            if (request.url.host == 'securetoken.googleapis.com')
              return reply(renewed);
            if (request.url.path == '/profile') return reply(social.own);
            if (request.url.path == '/state') {
              if (request.method == 'PUT') {
                writes++;
                await upload.future;
              } else {
                reads++;
              }
              return reply({'revision': 6, 'state': jsonDecode(game.encode())});
            }
            if (request.url.path == '/ranking') {
              periods.add(request.url.queryParameters['period']!);
              return reply([social.entry('Vera', 30)]);
            }
            return reply([]);
          }),
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
}
