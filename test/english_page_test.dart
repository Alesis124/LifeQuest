import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/english_assistant_page.dart';
import 'package:lifequest/language_models.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/style.dart';

final raw = File('test/fixtures/en.json').readAsStringSync();
final bytes = utf8.encode(raw);

/// GitHub de mentira con una versión publicada del paquete.
MockClient github({String? hash, bool published = true}) => MockClient((
  request,
) async {
  if (request.url.host != 'api.github.com') {
    return http.Response.bytes(bytes, 200);
  }
  final digest = hash ?? sha256.convert(bytes).toString();
  final name = 'LifeQuest-IA-en-3-$digest.json';
  return http.Response(
    jsonEncode([
      {'tag_name': 'ia-lenguaje-v44', 'assets': []},
      if (published)
        {
          'tag_name': 'ia-idioma-en-v3',
          'assets': [
            {
              'name': name,
              'size': bytes.length,
              'browser_download_url':
                  'https://github.com/Alesis124/LifeQuest-IA/releases/download/ia-idioma-en-v3/$name',
            },
          ],
        },
    ]),
    200,
  );
});

Future<SharedPreferences> preferences([
  Map<String, Object> values = const {},
]) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

Matcher fails(String kind) =>
    throwsA(isA<PackException>().having((e) => e.kind, 'kind', kind));

Future<void> tap(WidgetTester t, String label) async {
  final target = find.text(label).first;
  await t.ensureVisible(target);
  await t.tap(target);
  await t.pumpAndSettle();
}

void tall(WidgetTester t) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(500, 2200);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the pack is only saved when it matches its digest', () async {
    final prefs = await preferences();
    expect(await downloadEnglish(prefs, client: github()), 3);
    expect(installedEnglish(prefs), isNotNull);
    expect(prefs.getInt(englishVersionKey), 3);
    await removeEnglish(prefs);
    expect(installedEnglish(prefs), isNull);
    await expectLater(
      downloadEnglish(prefs, client: github(hash: 'a' * 64)),
      fails('damaged'),
    );
    await expectLater(
      downloadEnglish(prefs, client: github(published: false)),
      fails('missing'),
    );
    expect(installedEnglish(prefs), isNull);
  });

  test('the assistant language follows the app until it is chosen', () async {
    expect(assistantLanguage(await preferences()), 'es');
    expect(
      assistantLanguage(await preferences({assistantLanguageKey: 'en'})),
      'en',
    );
  });

  testWidgets('downloads the pack and then lets you write', (t) async {
    tall(t);
    final prefs = await preferences();
    await t.pumpWidget(
      MaterialApp(
        theme: lifeTheme(),
        home: EnglishAssistantPage(prefs: prefs, client: github()),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await tap(t, 'Descargar inglés');
    expect(find.byType(TextField), findsOneWidget);
    expect(installedEnglish(prefs), isNotNull);
  });

  testWidgets('returns the checked suggestions', (t) async {
    tall(t);
    final prefs = await preferences({englishPackKey: raw});
    Object? result;
    await t.pumpWidget(
      MaterialApp(
        theme: lifeTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.push<Object>(
                context,
                MaterialPageRoute(
                  builder: (_) => EnglishAssistantPage(
                    prefs: prefs,
                    clock: () => DateTime(2026, 12, 29, 10),
                  ),
                ),
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tap(t, 'abrir');
    await t.enterText(
      find.byType(TextField),
      'call mom tomorrow at 7pm\nfeed the cat\nmaybe sleep',
    );
    await tap(t, 'Proponer tareas');
    expect(find.text('Call mom'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNWidgets(2));
    await tap(t, 'Añadir 2 tareas');
    final added = result! as List<Quest>;
    expect(added.map((q) => q.title), ['Call mom', 'Feed the cat']);
    expect(added.first.time, '19:00');
  });
}
