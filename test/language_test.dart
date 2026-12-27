import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/i18n.dart';
import 'package:lifequest/language.dart';
import 'package:lifequest/main.dart';
import 'package:lifequest/model_install.dart';
import 'package:lifequest/phone.dart';
import 'package:lifequest/style.dart';

import 'update091_test.dart' show closeApp;
import 'update092_test.dart' show mockPhone;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => appLanguage = languageNotifier.value = 'es');

  test(
    'Las fechas, los decimales y los nombres guardados cambian de idioma',
    () {
      final day = DateTime(2026, 12, 27);
      expect(pretty(day), 'Domingo, 27 de diciembre');
      expect(decimal('1.50'), '1,50');
      expect(trData('Racha'), 'Racha');
      appLanguage = 'en';
      expect(pretty(day), 'Sunday, 27 December');
      expect(decimal('1.50'), '1.50');
      expect(trData('Racha'), 'Streak');
      expect(trData('Algo escrito por mí'), 'Algo escrito por mí');
    },
  );

  testWidgets(
    'La primera vez usa el idioma del móvil, salvo si ya se usaba la app',
    (t) async {
      t.platformDispatcher.localeTestValue = const Locale('fr', 'FR');
      addTearDown(t.platformDispatcher.clearLocaleTestValue);
      SharedPreferences.setMockInitialValues({});
      var prefs = await SharedPreferences.getInstance();
      loadLanguage(prefs);
      expect(appLanguage, 'en');
      expect(prefs.getString(languageKey), 'en');

      SharedPreferences.setMockInitialValues({'look-tone': 2});
      prefs = await SharedPreferences.getInstance();
      loadLanguage(prefs);
      expect(appLanguage, 'es');
    },
  );

  testWidgets('Se puede pasar del inglés al español sin reiniciar', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 851);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    mockPhone((_) async => null);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final told = <Object?>[];
    messenger.setMockMethodCallHandler(appChannel, (c) async {
      if (c.method == 'language') told.add(c.arguments);
      return null;
    });
    const widgets = MethodChannel('home_widget');
    const events = MethodChannel('home_widget/updates');
    messenger.setMockMethodCallHandler(
      widgets,
      (c) async => c.method == 'initiallyLaunchedFromHomeWidget' ? null : true,
    );
    messenger.setMockMethodCallHandler(events, (c) async => null);
    addTearDown(() {
      messenger.setMockMethodCallHandler(appChannel, null);
      messenger.setMockMethodCallHandler(widgets, null);
      messenger.setMockMethodCallHandler(events, null);
    });
    SharedPreferences.setMockInitialValues({languageKey: 'en'});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(LifeQuest(prefs, local: true));
    await t.pumpAndSettle();
    expect(find.text('Today'), findsWidgets);
    expect(find.text('Calendar'), findsWidgets);
    expect(find.text('Hoy'), findsNothing);

    await setLanguage('es');
    await t.pumpAndSettle();
    expect(find.text('Hoy'), findsWidgets);
    expect(find.text('Agenda'), findsWidgets);
    expect(find.text('Today'), findsNothing);
    expect(prefs.getString(languageKey), 'es');
    expect(told, ['en', 'es']);
    await closeApp(t);
  });

  test('El progreso de la IA sigue aunque no haya ninguna pantalla', () {
    final task = ModelTask();
    var changes = 0;
    task.addListener(() => changes++);
    task.begin('Preparando', canCancel: true);
    task.progress({'stage': 'download', 'done': 1, 'total': 4});
    expect(task.busy, isTrue);
    expect(task.stage, 'Descargando');
    expect(task.value, .25);
    appLanguage = 'en';
    task.progress({'stage': 'verify', 'done': 1, 'total': 4});
    expect(task.stage, 'Verifying');
    expect(task.value, isNull);
    task.end('sin espacio');
    expect(task.busy, isFalse);
    expect(task.error, 'sin espacio');
    expect(changes, 4);
  });
}
