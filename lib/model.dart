import 'dart:convert';
import 'i18n.dart';

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
int dayDistance(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

class Quest {
  String id, title, start, end, frequency, time, deadline, category;
  List<int> weekdays, months, monthDays;
  int interval, xp;
  bool required, medication;
  List<String> items;
  Quest({
    required this.id,
    required this.title,
    required this.start,
    this.end = '',
    this.frequency = 'once',
    this.time = '',
    this.deadline = '',
    this.category = 'Personal',
    this.weekdays = const [],
    this.months = const [],
    this.monthDays = const [],
    this.interval = 1,
    this.xp = 25,
    this.required = true,
    this.medication = false,
    this.items = const [],
  });
  bool due(DateTime d) {
    final key = dayKey(d);
    if (key.compareTo(start) < 0 || (end.isNotEmpty && key.compareTo(end) > 0))
      return false;
    if (frequency == 'once') return key == start;
    if (months.isNotEmpty && !months.contains(d.month)) return false;
    if (weekdays.isNotEmpty && !weekdays.contains(d.weekday)) return false;
    if (monthDays.isNotEmpty && !monthDays.contains(d.day)) return false;
    final n = dayDistance(DateTime.parse(start), d);
    return frequency != 'interval' || (interval > 0 && n % interval == 0);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'start': start,
    'end': end,
    'frequency': frequency,
    'time': time,
    'deadline': deadline,
    'category': category,
    'weekdays': weekdays,
    'months': months,
    'monthDays': monthDays,
    'interval': interval,
    'xp': xp,
    'required': required,
    'medication': medication,
    'items': items,
  };
  factory Quest.fromJson(Map<String, dynamic> j) => Quest(
    id: j['id'],
    title: j['title'],
    start: j['start'],
    end: j['end'] ?? '',
    frequency: j['frequency'] ?? 'once',
    time: j['time'] ?? '',
    deadline: j['deadline'] ?? '',
    category: j['category'] ?? 'Personal',
    weekdays: List<int>.from(j['weekdays'] ?? []),
    months: List<int>.from(j['months'] ?? []),
    monthDays: List<int>.from(j['monthDays'] ?? []),
    interval: j['interval'] ?? 1,
    xp: j['xp'] ?? 25,
    required: j['required'] ?? true,
    medication: j['medication'] ?? false,
    items: List<String>.from(j['items'] ?? []),
  );
}

/// Un protector por cada siete días cumplidos, hasta dos. Cubre solo el día
/// que falles: la racha se mantiene, pero ese día no suma.
const shieldEvery = 7, shieldMax = 2;

/// Los fallos anteriores a esta fecha rompen la racha como siempre.
const shieldsSince = '2026-12-26';

class StreakRun {
  final int days, shields, toNext;

  /// Días que un protector ha salvado.
  final Set<String> saved;
  const StreakRun(this.days, this.shields, this.toNext, this.saved);
}

class Season {
  final DateTime start, end;
  final int number;
  final String name;
  Season(this.start, this.end, this.number, this.name);
  String get id => 'T${number.toString().padLeft(2, '0')}';
  String get year => start.year == end.year
      ? '${start.year}'
      : '${start.year}–${end.year.toString().substring(2)}';
  int daysLeft(DateTime now) => dayDistance(dateOnly(now), end);
  String remaining(DateTime now) => switch (daysLeft(now)) {
    <= 0 => tr('Último día del pase', 'Last day of the pass'),
    1 => tr('Queda 1 día', '1 day left'),
    final n => tr('Quedan $n días', '$n days left'),
  };
  factory Season.at(DateTime d) {
    final y = d.month < 3 ? d.year - 1 : d.year;
    final m = d.month < 3 || d.month == 12
        ? 12
        : d.month < 6
        ? 3
        : d.month < 9
        ? 6
        : 9;
    final start = DateTime(y, m, 1);
    final n =
        (y - 2026) * 4 +
        (m == 12
            ? 1
            : m == 3
            ? -2
            : m == 6
            ? -1
            : 0);
    return Season(
      start,
      DateTime(y, m + 3, 0),
      n,
      m == 12
          ? 'Winter Ascension'
          : m == 3
          ? 'Spring Rebirth'
          : m == 6
          ? 'Solar Triumph'
          : 'Autumn Legacy',
    );
  }
}

List<String> get ranks => [
  tr('Bronce', 'Bronze'),
  tr('Plata', 'Silver'),
  tr('Oro', 'Gold'),
  tr('Platino', 'Platinum'),
  tr('Diamante', 'Diamond'),
  tr('Maestro', 'Master'),
  tr('Gran maestro', 'Grandmaster'),
  tr('Élite', 'Elite'),
  tr('Leyenda', 'Legend'),
];
const thresholds = [1, 10, 20, 30, 40, 50, 65, 80, 100];
int rankIndex(int level) {
  var r = 0;
  for (var i = 0; i < thresholds.length; i++) {
    if (level >= thresholds[i]) r = i;
  }
  return r;
}

/// Lo que el perfil enseña: logros ganados y elegidos, y pases anteriores.
class Showcase {
  Set<String> earned = {};
  List<String>? pinned; // null: los primeros conseguidos
  bool hideAchievements = false;
  List<String>? passes; // inicio de cada temporada, en el orden elegido
  bool get isEmpty =>
      earned.isEmpty && pinned == null && !hideAchievements && passes == null;
  Map<String, dynamic> toJson() => {
    if (earned.isNotEmpty) 'earned': earned.toList()..sort(),
    if (pinned != null) 'pinned': pinned,
    if (hideAchievements) 'hideAchievements': true,
    if (passes != null) 'passes': passes,
  };
  static Showcase fromJson(Object? j) {
    final out = Showcase();
    if (j is! Map) return out;
    List<String>? texts(Object? v) =>
        v is List ? v.whereType<String>().toList() : null;
    out.earned = {...?texts(j['earned'])};
    out.pinned = texts(j['pinned']);
    out.hideAchievements = j['hideAchievements'] == true;
    out.passes = texts(j['passes']);
    return out;
  }
}

class Game {
  List<Quest> quests = [];
  Map<String, Map<String, dynamic>> completions = {};
  Map<String, String> moved = {};
  Map<String, List<int>> checks = {};
  List<String> notes = [];
  // Only for lossless round trips through older clients and server snapshots.
  Set<String> _oldPasses = {};
  Set<String> claimed = {};
  String frame = 'default'; // Legacy season colour, retained for older clients.
  String? avatarRing;
  Showcase showcase = Showcase();
  int _oldSpent = 0;
  String key(Quest q, DateTime d) => '${q.id}@${dayKey(d)}';
  List<Quest> due(DateTime d) {
    final date = dayKey(d),
        arrivals = {
          for (final e in moved.entries)
            if (e.value == dayKey(d)) e.key.split('@').first,
        };
    final out = quests
        .where(
          (q) =>
              !moved.containsKey('${q.id}@$date') &&
              (q.due(d) || arrivals.contains(q.id)),
        )
        .toList();
    out.sort((a, b) {
      if (done(a, d) != done(b, d)) return done(a, d) ? 1 : -1;
      final t = (a.time.isEmpty ? '99:99' : a.time).compareTo(
        b.time.isEmpty ? '99:99' : b.time,
      );
      return t == 0 ? a.id.compareTo(b.id) : t;
    });
    return out;
  }

  bool checked(Quest q, DateTime d) => q.items.asMap().keys.every(
    (i) => checks[key(q, d)]?.contains(i) ?? false,
  );
  bool moveTo(Quest q, DateTime d, DateTime target) {
    if (!due(d).contains(q) ||
        q.medication ||
        done(q, d) ||
        !target.isAfter(d) ||
        q.due(target) ||
        done(q, target) ||
        due(target).contains(q) ||
        moved.containsKey(key(q, target)))
      return false;
    var origin = key(q, d);
    for (final e in moved.entries) {
      if (e.key.startsWith('${q.id}@') && e.value == dayKey(d)) {
        origin = e.key;
        break;
      }
    }
    moved[origin] = dayKey(target);
    final list = checks.remove(key(q, d));
    if (list != null) checks[key(q, target)] = list;
    return true;
  }

  void updateQuest(Quest old, Quest next) {
    final i = quests.indexOf(old);
    if (i < 0 || next.id != old.id) return;
    quests[i] = next;
    if (jsonEncode(old.items) != jsonEncode(next.items)) {
      checks.removeWhere(
        (k, v) => k.startsWith('${old.id}@') && !completions.containsKey(k),
      );
    }
  }

  void setChecked(Quest q, DateTime d, int i, bool value) {
    if (i < 0 || i >= q.items.length || !due(d).contains(q)) return;
    final k = key(q, d), list = {...?checks[k]};
    if (value) {
      list.add(i);
    } else {
      list.remove(i);
      completions.remove(k);
    }
    if (list.isEmpty) {
      checks.remove(k);
    } else {
      checks[k] = list.toList()..sort();
    }
  }

  bool done(Quest q, DateTime d) => completions.containsKey(key(q, d));
  void toggle(Quest q, DateTime d) {
    final k = key(q, d);
    if (done(q, d)) {
      completions.remove(k);
    } else if (due(d).contains(q) && checked(q, d)) {
      completions[k] = {
        'date': dayKey(d),
        'at': DateTime.now().toIso8601String(),
        'xp': q.xp,
      };
    }
  }

  int xpBetween(DateTime a, DateTime b) => completions.values
      .where(
        (v) =>
            v['date'].compareTo(dayKey(a)) >= 0 &&
            v['date'].compareTo(dayKey(b)) <= 0,
      )
      .fold(0, (s, v) => s + (v['xp'] as int));
  int get xp => completions.values.fold(0, (s, v) => s + (v['xp'] as int));
  bool completeDay(DateTime d) {
    final scheduled = due(d).where((q) => q.required).toList();
    return scheduled.isNotEmpty && scheduled.every((q) => done(q, d));
  }

  bool rest(DateTime d) => !due(d).any((q) => q.required);
  int streak(DateTime now) => run(now).days;

  /// La racha y sus protectores salen del historial: no se guarda nada aparte,
  /// así que no hay nada que sincronizar.
  StreakRun run(DateTime now) {
    final today = dateOnly(now), todayKey = dayKey(today);
    String? first;
    for (final v in completions.values) {
      final date = v['date'] as String;
      if (first == null || date.compareTo(first) < 0) first = date;
    }
    final saved = <String>{};
    if (first == null) return StreakRun(0, 0, shieldEvery, saved);
    final byId = {for (final q in quests) q.id: q};
    final once = <String, List<Quest>>{}, repeating = <Quest>[];
    for (final q in quests) {
      if (q.frequency == 'once') {
        (once[q.start] ??= []).add(q);
      } else {
        repeating.add(q);
      }
    }
    final arrivals = <String, List<Quest>>{};
    for (final e in moved.entries) {
      final q = byId[e.key.split('@').first];
      if (q != null) (arrivals[e.value] ??= []).add(q);
    }
    var days = 0, shields = 0, since = 0;
    final oldest = DateTime(today.year - 10, today.month, today.day);
    var d = dateOnly(DateTime.parse(first));
    if (d.isBefore(oldest)) d = oldest;
    for (; !d.isAfter(today); d = DateTime(d.year, d.month, d.day + 1)) {
      final date = dayKey(d);
      var required = 0, missing = 0;
      for (final q in <Quest>{
        ...?once[date],
        for (final q in repeating)
          if (q.due(d)) q,
        ...?arrivals[date],
      }) {
        final k = '${q.id}@$date';
        if (!q.required || moved.containsKey(k)) continue;
        if (q.frequency == 'once' &&
            !q.due(d) &&
            !(arrivals[date]?.contains(q) ?? false))
          continue;
        required++;
        if (!completions.containsKey(k)) missing++;
      }
      // Día de descanso: ni suma ni rompe.
      if (required == 0) continue;
      if (missing == 0) {
        days++;
        if (++since == shieldEvery) {
          since = 0;
          if (shields < shieldMax) shields++;
        }
      } else if (date == todayKey) {
        break;
      } else if (days > 0 && shields > 0 && date.compareTo(shieldsSince) >= 0) {
        shields--;
        saved.add(date);
      } else {
        days = shields = since = 0;
      }
    }
    return StreakRun(days, shields, shieldEvery - since, saved);
  }

  Set<String> get completedDays => completions.values
      .map((v) => v['date'] as String)
      .toSet()
      .where((d) => completeDay(DateTime.parse(d)))
      .toSet();

  int get bestDay {
    final totals = <String, int>{};
    for (final v in completions.values) {
      final d = v['date'] as String;
      totals[d] = (totals[d] ?? 0) + (v['xp'] as int);
    }
    return totals.values.fold(0, (a, b) => a > b ? a : b);
  }

  String encode() => jsonEncode(toMap());
  Map<String, dynamic> toMap() => {
    'quests': quests.map((q) => q.toJson()).toList(),
    'completions': completions,
    'moved': moved,
    'checks': checks,
    'notes': notes,
    'passes': _oldPasses.toList(),
    'claimed': claimed.toList(),
    'spent': _oldSpent,
    'frame': frame,
    if (avatarRing != null) 'avatarRing': avatarRing,
    if (!showcase.isEmpty) 'showcase': showcase.toJson(),
  };
  factory Game.decode(String s) =>
      Game.fromMap(jsonDecode(s) as Map<String, dynamic>);
  factory Game.fromMap(Map<String, dynamic> j) {
    final g = Game();
    g.quests = (j['quests'] as List)
        .map((q) => Quest.fromJson(Map<String, dynamic>.from(q)))
        .toList();
    g.completions = (j['completions'] as Map).map(
      (k, v) => MapEntry(k.toString(), Map<String, dynamic>.from(v)),
    );
    g.moved = Map<String, String>.from(j['moved'] ?? {});
    g.checks = (j['checks'] as Map? ?? {}).map(
      (k, v) => MapEntry(k.toString(), List<int>.from(v)),
    );
    g.notes = List<String>.from(j['notes'] ?? []);
    g._oldPasses = Set<String>.from(j['passes'] ?? []);
    g.claimed = Set<String>.from(j['claimed'] ?? []);
    g._oldSpent = j['spent'] ?? 0;
    g.frame = j['frame'] ?? 'default';
    g.showcase = Showcase.fromJson(j['showcase']);
    final ring = j['avatarRing'];
    if (ring is String && ring.length <= 16) g.avatarRing = ring;
    g.validate();
    return g;
  }
  void validate() {
    bool valid(String s) {
      final d = DateTime.tryParse(s);
      return d != null &&
          s.length == 10 &&
          dayKey(d) == s &&
          d.year >= 1900 &&
          d.year <= 2200;
    }

    bool clock(String s) =>
        s.isEmpty || RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(s);
    final ids = <String>{};
    for (final q in quests) {
      if (q.id.isEmpty ||
          q.id.contains('@') ||
          !ids.add(q.id) ||
          q.title.trim().isEmpty ||
          q.title.length > 512 ||
          !valid(q.start) ||
          q.end != '' && (!valid(q.end) || q.end.compareTo(q.start) < 0) ||
          !clock(q.time) ||
          !clock(q.deadline) ||
          !['once', 'interval', 'repeat'].contains(q.frequency) ||
          q.interval < 1 ||
          q.xp < 0 ||
          q.xp > 100000 ||
          q.weekdays.any((n) => n < 1 || n > 7) ||
          q.months.any((n) => n < 1 || n > 12) ||
          q.monthDays.any((n) => n < 1 || n > 31))
        throw FormatException(tr('Tarea dañada', 'Damaged task'));
    }
    bool keyValid(String k) =>
        k.split('@').length == 2 && valid(k.split('@').last);
    for (final e in completions.entries) {
      final v = e.value;
      if (!keyValid(e.key) ||
          v['date'] != e.key.split('@').last ||
          v['xp'] is! int ||
          v['xp'] < 0 ||
          v['xp'] > 100000)
        throw FormatException(tr('Registro dañado', 'Damaged record'));
    }
    for (final e in moved.entries) {
      if (!keyValid(e.key) || !valid(e.value))
        throw FormatException(tr('Traslado dañado', 'Damaged move'));
    }
    for (final k in checks.keys) {
      if (!keyValid(k))
        throw FormatException(tr('Subtarea dañada', 'Damaged subtask'));
    }
    if (_oldSpent < 0 ||
        claimed.any(
          (v) => !RegExp(r'^T-?\d+\|[0-8]\|\d{4}(?:–\d\d)?$').hasMatch(v),
        ) ||
        frame != 'default' && !claimed.contains(frame))
      throw FormatException(tr('Perfil dañado', 'Damaged profile'));
  }

  Game();
}
