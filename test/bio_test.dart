import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifequest/identity.dart';
import 'package:lifequest/profile_summary.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/progress.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'Editar, guardar y quitar la biografía local sin mezclar cuentas',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        localProfileKey: jsonEncode({
          'name': 'Ana',
          'handle': 'ana12',
          'email': '',
        }),
        'lq-bio-uid': 'Otra cuenta',
      });
      final prefs = await SharedPreferences.getInstance();
      for (final next in ['Mi huerto y mi música 🎵', '']) {
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: AccountEdit(
              local: true,
              prefs: prefs,
              frame: Colors.transparent,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final field = find.byKey(const ValueKey('edit-bio'));
        expect(
          tester.widget<TextField>(field).controller!.text,
          storedBio(prefs),
        );
        await tester.enterText(field, next);
        final save = find.text('Guardar perfil');
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(storedBio(prefs), next);
        expect(storedBio(prefs, uid: 'uid'), 'Otra cuenta');
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProfileSummary(
                name: 'Ana',
                bio: '',
                localStore: prefs,
                career: Progress(0),
                pass: Progress(0),
                season: Season.at(DateTime(2026, 12, 21)),
                frame: Colors.transparent,
                streak: 0,
                completed: 0,
                onPass: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Biografía'), findsNothing);
      expect(find.text('Mi huerto y mi música 🎵'), findsNothing);
    },
  );
}
