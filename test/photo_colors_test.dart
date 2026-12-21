import 'package:flutter_test/flutter_test.dart';
import 'package:lifequest/avatar.dart';
import 'package:lifequest/cosmetics.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/photo_colors.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Los colores y la transparencia se guardan en la partida', () {
    final g = Game();
    for (final id in ['auto', ...photoColors.keys]) {
      g.avatarRing = id;
      expect(Game.decode(g.encode()).avatarRing, id);
    }
    expect(ringColor('none'), Colors.transparent);
    expect(ringColor('id antiguo'), isNull);
  });
  testWidgets('Foto sin insignias y con cambio de color en directo', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    final g = Game();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (_, update) => Cosmetics(
                game: g,
                store: store,
                select: (v) => update(() {
                  g.avatarRing = v;
                }),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final id in ['mint', 'none', 'blue']) {
      final chip = find.byKey(ValueKey('ring-$id'));
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(
        tester.widget<ProfilePhoto>(find.byType(ProfilePhoto)).frameColor,
        ringColor(id),
      );
      expect(g.avatarRing, id);
    }
    expect(tester.takeException(), isNull);
    expect(g.claimed, isEmpty);
  });
  test('Una insignia previa sigue intacta', () {
    final g = Game();
    g.frame = 'T01|1|2026';
    g.claimed.add(g.frame);
    final old = Game.decode(g.encode());
    expect(old.avatarRing, isNull);
    expect(old.frame, g.frame);
    old.frame = 'default';
    old.avatarRing = 'none';
    expect(Game.decode(old.encode()).claimed, contains(g.frame));
  });
}
