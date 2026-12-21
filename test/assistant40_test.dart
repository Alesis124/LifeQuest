import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/lifequest_ai_page.dart';
import 'package:lifequest/quick_phrase.dart';
import 'package:lifequest/style.dart';

void main() {
  const engine = MethodChannel('es.alesis.lifequest/assistant40');
  final calls = <Map>[];
  Future<void> start(WidgetTester t, {bool fail = false}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 851);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    calls.clear();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(engine, (call) async {
      expect(call.method, 'local');
      final d = jsonDecode(call.arguments as String) as Map;
      calls.add(d);
      if (d['op'] == 'validate') return jsonEncode({'valid': true});
      final turn = d['op'] == 'turn';
      if (turn && fail) throw PlatformException(code: 'local_engine');
      return jsonEncode({
        'session_id': 'session40',
        'engine_version': 41,
        'revision': turn ? 1 : 0,
        'can_apply': false,
        'simulation_only': true,
        if (turn) 'result': {'answer': 'Leído en el dispositivo'},
        'drafts': [
          if (turn)
            {
              'id': 1,
              'state': 'firm',
              'status': 'draft',
              'title': 'Regar las plantas',
              'fields': {
                'time': ['11:00'],
              },
            },
        ],
      });
    });
    addTearDown(() => messenger.setMockMethodCallHandler(engine, null));
    await t.pumpWidget(
      MaterialApp(
        theme: lifeTheme(),
        home: LifeQuestAiPage(uid: 'movil', local: true, prefs: prefs),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('LifeQuest IA 41'), findsOneWidget);
    expect(find.textContaining('PC'), findsNothing);
    expect(calls.single['op'], 'new');
  }

  testWidgets('Dictado en horizontal con el teclado abierto', (t) async {
    await start(t);
    t.view.physicalSize = const Size(640, 320);
    addTearDown(t.view.resetViewInsets);
    t.view.viewInsets = const FakeViewPadding(bottom: 202);
    const text = 'Ir al mercado\nComprar arroz\nLlamar a Enrique\nCenar\nLeer';
    await t.enterText(find.byType(TextField), text);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.tap(find.byTooltip('Enviar'));
    await t.pumpAndSettle();
    expect(calls.last['text'], text);
    t.view.resetViewInsets();
  });
  testWidgets('Dictado largo y multilínea íntegro hasta 16000 caracteres', (
    t,
  ) async {
    await start(t);
    final text = 'Tengo que regar las plantas.\n'.padRight(15996, 'a') + ' fin';
    await t.enterText(find.byType(TextField), text);
    await t.pump();
    expect(find.text('16000 / 16.000'), findsOneWidget);
    await t.tap(find.byTooltip('Enviar'));
    await t.pumpAndSettle();
    expect(calls.last['text'], text);
    expect(calls.last['sid'], 'session40');
    expect(calls.last['revision'], 0);
    expect(find.text('Leído en el dispositivo'), findsOneWidget);
    expect(find.text('Revisar en el editor'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('El límite avisa sin recortar el mensaje', (t) async {
    await start(t);
    final text = 'a' * 16001;
    await t.enterText(find.byType(TextField), text);
    await t.pump();
    await t.tap(find.byTooltip('Enviar'));
    await t.pumpAndSettle();
    expect(calls.length, 1);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, text);
    expect(find.textContaining('El máximo'), findsOneWidget);
  });
  testWidgets(
    'Un error local conserva el texto y no activa la conexión al PC',
    (t) async {
      await start(t, fail: true);
      await t.enterText(find.byType(TextField), 'pendiente de enviar');
      await t.tap(find.byTooltip('Enviar'));
      await t.pumpAndSettle();
      expect(find.text('pendiente de enviar'), findsOneWidget);
      expect(find.textContaining('No se pudo procesar'), findsOneWidget);
      expect(find.textContaining('USB'), findsNothing);
    },
  );
  testWidgets('Una expresión personal llega al canal solo tras guardarla', (
    t,
  ) async {
    await start(t);
    await t.tap(find.byIcon(Icons.more_vert));
    await t.pumpAndSettle();
    await t.tap(find.text('Mis expresiones'));
    await t.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await t.enterText(fields.first, 'modo biblioteca');
    await t.enterText(fields.last, 'estudiar matemáticas');
    await t.tap(find.text('Guardar expresión'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cerrar'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Mañana quiero modo biblioteca.');
    await t.tap(find.byTooltip('Enviar'));
    await t.pumpAndSettle();
    expect(calls.last['aliases'], {'modo biblioteca': 'estudiar matemáticas'});
  });
  test('Intervalos, repeticiones y condiciones en la revisión', () {
    final today = DateTime(2026, 12, 18);
    const example = {
      'state': 'firm',
      'status': 'draft',
      'title': 'Estudiar',
      'fields': {
        'time': ['09:00'],
        'end_time': ['12:30'],
      },
    };
    final q = editable40(example, null, today)!;
    expect(q.time, '09:00');
    expect(q.title, 'Estudiar · hasta 12:30');
    expect(
      editable40(
        {
          ...example,
          'details': {'condition': 'si escampa'},
        },
        null,
        today,
      ),
      isNull,
    );
    expect(editable40({...example, 'status': 'pending'}, null, today), isNull);
    final daily = editable40(
      {
        ...example,
        'fields': {
          'duration': [5],
          'repeat': ['Todas las mañanas'],
        },
      },
      null,
      today,
    )!;
    expect(daily.frequency, 'repeat');
    expect(daily.title, contains('5 min'));
  });
}
