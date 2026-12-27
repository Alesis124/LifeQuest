import 'dart:convert';
import 'model.dart';
import 'i18n.dart';

typedef EventData = Map<String, dynamic>;

String clockText(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

DateTime eventDate(Map event) => DateTime.fromMillisecondsSinceEpoch(
  event['start'] as int,
  isUtc: event['all'] == true,
);

String eventTitle(Map e) {
  final t = (e['title'] as String? ?? '').trim();
  return t.isEmpty ? tr('Evento sin título', 'Untitled event') : t;
}

String eventStamp(Map event) =>
    jsonEncode([event['title'], event['start'], event['end'], event['all']]);

String questStamp(Quest q) =>
    jsonEncode([q.title, q.start, q.time, q.deadline]);

/// An all-day event is encoded as [00 UTC, 00 UTC) in the Calendar provider.
/// Timed events are calendar times in the user's phone time zone.
EventData asEvent(Quest q, {Map? previous}) {
  final d = DateTime.parse(q.start);
  final all = q.time.isEmpty;
  final a = all
      ? DateTime.utc(d.year, d.month, d.day)
      : DateTime.parse('${q.start}T${q.time}:00');
  if (!all && clockText(a) != q.time)
    throw FormatException(tr('Hora inexistente', 'Time does not exist'));
  var b = all
      ? a.add(const Duration(days: 1))
      : a.add(const Duration(minutes: 30));
  if (!all && q.deadline.isNotEmpty && q.deadline.compareTo(q.time) > 0) {
    b = DateTime.parse('${q.start}T${q.deadline}:00');
  } else if (!all && previous != null && previous['all'] == false) {
    final diff = previous['end'] - previous['start'];
    if (diff > 0 && diff <= 86400000) b = a.add(Duration(milliseconds: diff));
  }
  return {
    'title': q.title,
    'all': all,
    'start': a.millisecondsSinceEpoch,
    'end': b.millisecondsSinceEpoch,
  };
}

Quest asTask(Map e, {Quest? old, String? id}) {
  final start = eventDate(e);
  final end = DateTime.fromMillisecondsSinceEpoch(
    e['end'],
    isUtc: e['all'] == true,
  );
  final q = old != null
      ? Quest.fromJson(old.toJson())
      : Quest(id: id!, title: eventTitle(e), start: dayKey(start));
  q.title = eventTitle(e);
  q.start = dayKey(start);
  q.time = e['all'] == true ? '' : clockText(start);
  q.deadline =
      e['all'] == false && dayKey(start) == dayKey(end) && end.isAfter(start)
      ? clockText(end)
      : '';
  if (q.end.isNotEmpty && q.end.compareTo(q.start) < 0) q.end = q.start;
  (Game()..quests.add(q)).validate();
  return q;
}

enum Direction { none, fromGoogle, toGoogle, conflict, unavailable }

/// A link is between a single LifeQuest task and a single Google event.
/// The two snapshots may be different (e.g. Google requires an end time).
Direction direction(Map link, Quest? q, Map? event) {
  if (q == null ||
      event == null ||
      q.frequency != 'once' ||
      event['series'] == true ||
      event['other'] == true)
    return Direction.unavailable;
  final local = link['task'] != questStamp(q);
  final remote = link['remote'] != eventStamp(event);
  if (!local && !remote) return Direction.none;
  if (local && remote) return Direction.conflict;
  return local ? Direction.toGoogle : Direction.fromGoogle;
}

void applyRemote(Game g, Quest q, Map event) {
  final updated = asTask(event, old: q);
  if (updated.start != q.start) {
    final oldKey = '${q.id}@${q.start}';
    final newKey = '${q.id}@${updated.start}';
    if (g.completions.containsKey(oldKey) ||
        g.completions.containsKey(newKey) ||
        g.moved.containsKey(oldKey) ||
        g.checks.containsKey(newKey)) {
      throw FormatException(
        tr(
          'La tarea tiene actividad registrada.',
          'The task has recorded activity.',
        ),
      );
    }
    final checks = g.checks.remove(oldKey);
    if (checks != null) g.checks[newKey] = checks;
  }
  g.updateQuest(q, updated);
}
