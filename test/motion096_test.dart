import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/main.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/cache.dart';
import 'package:lifequest/motion.dart';
import 'package:lifequest/reward.dart';
import 'package:lifequest/spark.dart';
import 'package:lifequest/style.dart';
import 'update091_test.dart' show back, closeApp, tap;
import 'update092_test.dart' show mockPhone, scope;

Future<QuestCache> launch(
  WidgetTester t, {
  bool still = false,
  bool dated = false,
  bool optional = false,
  bool withItems = false,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(393, 851);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  mockPhone((_) async => null);
  SharedPreferences.setMockInitialValues({'look-still': still});
  final prefs = await SharedPreferences.getInstance();
  final cache = QuestCache(prefs, scope);
  final game = Game();
  final d = DateTime.now();
  final start = dayKey(dated ? DateTime(d.year, d.month, d.day - 1) : d);
  game.quests.add(
    Quest(
      id: '1',
      title: 'Caminar',
      required: !optional,
      items: withItems ? ['Paso'] : [],
      xp: 30,
      start: start,
    ),
  );
  if (!optional && !dated && !withItems)
    game.quests.add(Quest(id: '2', title: 'Leer', xp: 20, start: start));
  await cache.write(game, 0, false);
  await t.pumpWidget(LifeQuest(prefs, local: true));
  await t.pumpAndSettle();
  return cache;
}

Future<void> mark(WidgetTester t, String name) async {
  final task = find.text(name).first;
  await t.ensureVisible(task);
  await t.pump();
  await t.tap(task);
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

StreakFlame flame(WidgetTester t) => t.widget<StreakFlame>(
  find.descendant(
    of: find.byType(LiveFlame),
    matching: find.byType(StreakFlame),
  ),
);
void main() {
  testWidgets(
    'La primera tarea anima el progreso. La última enciende la racha. Deshacer revierte los XP.',
    (t) async {
      final cache = await launch(t);
      expect(flame(t).lit, isFalse);
      await mark(t, 'Caminar');
      expect(find.text('Falta 1 tarea para la racha'), findsOneWidget);
      expect(find.text('+30 XP'), findsWidgets);
      expect(flame(t).lit, isFalse);
      expect(flame(t).heat, 0);
      expect(flame(t).phase, 0);
      await mark(t, 'Leer');
      expect(find.text('¡Racha encendida!'), findsOneWidget);
      expect(find.text('Falta 1 tarea para la racha'), findsNothing);
      expect(flame(t).lit, isTrue);
      expect(flame(t).days, 1);
      expect(flame(t).heat, greaterThan(0));
      final phase = flame(t).phase;
      await t.pump(const Duration(milliseconds: 100));
      expect(flame(t).phase, isNot(phase));
      expect(cache.read().game.xp, 50);
      await mark(t, 'Leer');
      expect(flame(t).lit, isFalse);
      expect(flame(t).days, 0);
      expect(flame(t).phase, inExclusiveRange(0, 1));
      await t.pump(const Duration(seconds: 1));
      expect(flame(t).phase, 0);
      expect(find.text('¡Racha encendida!'), findsNothing);
      expect(cache.read().game.xp, 30);
      await closeApp(t);
    },
  );
  testWidgets(
    'Cambiar de pestaña y volver no repite eventos ni deja iconos de sincronización en la barra',
    (t) async {
      await launch(t);
      await mark(t, 'Caminar');
      await mark(t, 'Leer');
      await tap(t, find.byIcon(Icons.edit_note_rounded));
      expect(t.widget<TabArrival>(find.byType(TabArrival)).direction, 1);
      expect(find.text('¡Racha encendida!'), findsNothing);
      await back(t);
      expect(t.widget<TabArrival>(find.byType(TabArrival)).direction, -1);
      expect(find.text('¡Racha encendida!'), findsNothing);
      expect(flame(t).heat, 0);
      expect(flame(t).lit, isTrue);
      for (final icon in [
        Icons.sync,
        Icons.cloud_upload_outlined,
        Icons.cloud_done_outlined,
      ]) {
        expect(
          find.descendant(of: find.byType(AppBar), matching: find.byIcon(icon)),
          findsNothing,
        );
      }
      await closeApp(t);
    },
  );
  testWidgets('Las tareas opcionales dan XP sin activar la racha', (t) async {
    await launch(t, optional: true);
    await mark(t, 'Caminar');
    expect(find.text('Tarea completada'), findsOneWidget);
    expect(find.text('¡Racha encendida!'), findsNothing);
    expect(flame(t).lit, isFalse);
    expect(flame(t).heat, 0);
    await closeApp(t);
  });
  testWidgets('Una tarea antigua en Agenda da XP sin premiar hoy', (t) async {
    final cache = await launch(t, dated: true);
    final d = DateTime.now();
    final previous = DateTime(d.year, d.month, d.day - 1);
    await tap(t, find.byIcon(Icons.calendar_month_outlined));
    if (previous.month != d.month) await tap(t, find.byTooltip('Mes anterior'));
    await tap(t, find.byKey(ValueKey('day-${dayKey(previous)}')));
    await mark(t, 'Caminar');
    expect(find.text('¡Racha encendida!'), findsNothing);
    expect(find.text('Tarea completada'), findsOneWidget);
    expect(cache.read().game.xp, 30);
    await closeApp(t);
  });
  testWidgets('El aviso de subtareas no enciende la llama', (t) async {
    final cache = await launch(t, withItems: true);
    await mark(t, 'Caminar');
    expect(find.text('Completa las subtareas primero.'), findsOneWidget);
    expect(flame(t).heat, 0);
    expect(find.text('¡Racha encendida!'), findsNothing);
    expect(cache.read().game.xp, 0);
    await closeApp(t);
  });
  testWidgets('Reducir movimiento deja el aviso visible, estático y temporal', (
    t,
  ) async {
    await launch(t, still: true);
    await mark(t, 'Caminar');
    await mark(t, 'Leer');
    expect(flame(t).lit, isTrue);
    expect(flame(t).heat, 0);
    expect(find.text('¡Racha encendida!'), findsOneWidget);
    final phase = flame(t).phase;
    await t.pump(const Duration(milliseconds: 700));
    expect(flame(t).phase, phase);
    await t.pump(const Duration(seconds: 3));
    expect(find.text('¡Racha encendida!'), findsNothing);
    await closeApp(t);
  });
  testWidgets(
    'La llama permanece quieta al montar, ocultar y volver',
    (t) async {
      Widget view(bool active) => MaterialApp(
        home: Scaffold(
          body: TickerMode(
            enabled: active,
            child: const LiveFlame(days: 151, lit: true),
          ),
        ),
      );
      await t.pumpWidget(view(true));
      await t.pump(const Duration(milliseconds: 230));
      expect(flame(t).phase, 0);
      await t.pump(const Duration(milliseconds: 2300));
      await t.pump(const Duration(milliseconds: 950));
      await t.pump(const Duration(milliseconds: 300));
      expect(flame(t).phase, 0);
      expect(flame(t).heat, 0);
      await t.pumpWidget(view(false));
      await t.pumpWidget(view(true));
      await t.pump(const Duration(milliseconds: 350));
      expect(flame(t).phase, 0);
      await t.pump(const Duration(seconds: 5));
      expect(t.binding.hasScheduledFrame, isFalse);
      await closeApp(t);
    },
  );
  testWidgets(
    'Avisos en horizontal y móvil estrecho con letra grande. Se sustituye el aviso anterior',
    (t) async {
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      for (final size in [const Size(320, 540), const Size(720, 320)]) {
        t.view.physicalSize = size;
        final key = GlobalKey<RewardLayerState>();
        await t.pumpWidget(
          MaterialApp(
            theme: lifeTheme(Brightness.light),
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: const TextScaler.linear(2.1),
              ),
              child: Scaffold(
                body: RewardLayer(key: key, child: const SizedBox.expand()),
              ),
            ),
          ),
        );
        key.currentState!.show(earned: 50, left: 4);
        await t.pump();
        key.currentState!.show(earned: 125, days: 151);
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        expect(find.text('151 días de racha'), findsOneWidget);
        expect(find.text('+125 XP'), findsOneWidget);
        expect(t.takeException(), isNull);
        await closeApp(t);
      }
    },
  );
}
