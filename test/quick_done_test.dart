import 'package:flutter_test/flutter_test.dart';
import 'package:lifequest/integrations.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/quick_done.dart';
import 'package:lifequest/reminders.dart';

void main() {
  final day = DateTime(2026, 12, 20);
  Game game() => Game()
    ..quests.addAll([
      Quest(id: 'a', title: 'Leer', start: dayKey(day)),
      Quest(id: 'b', title: 'Comprar', start: dayKey(day), items: ['pan']),
    ]);
  Mark mark(String id, [DateTime? d]) =>
      (space: 'yo', id: id, day: dayKey(d ?? day));

  test('Las marcas completan una vez y se ignora lo que no se puede', () {
    final g = game();
    final marks = readMarks(
      writeMarks([
        mark('a'),
        mark('a'),
        mark('b'), // le falta una subtarea
        mark('no-existe'),
        mark('a', DateTime(2026, 12, 21)), // todavía no ha llegado
      ]),
    );
    expect(applyMarks(g, marks, day), [mark('a')]);
    expect(g.completions, hasLength(1));
    expect(applyMarks(g, marks, day), isEmpty);
    expect(readMarks('no es json'), isEmpty);
  });

  test('El widget conserva la fila marcada y no enseña títulos ocultos', () {
    final g = game();
    applyMarks(g, [mark('a')], day);
    List items(Map<String, dynamic> snapshot) =>
        snapshot['days'][dayKey(day)]['items'] as List;
    expect(items(QuestWidget.snapshot(g, day)), isEmpty);
    final rows = items(
      QuestWidget.snapshot(g, day, titles: true, marks: [mark('a')]),
    );
    expect(rows.map((r) => r['id']), ['a', 'b']);
    expect(rows.first['done'], isTrue);
    expect(rows.last['can'], isFalse);
  });

  test('La carga del botón «Hecho» guarda el día y la tarea', () {
    final done = Reminders.donePayload('lq:1:true:Europe/Madrid|2026-12-20|a');
    expect(done?.id, 'a');
    expect(done?.day, '2026-12-20');
    expect(Reminders.donePayload('lq:1:true:Europe/Madrid'), isNull);
  });
}
