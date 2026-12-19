import 'package:flutter_test/flutter_test.dart';
import 'package:lifequest/model.dart';

void main() {
  test('weekday month and date filters intersect', () {
    final q = Quest(
      id: '1',
      title: 'Test',
      start: '2026-01-01',
      frequency: 'repeat',
      months: [1, 6],
      weekdays: [1],
      monthDays: [1],
    );
    expect(q.due(DateTime(2026, 6, 1)), true);
    expect(q.due(DateTime(2026, 6, 8)), false);
    expect(q.due(DateTime(2026, 7, 1)), false);
  });
  test('winter crosses year', () {
    expect(Season.at(DateTime(2027, 1, 1)).id, 'T01');
    expect(Season.at(DateTime(2027, 3, 1)).id, 'T02');
  });
  test('completion is reversible', () {
    final g = Game();
    final d = DateTime(2026, 12, 9);
    final q = Quest(id: 'a', title: 'a', start: dayKey(d));
    g.quests.add(q);
    g.toggle(q, d);
    expect(g.xp, 25);
    expect(g.completeDay(d), true);
    g.toggle(q, d);
    expect(g.xp, 0);
  });
}
