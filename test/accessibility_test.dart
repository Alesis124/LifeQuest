import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/a11y.dart';
import 'package:lifequest/i18n.dart';
import 'package:lifequest/language.dart';
import 'package:lifequest/main.dart';
import 'package:lifequest/phone.dart';
import 'package:lifequest/showcase.dart';
import 'package:lifequest/achievements.dart';

import 'update091_test.dart' show closeApp;
import 'update092_test.dart' show mockPhone;

Widget app(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => appLanguage = languageNotifier.value = 'es');

  testWidgets('Las esperas, los errores y los títulos se anuncian', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(
      app(
        const Column(
          children: [
            Heading(Text('Amigos')),
            Announce(Text('Sin conexión')),
            LoadingBar(),
          ],
        ),
      ),
    );
    expect(
      t.getSemantics(find.text('Amigos')),
      isSemantics(label: 'Amigos', isHeader: true),
    );
    expect(
      t.getSemantics(find.text('Sin conexión')),
      isSemantics(label: 'Sin conexión', isLiveRegion: true),
    );
    expect(find.bySemanticsLabel('Cargando'), findsOneWidget);
    appLanguage = 'en';
    await t.pumpWidget(app(const LoadingCircle()));
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    handle.dispose();
  });

  testWidgets(
    'En las pantallas principales todo lo que se pulsa tiene nombre',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(393, 851);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final handle = t.ensureSemantics();
      mockPhone((_) async => null);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(appChannel, (c) async => null);
      const widgets = MethodChannel('home_widget');
      const events = MethodChannel('home_widget/updates');
      messenger.setMockMethodCallHandler(
        widgets,
        (c) async =>
            c.method == 'initiallyLaunchedFromHomeWidget' ? null : true,
      );
      messenger.setMockMethodCallHandler(events, (c) async => null);
      addTearDown(() {
        messenger.setMockMethodCallHandler(appChannel, null);
        messenger.setMockMethodCallHandler(widgets, null);
        messenger.setMockMethodCallHandler(events, null);
      });
      SharedPreferences.setMockInitialValues({languageKey: 'es'});
      final prefs = await SharedPreferences.getInstance();
      await t.pumpWidget(LifeQuest(prefs, local: true));
      await t.pumpAndSettle();
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      for (final icon in [
        Icons.calendar_month_outlined,
        Icons.edit_note_rounded,
        Icons.person_outline_rounded,
      ]) {
        await t.tap(find.byIcon(icon).last);
        await t.pumpAndSettle();
        await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      }
      handle.dispose();
      await closeApp(t);
    },
  );

  testWidgets('Los logros dicen si están conseguidos', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(
      app(
        Column(
          children: [
            BadgeArt(achievements.first, unlocked: true),
            BadgeArt(achievements.last, unlocked: false),
          ],
        ),
      ),
    );
    expect(find.bySemanticsLabel('Desbloqueado'), findsOneWidget);
    expect(find.bySemanticsLabel('Bloqueado'), findsOneWidget);
    handle.dispose();
  });
}
