import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:lifequest/friends.dart';
import 'package:lifequest/integrations.dart';
import 'package:lifequest/ranking.dart';
import 'package:lifequest/style.dart';

Widget app(Widget child) => MaterialApp(
  theme: lifeTheme(),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);
Map entry(String name, int xp) => {
  'name': name,
  'xp': xp,
  'level': 4,
  'season_level': 2,
};
const own = {'name': 'Vera', 'visible': 0, 'code': 'AABB1234DE'};

void main() {
  test('Código reversible para las cuentas antiguas y QR actual', () {
    expect(onlineCardCode('aabb1234de'), 'L0AABB1234DE');
    expect(codeLabel(onlineCardCode('aabb1234de')!), 'L0AA BB12 34DE');
    for (final id in ['L0AA BB12 34DE', 'AABB1234de', 'L0AA-BB12-34DE']) {
      expect(friendTarget(id, scanned: true), 'AABB1234DE');
    }
    expect(friendTarget('A4MT 62RK J7NY', scanned: true), 'A4MT62RKJ7NY');
    expect(friendTarget('otro_7', scanned: true), isNull);
    expect(friendTarget('@l0aabb1234de'), 'l0aabb1234de');
    expect(friendTarget('LQ2.header.data.signature'), isNull);
    expect(friendTarget('https://example.invalid'), isNull);
    expect(onlineCardCode(null), isNull);
  });
  test('Empates comparten puesto y mantienen el siguiente ordinal', () {
    final rows = Standing.sorted([
      entry('Maria', 50),
      entry('Sol', 100),
      entry('Luna', 100),
    ]);
    expect(rows.map((v) => v.place), [1, 1, 3]);
    expect(rows.map((v) => v.name), ['Luna', 'Sol', 'Maria']);
  });
  testWidgets('Sin historial ni galardones no hay cabeceras ni relleno', (
    t,
  ) async {
    int calls = 0;
    for (int i = 0; i < 2; i++) {
      await t.pumpWidget(
        app(
          ProfileArchives(
            read: (path) async {
              calls++;
              return path.endsWith('history')
                  ? [
                      {'id': 'T01', 'rank': 'Bronce', 'xp': 0},
                    ]
                  : [];
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Insignias de cierre'), findsNothing);
      expect(find.text('Temporadas archivadas'), findsNothing);
      expect(t.getSize(find.byType(ProfileArchives)).height, 0);
    }
    expect(calls, 2);
  });
  testWidgets('Los dos apartados se muestran por separado cuando hay datos', (
    t,
  ) async {
    for (final award in [true, false]) {
      await t.pumpWidget(
        app(
          ProfileArchives(
            key: ValueKey(award),
            read: (path) async {
              if (path.endsWith('awards') != award) return [];
              return [
                {
                  'id': 'T01',
                  'season_id': 'T01',
                  'rank': 'Plata',
                  'level': 10,
                  'xp': 2400,
                  'year': '2026',
                },
              ];
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text('Temporadas archivadas'),
        award ? findsNothing : findsOneWidget,
      );
      expect(
        find.text('Insignias de cierre'),
        award ? findsOneWidget : findsNothing,
      );
    }
  });
  testWidgets(
    'Mi código muestra exactamente el valor codificado y Add evita el propio',
    (t) async {
      String? result;
      await t.pumpWidget(
        app(
          Builder(
            builder: (ctx) => Column(
              children: [
                TextButton(
                  onPressed: () => showFriendCard(ctx, 'AABB1234DE', '@vera'),
                  child: const Text('Ver'),
                ),
                TextButton(
                  onPressed: () async {
                    result = await askFriend(
                      ctx,
                      ownCode: 'L0AABB1234DE',
                      handle: 'Vera',
                    );
                  },
                  child: const Text('Añadir'),
                ),
              ],
            ),
          ),
        ),
      );
      await t.tap(find.text('Ver'));
      await t.pumpAndSettle();
      expect(find.text('L0AA BB12 34DE'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      Navigator.of(t.element(find.byType(QrImageView))).pop();
      await t.pumpAndSettle();
      await t.tap(find.text('Añadir'));
      await t.pumpAndSettle();
      for (final value in ['@vera', 'L0AA BB12 34DE', 'aabb1234de']) {
        await t.enterText(find.byType(TextField), value);
        await t.tap(find.text('Enviar solicitud'));
        await t.pumpAndSettle();
        expect(find.textContaining('propio perfil'), findsOneWidget);
      }
      await t.enterText(find.byType(TextField), 'L0AA 5555 BBCC');
      await t.tap(find.text('Enviar solicitud'));
      await t.pumpAndSettle();
      expect(result, 'AA5555BBCC');
    },
  );
  testWidgets(
    'Un participante, solo progreso. Visibilidad voluntaria y cambio rápido de periodo',
    (t) async {
      var writes = 0, syncs = 0;
      final slow = Completer<List>();
      await t.pumpWidget(
        app(
          SocialPage(
            sync: () async {
              syncs++;
            },
            read: (path) async {
              if (path == '/profile') return own;
              if (path.endsWith('week')) return slow.future;
              return [entry('Vera', path.endsWith('month') ? 250 : 0)];
            },
            changeVisibility: (v) async {
              expect(v, isTrue);
              writes++;
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Tu progreso'), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);
      expect(find.text('Tu posición'), findsNothing);
      expect(find.text('Clasificación'), findsNothing);
      expect(find.textContaining('son privados'), findsOneWidget);
      await t.tap(find.byType(SwitchListTile));
      await t.pumpAndSettle();
      expect(writes, 1);
      expect(find.textContaining('pueden ver'), findsOneWidget);
      await t.tap(find.text('Semana'));
      await t.pump();
      await t.tap(find.text('Mes'));
      await t.pump();
      slow.complete([entry('Vera', 90)]);
      await t.pumpAndSettle();
      expect(find.text('250 XP'), findsOneWidget);
      expect(find.text('90 XP'), findsNothing);
      expect(syncs, 1);
    },
  );
  testWidgets(
    'Vista estrecha y letra grande. Se muestran el empate y la diferencia real',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 800);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        app(
          MediaQuery(
            data: const MediaQueryData(
              disableAnimations: true,
              textScaler: TextScaler.linear(1.45),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: SocialPage(
                sync: () async {},
                read: (path) async {
                  if (path == '/profile') return own;
                  return [
                    entry('Vera', 45),
                    entry('Luis', 55),
                    entry('un_nombre_de_usuario_largo_12345', 55),
                  ];
                },
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('3.º de 3'), findsOneWidget);
      expect(find.textContaining('A 10 XP'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
