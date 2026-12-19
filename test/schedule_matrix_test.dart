import 'package:flutter_test/flutter_test.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/quick_phrase.dart';

void main() {
  test('52 000 fechas, intervalos y combinaciones de calendario', () {
    var total = 0;
    for (final start in [
      DateTime(2024, 2, 28),
      DateTime(2026, 3, 28),
      DateTime(2026, 10, 24),
      DateTime(2026, 12, 31),
    ]) {
      for (final every in [1, 2, 3, 7, 14]) {
        for (final mask in [0, 1, 2, 3, 4]) {
          final q = Quest(
            id: 'matrix',
            title: 'Lectura',
            start: dayKey(start),
            frequency: 'interval',
            interval: every,
            end: dayKey(DateTime(start.year, start.month, start.day + 500)),
            weekdays: mask == 1 || mask == 4 ? [1, 2, 3, 4, 5] : [],
            months: mask == 2 || mask == 4 ? [1, 3, 6, 9, 12] : [],
            monthDays: mask == 3 || mask == 4 ? [1, 15, 28, 29, 30, 31] : [],
          );
          for (var offset = -8; offset < 512; offset++) {
            final utc = DateTime.utc(
              start.year,
              start.month,
              start.day,
            ).add(Duration(days: offset));
            final local = DateTime(utc.year, utc.month, utc.day);
            final valid =
                offset >= 0 &&
                offset <= 500 &&
                offset % every == 0 &&
                (!(mask == 1 || mask == 4) || utc.weekday <= 5) &&
                (!(mask == 2 || mask == 4) ||
                    utc.month == 1 ||
                    utc.month % 3 == 0) &&
                (!(mask == 3 || mask == 4) ||
                    utc.day == 1 ||
                    utc.day == 15 ||
                    utc.day >= 28);
            if (q.due(local) != valid)
              fail(
                'Fecha $local, inicio $start, intervalo $every, filtro $mask',
              );
            total++;
          }
        }
      }
    }
    expect(total, 52000);
  });
  test('50 400 frases simples sin red con 1 440 horas y cinco verbos', () {
    final start = DateTime(2026, 12, 31);
    final days = [
      'lunes',
      'martes',
      'miércoles',
      'jueves',
      'viernes',
      'sábado',
      'domingo',
    ];
    var total = 0;
    for (final verb in [
      'Ir al gimnasio',
      'Estudiar',
      'Comprar pan',
      'Regar las plantas',
      'Pasear al perro',
    ]) {
      for (var n = 0; n < 7; n++) {
        for (var minute = 0; minute < 1440; minute++) {
          final time =
              '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
          final raw = '$verb los ${days[n]} a las $time';
          final q = quickPhrase(raw, start);
          if (q == null ||
              q.time != time ||
              q.title != verb ||
              q.frequency != 'repeat' ||
              q.weekdays.length != 1 ||
              q.weekdays.single != n + 1)
            fail(raw);
          total++;
        }
      }
    }
    expect(total, 50400);
  });
}
