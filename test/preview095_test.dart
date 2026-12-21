import 'package:flutter_test/flutter_test.dart';
import 'package:lifequest/preview.dart' show Preview;
import 'package:lifequest/spark.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('La demo aislada usa datos de ejemplo y responde al progreso', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 851);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(Preview(prefs));
    await t.pumpAndSettle();
    expect(find.text('1/3'), findsOneWidget);
    expect(find.byType(LiveFlame), findsOneWidget);
    for (final task in ['Caminar', 'Leer']) {
      await t.tap(find.text(task));
      await t.pumpAndSettle();
    }
    expect(find.text('3/3'), findsOneWidget);
    await t.tap(find.text('Ranking').last);
    await t.pumpAndSettle();
    expect(find.text('1.º de 4'), findsOneWidget);
    await t.tap(find.text('Mes'));
    await t.pumpAndSettle();
    expect(find.text('Compartes el primer puesto.'), findsOneWidget);
    await t.tap(find.text('Perfil').last);
    await t.pumpAndSettle();
    expect(find.text('Insignias de cierre'), findsNothing);
    expect(find.text('Mi código'), findsOneWidget);
    await t.tap(find.text('Añadir amigo'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '@demo_4');
    await t.tap(find.text('Enviar solicitud'));
    await t.pumpAndSettle();
    expect(
      find.textContaining('No se envían solicitudes reales'),
      findsOneWidget,
    );
    expect(prefs.getKeys(), isEmpty);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  });
}
