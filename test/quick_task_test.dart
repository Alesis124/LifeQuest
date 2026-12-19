import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifequest/main.dart';
import 'package:lifequest/model.dart';

void main() {
  testWidgets('a new task needs only its title', (tester) async {
    Quest? result;
    final date = DateTime(2026, 12, 9);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showDialog<Quest>(
                  context: context,
                  builder: (_) => QuestEditor(date: date),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Más opciones'), findsOneWidget);
    expect(find.text('Registro de medicación'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'Comprar pan');
    await tester.tap(find.text('Crear tarea'));
    await tester.pumpAndSettle();
    expect(result?.title, 'Comprar pan');
    expect(result?.start, '2026-12-09');
    expect(result?.frequency, 'once');
    expect(result?.xp, 25);
    expect(result?.time, '');
  });

  testWidgets('advanced options remain accessible', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: QuestEditor(date: DateTime(2026, 12, 9))),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('Repetir'), findsOneWidget);
  });
}
