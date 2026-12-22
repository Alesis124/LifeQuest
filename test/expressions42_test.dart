import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifequest/lifequest_ai_page.dart';
import 'package:lifequest/style.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const channel = MethodChannel('es.alesis.lifequest/assistant40');
  const wordsKey = 'lifequest40-expressions-yo';
  late SharedPreferences prefs;
  late List<Map> calls;
  late Map<String, String> words;
  Future<void> start(
    WidgetTester t, {
    bool legacy = false,
    bool conflict = false,
    bool large = false,
    bool tagged = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 740);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    calls = [];
    words = large
        ? {for (var i = 0; i < 3100; i++) 'modo ejemplo $i': 'estudiar tema $i'}
        : {};
    SharedPreferences.setMockInitialValues({
      if (legacy) wordsKey: jsonEncode({'modo zen': 'leer novelas'}),
    });
    prefs = await SharedPreferences.getInstance();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (message) async {
      expect(message.method, 'local');
      final req = jsonDecode(message.arguments as String) as Map;
      calls.add(req);
      if (req['op'] == 'validate') return jsonEncode({'valid': true});
      if (req['op'] == 'catalog') {
        return jsonEncode({
          'groups': {
            'Estudios': {
              for (var i = 0; i < 3000; i++) 'frase $i': 'significado $i',
            },
            'Giros y contexto': {'si escampa': 'cuando pare de llover'},
            'Trabajo': {'mirar el correo': 'revisar la bandeja de entrada'},
          },
        });
      }
      expect(req['uid'], 'yo');
      if (req['op'] == 'new' && req['legacy'] != null) {
        words = Map<String, String>.from(req['legacy']);
      }
      if (req['op'] == 'expressions') {
        expect(req['before'], words);
        if (conflict)
          return jsonEncode({'error': 'expressions_changed', 'status': 409});
        words = Map<String, String>.from(req['entries']);
        return jsonEncode({'expressions': words});
      }
      final text = req['text'];
      final ask = text == 'Mañana quiero modo cueva a las 18:00';
      final confirm = text == 'Estudiar matemáticas';
      if (text == 'Recordar') words['modo cueva'] = 'estudiar matemáticas';
      return jsonEncode({
        'session_id': 'local42',
        'engine_version': 41,
        'language_version': 43,
        'revision': calls.length - 1,
        'simulation_only': true,
        'can_apply': false,
        if (tagged) 'expressions_tag': 'test-tag',
        if (!tagged || req['expressions_tag'] != 'test-tag')
          'expressions': words,
        'drafts': [],
        if (ask || confirm)
          'expression_prompt': {
            'alias': 'modo cueva',
            'phase': ask ? 'ask' : 'confirm',
            'can_reuse': true,
            if (confirm) 'meaning': 'estudiar matemáticas',
          },
        if (text != null)
          'result': {
            'answer': ask
                ? '¿Qué quieres decir con «modo cueva»?'
                : confirm
                ? '¿Quieres que lo recuerde?'
                : 'Listo',
          },
      });
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await t.pumpWidget(
      MaterialApp(
        theme: lifeTheme(),
        home: LifeQuestAiPage(uid: 'yo', local: true, prefs: prefs),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('LifeQuest IA 43'), findsOneWidget);
    expect(calls.single['op'], 'new');
  }

  Future<void> click(WidgetTester t, Finder key) async {
    await t.ensureVisible(key);
    await t.pumpAndSettle();
    await t.tap(key);
    await t.pumpAndSettle();
  }

  Future<void> type(WidgetTester t, String value) async {
    await t.enterText(find.byType(TextField), value);
    await t.tap(find.byTooltip('Enviar'));
    await t.pumpAndSettle();
    expect(calls.last['text'], value);
    expect(calls.last.containsKey('aliases'), isFalse);
  }

  Future<void> openWords(WidgetTester t) async {
    await t.tap(find.byIcon(Icons.more_vert));
    await t.pumpAndSettle();
    await t.tap(find.text('Mis expresiones'));
    await t.pumpAndSettle();
  }

  for (final option in ['Recordar', 'Solo esta vez', 'Cancelar', 'Tal cual']) {
    testWidgets('IA 43 · $option envía una sola decisión y respeta el perfil', (
      t,
    ) async {
      await start(t);
      await type(t, 'Mañana quiero modo cueva a las 18:00');
      expect(find.text('¿Qué significa para ti?'), findsOneWidget);
      expect(find.text('Recordar'), findsNothing);
      if (option != 'Tal cual') {
        await type(t, 'Estudiar matemáticas');
        expect(words, isEmpty);
        expect(find.text('Solo esta vez'), findsOneWidget);
      }
      final count = calls.length;
      await click(t, find.text(option));
      expect(calls.length, count + 1);
      expect(calls.last['text'], option);
      expect(
        find.widgetWithText(OutlinedButton, 'Solo esta vez'),
        findsNothing,
      );
      await openWords(t);
      expect(
        find.byTooltip('Eliminar modo cueva'),
        option == 'Recordar' ? findsOneWidget : findsNothing,
      );
      expect(t.takeException(), isNull);
    });
  }
  testWidgets(
    'Se importa la preferencia, se edita y se borra sin restaurarla',
    (t) async {
      await start(t, legacy: true);
      expect(prefs.containsKey(wordsKey), isFalse);
      await openWords(t);
      await click(t, find.text('modo zen'));
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await t.enterText(fields.last, 'meditar');
      await click(t, find.text('Guardar cambios'));
      expect(words, {'modo zen': 'meditar'});
      await click(t, find.byTooltip('Eliminar modo zen'));
      expect(words, isEmpty);
      await click(t, find.text('Cerrar'));
      await t.tap(find.byTooltip('Actualizar'));
      await t.pumpAndSettle();
      expect(calls.last.containsKey('legacy'), isFalse);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Una edición simultánea no sobrescribe la otra', (t) async {
    await start(t, legacy: true, conflict: true);
    await openWords(t);
    await click(t, find.byTooltip('Eliminar modo zen'));
    expect(find.textContaining('han cambiado'), findsOneWidget);
    expect(find.text('modo zen'), findsOneWidget);
    expect(words, {'modo zen': 'leer novelas'});
  });

  testWidgets(
    'Incluidas busca por significado, expresión o tema sin modificar el perfil',
    (t) async {
      await start(t);
      await openWords(t);
      expect(calls.any((x) => x['op'] == 'catalog'), isFalse);
      await click(t, find.text('Incluidas'));
      expect(find.text('3002 expresiones'), findsOneWidget);
      expect(find.byType(ListTile).evaluate().length, lessThan(18));
      await click(t, find.byTooltip('Página siguiente').first);
      expect(find.text('2 de 251'), findsWidgets);
      final field = find.widgetWithText(TextField, 'Buscar expresión');
      await t.enterText(field, 'LLOVER');
      await t.pumpAndSettle();
      expect(find.text('si escampa'), findsOneWidget);
      await t.enterText(field, 'trabajo');
      await t.pumpAndSettle();
      expect(find.text('mirar el correo'), findsOneWidget);
      await t.enterText(field, 'imposible');
      await t.pumpAndSettle();
      expect(find.text('Sin coincidencias'), findsOneWidget);
      await click(t, find.text('Personales'));
      expect(find.text('Guardar expresión'), findsOneWidget);
      await click(t, find.text('Incluidas'));
      expect(calls.where((r) => r['op'] == 'catalog').length, 1);
      expect(words, isEmpty);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Más de tres mil entradas personales, búsqueda, alta, cambio y baja',
    (t) async {
      await start(t, large: true);
      await openWords(t);
      expect(find.text('3100 expresiones'), findsOneWidget);
      expect(find.byType(ListTile).evaluate().length, lessThan(18));
      await click(t, find.text('Añadir expresión'));
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await t.enterText(fields.first, 'modo  café');
      await t.enterText(fields.last, 'leer novelas');
      await click(t, find.text('Guardar expresión'));
      expect(words['modo café'], 'leer novelas');
      expect(words.length, 3101);
      final query = find.widgetWithText(TextField, 'Buscar expresión');
      await t.enterText(query, 'MODO CAFE');
      await t.pumpAndSettle();
      await click(t, find.text('modo café'));
      await t.enterText(fields.last, 'estudiar');
      await click(t, find.text('Guardar cambios'));
      expect(words['modo café'], 'estudiar');
      await t.enterText(query, 'café');
      await t.pumpAndSettle();
      await click(t, find.byTooltip('Eliminar modo café'));
      expect(words.length, 3100);
      expect(words.containsKey('modo café'), isFalse);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Una respuesta abreviada conserva las expresiones locales', (
    t,
  ) async {
    await start(t, tagged: true, legacy: true);
    await type(t, 'Hola');
    expect(calls.last['expressions_tag'], 'test-tag');
    await type(t, 'Gracias');
    expect(calls.last['expressions_tag'], 'test-tag');
    await openWords(t);
    expect(find.text('modo zen'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
