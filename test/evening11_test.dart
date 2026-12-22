import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as data;
import 'package:timezone/timezone.dart' as tz;
import 'package:lifequest/model.dart';
import 'package:lifequest/reminders.dart';

void main() {
  data.initializeTimeZones();
  final zone = tz.getLocation('Europe/Madrid');
  final now = tz.TZDateTime(zone, 2026, 12, 22, 18);
  Quest task(
    String title, {
    bool required = true,
    bool medication = false,
    String time = '',
  }) => Quest(
    id: title,
    title: title,
    start: dayKey(now),
    required: required,
    medication: medication,
    time: time,
  );
  test('De ninguna a varias, una con nombre, ninguna pendiente y deshacer', () {
    final g = Game()
      ..quests.addAll([
        task('Leer'),
        task('Estudiar'),
        task('Lavar el coche'),
        task('Opcional', required: false),
      ]);
    Alert review() => reminderPlan(g, now).single;
    expect(review().when, tz.TZDateTime(zone, 2026, 12, 22, 22, 30));
    expect(review().body, contains('ninguna de las 3'));
    g.toggle(g.quests.first, now);
    expect(review().body, contains('faltan 2'));
    g.toggle(g.quests[1], now);
    expect(review().body, contains('«Lavar el coche»'));
    expect(
      reminderPlan(g, now, showTitle: false).single.body,
      isNot(contains('coche')),
    );
    g.toggle(g.quests[2], now);
    expect(reminderPlan(g, now), isEmpty);
    g.toggle(g.quests[0], now);
    expect(review().body, contains('«Leer»'));
  });
  test('Descanso, sin objetivos obligatorios y sin exponer medicación', () {
    final g = Game()..quests.add(task('Opcional', required: false));
    expect(reminderPlan(g, now), isEmpty);
    g.quests.add(task('Nombre privado', medication: true));
    final a = reminderPlan(g, now).single;
    expect(a.body, contains('una tarea'));
    expect(a.toString(), isNot(contains('privado')));
    expect(reminderPlan(g, now, review: false), isEmpty);
    expect(reminderPlan(g, now, reviewMinute: 18 * 60), isEmpty);
    expect(reminderPlan(g, now, reviewMinute: 17 * 60), isEmpty);
  });
  test('Respeta la hora elegida y evita dos avisos idénticos', () {
    final g = Game()..quests.add(task('Leer', time: '21:45'));
    final a = reminderPlan(g, now, reviewMinute: 21 * 60 + 45).single;
    expect(a.when, tz.TZDateTime(zone, 2026, 12, 22, 21, 45));
    expect(a.body, contains('«Leer»'));
    expect(reminderPlan(g, now, review: false).single.body, 'Leer');
  });
  test(
    'Recalcula tareas recurrentes para cada fecha y cada cambio de hora',
    () {
      final g = Game()
        ..quests.add(
          Quest(
            id: 'A',
            title: 'Leer',
            frequency: 'repeat',
            weekdays: [1, 3],
            start: dayKey(now),
          ),
        );
      final plan = reminderPlan(g, now);
      expect(plan, hasLength(60));
      expect(
        plan.every(
          (n) =>
              n.when.hour == 22 &&
              n.when.minute == 30 &&
              [1, 3].contains(n.when.weekday),
        ),
        isTrue,
      );
      expect(
        plan.first.when.timeZoneOffset,
        isNot(plan.last.when.timeZoneOffset),
      );
      g.toggle(g.quests.first, plan.first.when);
      expect(reminderPlan(g, now).first.when, plan[1].when);
    },
  );
}
