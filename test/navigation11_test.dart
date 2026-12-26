import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lifequest/section_navigation.dart';
import 'package:lifequest/agenda_picker.dart';
import 'package:lifequest/motion.dart';
import 'package:lifequest/notes.dart';
import 'package:lifequest/look.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:ui' show SemanticsAction;

import 'package:lifequest/style.dart';

import 'layout097_test.dart' show sample;
import 'update091_test.dart' show back, closeApp, open, tap;
import 'update092_test.dart' show settings;

int section(WidgetTester t) =>
    t.widget<SectionSwipe>(find.byType(SectionSwipe)).index;
Future<void> drag(
  WidgetTester t,
  double dx, {
  Finder? from,
  double dy = 0,
}) async {
  await t.drag(from ?? find.byType(SectionSwipe), Offset(dx, dy));
  await t.pumpAndSettle();
}

Future<void> shortcut(WidgetTester t, LogicalKeyboardKey key) async {
  await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await t.sendKeyEvent(key);
  await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Notas a Agenda y Hoy, vuelta, límites y calendario', (t) async {
    await sample(t, const Size(393, 851));
    await tap(t, find.byIcon(Icons.edit_note_rounded));
    expect(section(t), 2);
    await drag(t, 156, from: find.text('Biblioteca'));
    expect(section(t), 1);
    DateTime date() =>
        t.widget<AgendaPicker>(find.byType(AgendaPicker)).selected;
    final day = date();
    await drag(t, 175, from: find.byType(AgendaPicker));
    expect(section(t), 0);
    await drag(t, 160);
    expect(section(t), 0);
    await drag(t, -145);
    expect(date(), day);
    await t.fling(
      find.byKey(const ValueKey('change-year')),
      const Offset(-125, 0),
      900,
    );
    await t.pumpAndSettle();
    expect(section(t), 1);
    expect(date().month, day.month % 12 + 1);
    await drag(t, -155);
    expect(section(t), 2);
    expect(find.text('Biblioteca'), findsOneWidget);
    await drag(t, -155);
    expect(section(t), 3);
    await drag(t, -155);
    expect(section(t), 4);
    expect(
      t.widget<TabArrival>(find.byType(TabArrival)).key,
      const ValueKey(5),
    );
    await drag(t, -155);
    expect(section(t), 4);
    await back(t);
    expect(section(t), 3);
    await closeApp(t);
  });
  testWidgets('Arrastre breve, vertical y diagonal no cambian de sección', (
    t,
  ) async {
    await open(t);
    await drag(t, -30);
    await drag(t, 0, dy: -170);
    await drag(t, -93, dy: 105);
    expect(section(t), 0);
    await closeApp(t);
  });
  testWidgets('Ctrl con Av Pág y Re Pág funciona también sin gestos', (
    t,
  ) async {
    await open(t, initial: {'lq-swipe': false}, size: const Size(1160, 720));
    await drag(t, -160);
    expect(section(t), 0);
    await shortcut(t, LogicalKeyboardKey.pageDown);
    expect(section(t), 1);
    await shortcut(t, LogicalKeyboardKey.pageDown);
    expect(section(t), 2);
    await shortcut(t, LogicalKeyboardKey.pageUp);
    expect(section(t), 1);
    await closeApp(t);
  });
  testWidgets(
    'Se respeta la navegación accesible del sistema y la barra sigue operativa',
    (t) async {
      t.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        t.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await open(t);
      await drag(t, -165);
      expect(section(t), 0);
      await tap(t, find.byIcon(Icons.edit_note_rounded));
      expect(section(t), 2);
      await closeApp(t);
    },
  );

  testWidgets('Con lector se conoce la tarea, su estado y su acción', (
    t,
  ) async {
    final cache = await sample(t, const Size(393, 851));
    final task = find.bySemanticsLabel(
      RegExp('Leer diez páginas.*Cuenta para la racha'),
    );
    expect(task, findsOneWidget);
    expect(find.bySemanticsLabel('0 de 1 tareas completadas'), findsOneWidget);
    final node = t.getSemantics(task);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    node.owner!.performAction(node.id, SemanticsAction.tap);
    await t.pumpAndSettle();
    expect(cache.read().game.xp, 25);
    expect(find.bySemanticsLabel('1 de 1 tareas completadas'), findsOneWidget);
    expect(find.bySemanticsLabel('Racha de hoy conseguida'), findsWidgets);
    await tap(t, find.byIcon(Icons.edit_note_rounded));
    expect(find.bySemanticsLabel(RegExp('Crear nota de lista')), findsWidgets);
    expect(find.byType(NotesBoard), findsOneWidget);
    await closeApp(t);
  });
  testWidgets('Barra lateral con nombre, posición y acceso por teclado', (
    t,
  ) async {
    await open(t, size: const Size(1240, 780));
    final item = find.bySemanticsLabel(RegExp(r'Agenda, pestaña 2 de 5'));
    expect(item, findsOneWidget);
    expect(
      t.getSemantics(item).getSemanticsData().hasAction(SemanticsAction.tap),
      isTrue,
    );
    await closeApp(t);
  });
  testWidgets('Ajustes accesibles en vivo y persistentes', (t) async {
    final prefs = await open(
      t,
      initial: {'look-glass': true, 'look-compact': true},
    );
    await settings(t);
    await tap(t, find.text('Accesibilidad'));
    await tap(t, find.text('Contraste alto'));
    final c = t.element(find.byType(AccessibilityPage));
    expect(c.lq.contrast, isTrue);
    expect(c.lq.glass, isFalse);
    expect(c.lq.compact, isFalse);
    expect(prefs.getBool('look-glass'), isTrue);
    expect(MediaQuery.highContrastOf(c), isTrue);
    await tap(t, find.text('Texto en negrita'));
    expect(MediaQuery.boldTextOf(c), isTrue);
    await tap(t, find.text('Muy grande'));
    expect(MediaQuery.textScalerOf(c).scale(10), closeTo(14, .01));
    await tap(t, find.text('Deslizar entre pestañas'));
    await tap(t, find.text('Reducir movimiento'));
    await back(t);
    await back(t);
    expect(prefs.getBool('lq-swipe'), isFalse);
    expect(prefs.getBool('look-still'), isTrue);
    final current = section(t);
    await drag(t, 145);
    expect(section(t), current);
    await closeApp(t);
  });
  test(
    'Nunca fuerza una letra menor ni desactiva preferencias del sistema',
    () async {
      SharedPreferences.setMockInitialValues({
        'access-size': 1,
        'access-bold': false,
      });
      final prefs = await SharedPreferences.getInstance();
      final m = accessMedia(
        const MediaQueryData(
          textScaler: TextScaler.linear(2.2),
          boldText: true,
          highContrast: true,
          disableAnimations: true,
        ),
        prefs,
      );
      expect(m.textScaler.scale(10), 22);
      expect(m.boldText && m.highContrast && m.disableAnimations, isTrue);
    },
  );
  testWidgets('Letra ampliada en pantalla estrecha sin desbordamientos', (
    t,
  ) async {
    t.binding.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(t.binding.platformDispatcher.clearTextScaleFactorTestValue);
    // Si algo se desborda, el registro dice qué widget es y en qué línea.
    final report = FlutterError.onError!;
    FlutterError.onError = (details) {
      debugPrint(details.toString());
      report(details);
    };
    try {
      await sample(t, const Size(320, 640));
      for (int i = 0; i < 5; i++) {
        expect(section(t), i);
        expect(t.takeException(), isNull, reason: 'sección $i');
        if (i < 4) await drag(t, -154);
      }
      await closeApp(t);
    } finally {
      FlutterError.onError = report;
    }
  });

  testWidgets('El manual lleva directamente a Accesibilidad', (t) async {
    await open(t);
    await settings(t);
    await tap(t, find.byTooltip('Ayuda'));
    await t.enterText(find.byType(TextField).first, 'TalkBack');
    await t.pumpAndSettle();
    await tap(t, find.text('Navega con gestos o lector de pantalla'));
    await tap(t, find.byKey(const ValueKey('guide-accesibilidad')));
    expect(find.byType(AccessibilityPage), findsOneWidget);
    await closeApp(t);
  });
}
