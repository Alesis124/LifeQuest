import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/main.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/cache.dart';
import 'package:lifequest/quick_phrase.dart';

void main() {
  final d = DateTime(2026, 12, 17), tomorrow = DateTime(2026, 12, 18);
  Quest q({String frequency = 'once'}) => Quest(
    id: 'q',
    title: 'Comprar pan',
    start: dayKey(d),
    frequency: frequency,
  );
  test(
    'al posponer dos veces se mueve una única ocurrencia sin romper la racha',
    () {
      final g = Game(), a = q();
      g.quests.add(a);
      final day3 = DateTime(2026, 12, 19);
      expect(g.moveTo(a, d, tomorrow), isTrue);
      expect(g.rest(d), isTrue);
      expect(g.moveTo(a, tomorrow, day3), isTrue);
      expect(g.due(tomorrow), isEmpty);
      expect(g.due(day3), [a]);
      expect(g.moved.length, 1);
      g.toggle(a, day3);
      expect(g.streak(day3), 1);
      expect(g.completedDays, {dayKey(day3)});
    },
  );
  test('no fusiona dos días de una rutina', () {
    final g = Game(), a = q(frequency: 'repeat');
    g.quests.add(a);
    expect(g.moveTo(a, d, tomorrow), isFalse);
    expect(g.due(d), [a]);
  });
  test('no se mueve un registro de medicación', () {
    final g = Game(), a = q()..medication = true;
    g.quests.add(a);
    expect(g.moveTo(a, d, tomorrow), isFalse);
  });
  test('al desmarcar una subtarea se revierte la recompensa', () {
    final a = q()..items = ['A', 'B'];
    final g = Game()..quests.add(a);
    g.setChecked(a, d, 0, true);
    g.toggle(a, d);
    expect(g.xp, 0);
    g.setChecked(a, d, 1, true);
    g.toggle(a, d);
    expect(g.xp, 25);
    g.setChecked(a, d, 0, false);
    expect(g.xp, 0);
    expect(g.done(a, d), isFalse);
  });
  test('una lista reordenada no hereda las marcas de otro elemento', () {
    final a = q()..items = ['A', 'B'];
    final g = Game()..quests.add(a);
    g.setChecked(a, d, 1, true);
    g.updateQuest(a, q()..items = ['B', 'A']);
    expect(g.checks, isEmpty);
  });
  test('control de copias inválidas', () {
    final g = Game()..quests.add(q()..time = '29:60');
    expect(() => Game.decode(g.encode()), throwsFormatException);
  });
  test('días, repeticiones y año nuevo sin red', () {
    expect(
      quickPhrase(
        'Llamar a Ana mañana a las 17:00',
        DateTime(2026, 12, 31),
      )!.start,
      '2027-01-01',
    );
    expect(
      quickPhrase(
        'Regar las plantas de lunes a viernes a las 08:30',
        d,
      )!.weekdays,
      [1, 2, 3, 4, 5],
    );
    final a = quickPhrase(
      'Ir al gimnasio los lunes, miércoles y viernes a las 18:00',
      d,
    )!;
    expect(a.weekdays, [1, 3, 5]);
    expect(a.title, 'Ir al gimnasio');
    expect(a.time, '18:00');
  });
  test('la entrada rápida rechaza órdenes ambiguas o negadas', () {
    for (final s in [
      'No me apuntes llamar a Ana',
      'Comprar pan si llueve',
      'Salir o estudiar',
      'Tomar pastilla a las 08:00',
      'Correr a las 27:00',
      'Leer a las 12:00 y dormir',
    ]) {
      expect(quickPhrase(s, d), isNull, reason: s);
    }
  });
  test('solo se transfiere un borrador firme y con fecha resuelta', () {
    final row = <String, dynamic>{
      'title': 'comprar pan',
      'status': 'draft',
      'state': 'firm',
      'fields': {
        'date': ['mañana'],
        'time': ['18:00'],
      },
    };
    expect(editableProposal(row, null, d), isNull);
    expect(editableProposal(row, dayKey(tomorrow), d)!.start, dayKey(tomorrow));
    row['details'] = {'condition': 'si escampa'};
    expect(editableProposal(row, dayKey(tomorrow), d), isNull);
  });
  test('última escritura coherente y perfiles independientes', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final a = QuestCache(prefs, 'A'),
        b = QuestCache(prefs, 'B'),
        g = Game()..quests.add(q());
    final first = a.write(g, 1, false);
    g.notes.add('nota');
    final second = a.write(g, 2, true);
    await Future.wait([first, second]);
    expect(a.read().revision, 2);
    expect(a.read().dirty, isTrue);
    expect(a.read().game.notes, ['nota']);
    expect(b.read().game.quests, isEmpty);
  });
  Future<SharedPreferences> open(WidgetTester t, Size size) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(LifeQuest(prefs, local: true));
    await t.pumpAndSettle();
    return prefs;
  }

  for (final size in const [Size(320, 680), Size(393, 851), Size(1360, 940)]) {
    testWidgets('Navegación local $size', (t) async {
      await open(t, size);
      expect(t.takeException(), isNull);
      for (final icon in [
        Icons.calendar_month_outlined,
        Icons.edit_note_rounded,
        Icons.shield_outlined,
        Icons.person_outline_rounded,
        Icons.home_rounded,
      ]) {
        await t.tap(find.byIcon(icon).first);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets('Crear, completar, reabrir y deshacer en móvil', (t) async {
    final prefs = await open(t, const Size(393, 851));
    await t.tap(find.byTooltip('Nueva tarea'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Pasear con Luna');
    await t.tap(find.text('Crear tarea').last);
    await t.pumpAndSettle();
    expect(find.text('Pasear con Luna'), findsOneWidget);
    await t.tap(find.text('Pasear con Luna'));
    await t.pumpAndSettle();
    expect(find.text('25 de 200 XP'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
    await t.pumpWidget(LifeQuest(prefs, local: true));
    await t.pumpAndSettle();
    expect(find.text('25 de 200 XP'), findsOneWidget);
    await t.tap(find.text('Pasear con Luna'));
    await t.pumpAndSettle();
    expect(find.text('0 de 200 XP'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'El asistente de Android espera a la instalación y no inicia la IA',
    (t) async {
      const channel = MethodChannel('es.alesis.lifequest/phone');
      const ai = MethodChannel('es.alesis.lifequest/assistant40');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (c) async {
        calls.add(c.method);
        return {
          if (c.method == 'checkModel') ...{
            'available': true,
            'hash': 'firstPackage',
            'revision': 1,
          },
          'installed': false,
          'size': 98442271,
          'disk': 155894140,
          'partial': 0,
        };
      });
      messenger.setMockMethodCallHandler(ai, (c) async {
        calls.add('ai');
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        messenger.setMockMethodCallHandler(ai, null);
      });
      await open(t, const Size(393, 851));
      expect(calls, isEmpty);
      await t.tap(find.byTooltip('Asistente de LifeQuest'));
      await t.pumpAndSettle();
      expect(calls, ['working', 'model', 'checkModel']);
      expect(find.text('Descargar IA'), findsOneWidget);
      expect(find.textContaining('98,44 MB'), findsOneWidget);
      expect(find.text('Instalar desde un ZIP'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('Editar una nota y volver a verla', (t) async {
    await open(t, const Size(393, 851));
    await t.tap(find.byIcon(Icons.edit_note_rounded).first);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Nueva nota'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Material de clase');
    await t.tap(find.byTooltip('Volver'));
    await t.pumpAndSettle();
    await t.tap(find.text('Material de clase'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Apuntes revisados');
    await t.tap(find.byTooltip('Volver'));
    await t.pumpAndSettle();
    expect(find.text('Material de clase'), findsNothing);
    expect(find.text('Apuntes revisados'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'El perfil abre el selector de fotos sin pedir permisos al inicio',
    (t) async {
      await open(t, const Size(393, 851));
      await t.tap(find.byIcon(Icons.person_outline_rounded).first);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Ajustes'));
      await t.pumpAndSettle();
      await t.tap(find.text('Editar perfil'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cambiar foto'));
      // A live progress bar runs until the sheet is dismissed.
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('Hacer una foto'), findsOneWidget);
      expect(find.text('Elegir de la galería'), findsOneWidget);
      await t.tap(find.text('Cancelar'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('Una copia dañada no se borra al arrancar', (t) async {
    const key = 'lifequest-state-7-offline:__offline_v7__';
    SharedPreferences.setMockInitialValues({key: '{mal'});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(LifeQuest(prefs, local: true));
    await t.pumpAndSettle();
    expect(find.text('Copiar datos'), findsOneWidget);
    expect(prefs.getString(key), '{mal');
    await t.pumpWidget(const SizedBox.shrink());
  });
}
