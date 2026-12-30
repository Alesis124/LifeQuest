import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifequest/english_assistant.dart';

final pack = LanguagePack.parse(
  File('test/fixtures/en.json').readAsStringSync(),
);

/// Martes 29 de diciembre de 2026 a las 10:00.
final now = DateTime(2026, 12, 29, 10);

Suggestion one(String text) => understand(text, pack, now).single;

String shape(String text) {
  final q = one(text).quest!;
  return [
    q.title,
    q.start,
    q.end,
    q.frequency,
    if (q.frequency == 'interval') '${q.interval}',
    q.weekdays.join(),
    q.monthDays.join(),
    q.time,
    q.deadline,
  ].where((e) => e.isNotEmpty).join('|');
}

void main() {
  test('dates, times and repetitions', () {
    final cases = {
      'call mom tomorrow at 7': 'Call mom|2026-12-30|once|07:00',
      'Remind me to buy milk today': 'Buy milk|2026-12-29|once',
      'I have to submit the report by Friday':
          'Submit the report|2027-01-01|once',
      'can you remind me to water the plants every Monday and Thursday at 8am?':
          'Water the plants|2026-12-29|repeat|14|08:00',
      'go running every other day': 'Go running|2026-12-29|interval|2',
      'pay rent monthly on the 1st': 'Pay rent|2027-01-01|repeat|1',
      'dentist on 5th March at 4:30pm': 'Dentist|2027-03-05|once|16:30',
      'call Sam at quarter to 5 tomorrow': 'Call Sam|2026-12-30|once|16:45',
      'study from 5 to 7 tomorrow': 'Study|2026-12-30|once|17:00|19:00',
      'work from 9 to 5 every weekday':
          'Work|2026-12-29|repeat|12345|09:00|17:00',
      'on Friday evening at 8 dinner with Sam':
          'Dinner with Sam|2027-01-01|once|20:00',
      'walk the dog every day starting tomorrow until january 10':
          'Walk the dog|2026-12-30|2027-01-10|repeat',
      'monday through friday stretch at 7':
          'Stretch|2026-12-29|repeat|12345|07:00',
      'in two weeks renew the passport': 'Renew the passport|2027-01-12|once',
      'every other friday put out recycling':
          'Put out recycling|2027-01-01|interval|14',
      'send the slides before 5pm': 'Send the slides|2026-12-29|once|17:00',
      'pick up the kids from school tomorrow':
          'Pick up the kids from school|2026-12-30|once',
      'tomorrow don\'t forget to call mom': 'Call mom|2026-12-30|once',
      'turn the heating on at 6pm': 'Turn the heating on|2026-12-29|once|18:00',
      'wait until the paint dries':
          'Wait until the paint dries|2026-12-29|once',
      'book a hotel for 3 days': 'Book a hotel for 3 days|2026-12-29|once',
      'read for 30 minutes every night': 'Read · 30 min|2026-12-29|repeat',
      'pay the invoice on may 5': 'Pay the invoice|2027-05-05|once',
    };
    for (final entry in cases.entries) {
      expect(shape(entry.key), entry.value, reason: entry.key);
    }
  });

  test('when in doubt nothing is proposed', () {
    for (final text in [
      'take my pills at 8',
      'maybe go to the cinema on friday',
      'don\'t call Bob tomorrow',
      'cancel the dentist reminder',
      'what do I have to do today?',
      'call Bob on 3/5',
      'I called Bob yesterday',
      'clean every hour',
      'change the filter every 5 months',
      'exercise twice a week',
      'call mom monday or tuesday',
      'call mom on monday and tuesday',
      'meet Sam tomorrow at 5 at 6',
      'meeting on february 30',
      'meeting tomorrow at 25',
      'take the dog out every day until march',
      'today',
    ]) {
      final result = one(text);
      expect(result.quest, isNull, reason: text);
      expect(result.problem, isNotNull, reason: text);
    }
  });

  test('several tasks share a date only when they are chained', () {
    final chained = understand(
      'tomorrow call John and then buy milk',
      pack,
      now,
    );
    expect(chained.map((s) => s.quest!.start), ['2026-12-30', '2026-12-30']);
    final apart = understand('call mom tomorrow; feed the cat', pack, now);
    expect(apart.map((s) => s.quest!.start), ['2026-12-30', '2026-12-29']);
    expect(apart.map((s) => s.quest!.id).toSet(), hasLength(2));
    final polite = understand('Email Dr. Smith tomorrow.', pack, now);
    expect(polite.single.quest!.title, 'Email Dr. Smith');
  });

  test('limits and broken packs are refused', () {
    expect(understand('a' * (englishLimit + 1), pack, now), isEmpty);
    expect(
      understand(List.filled(50, 'feed the cat').join('\n'), pack, now),
      hasLength(englishTaskLimit),
    );
    for (final raw in ['{}', '[]', '{"format":1,"language":"en"}', 'no json']) {
      expect(() => LanguagePack.parse(raw), throwsFormatException);
    }
  });
}
