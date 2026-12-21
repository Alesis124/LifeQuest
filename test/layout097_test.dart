import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/main.dart';
import 'package:lifequest/agenda_picker.dart';
import 'package:lifequest/cache.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/motion.dart';
import 'package:lifequest/note_data.dart';
import 'package:lifequest/profile_summary.dart';
import 'package:lifequest/reminders.dart';
import 'package:lifequest/spark.dart';
import 'package:lifequest/style.dart';
import 'update091_test.dart' show closeApp, tap;
import 'update092_test.dart' show mockPhone, scope;

Future<QuestCache> sample(WidgetTester t, Size size) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  mockPhone((_) async => null);
  SharedPreferences.setMockInitialValues({'lifequest-appearance': 'dark'});
  final prefs = await SharedPreferences.getInstance();
  final cache = QuestCache(prefs, scope);
  final game = Game();
  game.quests.add(
    Quest(
      id: 'hoy',
      title: 'Leer diez páginas',
      start: dayKey(DateTime.now()),
      xp: 25,
    ),
  );
  game.notes.add(
    (Memo()
          ..title = 'Biblioteca'
          ..body = 'Reservar el próximo libro')
        .encode(),
  );
  await cache.write(game, 0, false);
  await t.pumpWidget(LifeQuest(prefs, local: true));
  await t.pumpAndSettle();
  return cache;
}

void main() {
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
  // Plataforma, tamaño lógico, menú lateral, dos columnas en Hoy y en Agenda.
  final cases = kIsWeb
      ? [
          (
            'Web móvil',
            TargetPlatform.android,
            const Size(393, 851),
            false,
            false,
            false,
          ),
          (
            'Web tablet',
            TargetPlatform.iOS,
            const Size(820, 1180),
            true,
            false,
            true,
          ),
          (
            'Web escritorio',
            TargetPlatform.linux,
            const Size(1440, 900),
            true,
            true,
            true,
          ),
        ]
      : [
          (
            'Android móvil',
            TargetPlatform.android,
            const Size(393, 851),
            false,
            false,
            false,
          ),
          (
            'Android tablet vertical',
            TargetPlatform.android,
            const Size(800, 1280),
            true,
            false,
            true,
          ),
          (
            'Android tablet horizontal',
            TargetPlatform.android,
            const Size(1280, 800),
            true,
            true,
            true,
          ),
          (
            'iPhone',
            TargetPlatform.iOS,
            const Size(390, 844),
            false,
            false,
            false,
          ),
          (
            'iPad vertical',
            TargetPlatform.iOS,
            const Size(820, 1180),
            true,
            false,
            true,
          ),
          (
            'iPad horizontal',
            TargetPlatform.iOS,
            const Size(1180, 820),
            true,
            true,
            true,
          ),
          (
            'Windows',
            TargetPlatform.windows,
            const Size(1366, 768),
            true,
            true,
            true,
          ),
          (
            'Linux',
            TargetPlatform.linux,
            const Size(1920, 1080),
            true,
            true,
            true,
          ),
          (
            'macOS',
            TargetPlatform.macOS,
            const Size(1440, 900),
            true,
            true,
            true,
          ),
        ];
  for (final (label, platform, size, rail, twoHome, twoAgenda) in cases) {
    testWidgets(
      '$label · ${size.width} × ${size.height} · tareas, secciones y preferencias',
      (t) async {
        final cache = await sample(t, size);
        expect(
          find.byType(NavigationBar),
          rail ? findsNothing : findsOneWidget,
        );
        final level = t.getRect(find.byType(Adventure));
        final fire = t.getRect(find.byType(LiveFlame));
        expect(fire.left >= level.right, twoHome);
        await t.tap(find.text('Leer diez páginas'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        expect(cache.read().game.xp, 25);
        expect(t.widget<LiveFlame>(find.byType(LiveFlame)).lit, isTrue);
        expect(find.text('¡Racha encendida!'), findsOneWidget);
        await tap(t, find.byIcon(Icons.calendar_month_outlined));
        expect(find.byType(TabArrival), findsOneWidget);
        final grid = t.getRect(find.byType(AgendaPicker));
        final day = t.getRect(find.text('Tareas del día'));
        expect(day.left >= grid.right, twoAgenda);
        await tap(t, find.byTooltip('Mes siguiente'));
        await tap(t, find.byIcon(Icons.edit_note_rounded));
        expect(find.text('Biblioteca'), findsOneWidget);
        expect(find.text('Lista'), findsOneWidget);
        expect(
          find.text('Audio'),
          !kIsWeb && platform == TargetPlatform.android
              ? findsOneWidget
              : findsNothing,
        );
        await tap(t, find.byIcon(Icons.shield_outlined));
        expect(find.text('Rangos del pase'), findsOneWidget);
        await tap(t, find.byIcon(Icons.person_outline_rounded));
        expect(find.byType(ProfileSummary), findsOneWidget);
        await tap(t, find.byTooltip('Ajustes'));
        final canNotify =
            !kIsWeb &&
            [
              TargetPlatform.android,
              TargetPlatform.iOS,
              TargetPlatform.macOS,
            ].contains(defaultTargetPlatform);
        expect(Reminders.supported, canNotify);
        expect(
          find.text('Notificaciones'),
          canNotify ? findsOneWidget : findsNothing,
        );
        expect(find.text('Recordatorios y aviso de prueba'), findsNothing);
        if (canNotify) {
          await tap(t, find.text('Notificaciones'));
          expect(find.text('Recordatorios locales'), findsOneWidget);
          expect(find.text('Enviar aviso de prueba'), findsNothing);
          expect(find.text('Revisión de las 22:30'), findsOneWidget);
        }
        expect(t.takeException(), isNull);
        await closeApp(t);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }
  testWidgets(
    'Redimensionar mantiene la tarea y la pestaña activa al pasar de barra a menú lateral',
    (t) async {
      await sample(t, const Size(390, 844));
      await tap(t, find.byIcon(Icons.edit_note_rounded));
      for (final size in [
        const Size(699, 900),
        const Size(700, 900),
        const Size(1024, 768),
        const Size(1119, 770),
        const Size(1120, 770),
        const Size(1366, 768),
        const Size(600, 400),
        const Size(390, 844),
      ]) {
        t.view.physicalSize = size;
        await t.pumpAndSettle();
        expect(find.text('Biblioteca'), findsOneWidget);
        expect(t.takeException(), isNull);
      }
      await tap(t, find.byIcon(Icons.home_rounded));
      expect(find.text('Leer diez páginas'), findsOneWidget);
      await closeApp(t);
    },
  );
}
