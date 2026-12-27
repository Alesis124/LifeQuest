import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/main.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/phone.dart';
import 'package:lifequest/note_data.dart';
import 'package:lifequest/note_draw.dart';

void main() {
  test('Conserva notas antiguas y busca por palabra, con y sin tilde', () {
    final m = Memo.read('Encargar lámpara azul');
    expect(m.matches('azul lampara'), isTrue);
    m.title = 'Recogida';
    m.checklist = true;
    m.lines.add(NoteLine('café', true));
    m.ink.add(InkLine(1, [123, 45, 208, 32]));
    m.voice = 'a.m4a';
    m.photo = 'b.jpg';
    final g = Game()..notes.add(m.encode());
    final copy = Memo.read(Game.decode(g.encode()).notes.single);
    expect(copy.checked, 1);
    expect(copy.matches('CAFE recogida'), isTrue);
    expect(copy.matches('otro'), isFalse);
    expect(copy.ink.single.points, [123, 45, 208, 32]);
    expect(copy.media, ['b.jpg', 'a.m4a']);
    expect(Memo.read('LQNOTE1\nmal').body, 'LQNOTE1\nmal');
  });
  Future<SharedPreferences> open(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 851);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final p = await SharedPreferences.getInstance();
    await t.pumpWidget(LifeQuest(p, local: true));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.edit_note_rounded).first);
    await t.pumpAndSettle();
    return p;
  }

  Future<void> tap(WidgetTester t, String label) async {
    await t.ensureVisible(find.text(label).first);
    await t.tap(find.text(label).first);
    await t.pumpAndSettle();
  }

  testWidgets(
    'Lista sin título, marcar, buscar lo oculto, reabrir y desmarcar',
    (t) async {
      final p = await open(t);
      for (final n in noteLabels) {
        expect(find.text(n), findsOneWidget);
      }
      await tap(t, 'Lista');
      await t.enterText(find.byType(TextField).at(1), 'Café');
      await tap(t, 'Añadir elemento');
      await t.enterText(find.byType(TextField).at(2), 'Huevos');
      await t.tap(find.byTooltip('Volver'));
      await t.pumpAndSettle();
      // Tocar el texto abre la nota y no marca nada.
      await tap(t, 'Café');
      expect(find.text('Editar nota'), findsOneWidget);
      await t.tap(find.byTooltip('Volver'));
      await t.pumpAndSettle();
      expect(find.text('1 elemento marcado'), findsNothing);
      await t.tap(find.byType(Checkbox).first);
      await t.pumpAndSettle();
      expect(find.text('Café'), findsNothing);
      expect(find.text('1 elemento marcado'), findsOneWidget);
      expect(find.text('Huevos'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'cafe');
      await t.pumpAndSettle();
      expect(find.text('Huevos'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'lentejas');
      await t.pumpAndSettle();
      expect(find.text('Sin coincidencias.'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
      await t.pumpWidget(LifeQuest(p, local: true));
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.edit_note_rounded).first);
      await t.pumpAndSettle();
      await tap(t, '1 elemento marcado');
      expect(find.text('Café'), findsNothing);
      await tap(t, '1 elemento marcado');
      expect(find.text('Café'), findsOneWidget);
      await t.tap(find.byType(Checkbox).last);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Volver'));
      await t.pumpAndSettle();
      expect(find.text('Café'), findsOneWidget);
      expect(find.text('1 elemento marcado'), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Quitar un elemento de una lista se puede deshacer', (t) async {
    await open(t);
    await tap(t, 'Lista');
    await t.enterText(find.byType(TextField).at(1), 'Pan');
    await tap(t, 'Añadir elemento');
    await t.enterText(find.byType(TextField).at(2), 'Leche');
    await tap(t, 'Añadir elemento');
    await t.enterText(find.byType(TextField).at(3), 'Arroz');
    String fields() => [
      for (var i = 1; i <= 3; i++)
        t.widget<TextField>(find.byType(TextField).at(i)).controller!.text,
    ].join(',');
    await t.tap(find.byTooltip('Quitar elemento').at(1));
    await t.pumpAndSettle();
    expect(find.text('Leche'), findsNothing);
    await tap(t, 'Deshacer');
    expect(fields(), 'Pan,Leche,Arroz');
    // Cuando el aviso desaparece queda la flecha de arriba, y deshace de uno
    // en uno.
    await t.tap(find.byTooltip('Quitar elemento').first);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Quitar elemento').first);
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 7));
    await t.pumpAndSettle();
    expect(find.text('Elemento eliminado'), findsNothing);
    await t.tap(find.byTooltip('Recuperar elemento eliminado'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Recuperar elemento eliminado'));
    await t.pumpAndSettle();
    expect(fields(), 'Pan,Leche,Arroz');
    expect(find.byTooltip('Recuperar elemento eliminado'), findsNothing);
    await t.tap(find.byTooltip('Volver'));
    await t.pumpAndSettle();
    expect(find.text('Leche'), findsOneWidget);
  });

  testWidgets('Dibujo, deshacer, rehacer y guardar en una nota sin texto', (
    t,
  ) async {
    await open(t);
    await tap(t, 'Dibujo');
    await t.drag(find.byType(Sketch).last, const Offset(85, 15));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Deshacer'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Rehacer'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Volver'));
    await t.pumpAndSettle();
    expect(
      t.widget<Sketch>(find.byType(Sketch)).lines.single.points.length,
      greaterThan(2),
    );
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Imagen permite elegir cámara o galería y cancelar', (t) async {
    await open(t);
    await tap(t, 'Imagen');
    expect(find.text('Hacer una foto'), findsOneWidget);
    expect(find.text('Elegir de la galería'), findsOneWidget);
    await t.tapAt(const Offset(90, 110));
    await t.pumpAndSettle();
    expect(find.text('Guardar'), findsNothing);
    expect(find.byTooltip('Volver'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Audio solicita permiso al grabar, para y reproduce el archivo', (
    t,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final seen = <String>[];
    messenger.setMockMethodCallHandler(phone, (c) async {
      seen.add(c.method);
      if (c.method == 'permission') {
        expect(c.arguments, 'mic');
        return true;
      }
      if (c.method == 'endRecord') return 'voz.m4a';
      if (c.method == 'play') {
        expect(c.arguments, 'voz.m4a');
        return 3000;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(phone, null));
    await open(t);
    expect(seen, isEmpty);
    await tap(t, 'Audio');
    await t.pump(const Duration(seconds: 3));
    await tap(t, 'Detener');
    expect(seen, ['permission', 'record', 'endRecord']);
    await t.tap(find.byTooltip('Volver'));
    await t.pumpAndSettle();
    await tap(t, 'Audio · 00:03');
    await t.tap(find.byTooltip('Reproducir audio'));
    await t.pumpAndSettle();
    expect(seen.last, 'play');
    await t.tap(find.byTooltip('Detener audio'));
    await t.pumpAndSettle();
    expect(seen.last, 'stopPlay');
    await t.pumpWidget(const SizedBox.shrink());
  });
}
