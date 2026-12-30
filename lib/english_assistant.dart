/// Asistente sencillo en inglés: saca tareas con fecha, hora y repetición.
///
/// No es un modelo de IA. Son reglas que usan el vocabulario de un paquete que
/// se descarga aparte (ver `language_models.dart`). Todo ocurre en el móvil y
/// nada se guarda sin que la persona lo confirme. Ante la duda, no propone.
library;

import 'dart:convert';

import 'i18n.dart';
import 'model.dart';

const englishLimit = 16000;
const englishTaskLimit = 30;

/// Vocabulario descargado. Solo texto: nunca patrones ni código.
class LanguagePack {
  final Map<String, List<String>> lists;
  final Map<String, int> numbers, ordinals;
  final Map<String, String> parts;
  final List<List<String>> weekdays, months;
  LanguagePack._(
    this.lists,
    this.numbers,
    this.ordinals,
    this.parts,
    this.weekdays,
    this.months,
  );

  static const _listNames = [
    'prefixes',
    'today',
    'tonight',
    'tomorrow',
    'dayAfterTomorrow',
    'daily',
    'weekdayDays',
    'weekends',
    'weekly',
    'monthly',
    'yearly',
    'noon',
    'unsure',
    'negations',
    'manage',
    'managed',
    'medication',
    'questions',
  ];

  static LanguagePack parse(String raw) {
    Never bad() => throw const FormatException('pack');
    final data = jsonDecode(raw);
    if (data is! Map || data['format'] != 1 || data['language'] != 'en') bad();
    String word(Object? v) {
      if (v is! String || v.trim().isEmpty || v.length > 60) bad();
      return v.toLowerCase();
    }

    List<String> words(Object? v) {
      if (v is! List || v.isEmpty || v.length > 200) bad();
      return [for (final x in v) word(x)];
    }

    List<List<String>> groups(Object? v, int size) {
      if (v is! List || v.length != size) bad();
      return [for (final x in v) words(x)];
    }

    Map<String, int> values(Object? v, int top) {
      if (v is! Map || v.isEmpty || v.length > 200) bad();
      return {
        for (final e in v.entries)
          word(e.key): e.value is int && e.value >= 1 && e.value <= top
              ? e.value as int
              : bad(),
      };
    }

    final parts = data['parts'];
    if (parts is! Map || parts.isEmpty || parts.length > 20) bad();
    return LanguagePack._(
      {for (final name in _listNames) name: words(data[name])},
      values(data['numbers'], 100),
      values(data['ordinals'], 31),
      {
        for (final e in parts.entries)
          word(e.key): e.value == 'am' || e.value == 'pm'
              ? e.value as String
              : bad(),
      },
      groups(data['weekdays'], 7),
      groups(data['months'], 12),
    );
  }
}

/// Lo que se entendió de una frase: una tarea, o por qué no se propone.
class Suggestion {
  final String text;
  final Quest? quest;
  final String? problem;
  final List<String> notes;
  const Suggestion(
    this.text, {
    this.quest,
    this.problem,
    this.notes = const [],
  });
}

/// Divide el texto en tareas y propone cada una. No guarda nada.
List<Suggestion> understand(String input, LanguagePack pack, DateTime now) {
  if (input.length > englishLimit) return const [];
  final clean = input
      .replaceAll('’', "'")
      .replaceAll(RegExp(r'\ba\.m\.', caseSensitive: false), 'am')
      .replaceAll(RegExp(r'\bp\.m\.', caseSensitive: false), 'pm');
  final out = <Suggestion>[];
  DateTime? previous;
  var total = 0;
  for (final line in clean.split(
    RegExp(
      r'[\n;]+|(?<!\b(?:dr|mr|mrs|ms|st|vs)\.)(?<=[.!?])\s+',
      caseSensitive: false,
    ),
  )) {
    var carry = false;
    for (final piece in line.split(
      RegExp(r',?\s+and then\s+|,\s*then\s+', caseSensitive: false),
    )) {
      final text = piece.trim();
      if (text.replaceAll(RegExp(r'[\s.,!?-]'), '').isEmpty) continue;
      if (out.length >= englishTaskLimit) return out;
      final follows =
          carry || RegExp(r'^then\b', caseSensitive: false).hasMatch(text);
      final parser = _Parser(text, pack, now, follows ? previous : null);
      final s = parser.run(total++);
      previous = parser.day;
      carry = true;
      out.add(s);
    }
  }
  return out;
}

class _Problem implements Exception {
  final String message;
  _Problem(this.message);
}

class _Parser {
  final String original;
  final LanguagePack pack;
  final DateTime now, today;

  /// Fecha de la tarea anterior unida con «and then».
  final DateTime? inherited;
  final notes = <String>[];
  late String s;
  DateTime? day;
  String part = '';

  _Parser(this.original, this.pack, this.now, this.inherited)
    : today = dateOnly(now);

  Suggestion run(int index) {
    try {
      return _read(index);
    } on _Problem catch (e) {
      day = null;
      return Suggestion(original, problem: e.message);
    }
  }

  static String _any(Iterable<String> words) {
    final sorted = words.toList()..sort((a, b) => b.length - a.length);
    return '(?:${sorted.map((w) => RegExp.escape(w).replaceAll(' ', r'\s+')).join('|')})';
  }

  String _list(String name) => _any(pack.lists[name]!);

  RegExp _re(String body) =>
      RegExp('(?<![\\w\'])(?:$body)(?![\\w\'])', caseSensitive: false);

  bool _has(String body) => _re(body).hasMatch(s);

  /// Quita la primera coincidencia y la devuelve.
  RegExpMatch? _take(String body) {
    final m = _re(body).firstMatch(s);
    if (m != null) {
      s = '${s.substring(0, m.start)} ${s.substring(m.end)}'
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
    }
    return m;
  }

  String get _dayWords => _any(pack.weekdays.expand((w) => w));
  String get _monthWords => _any(pack.months.expand((m) => m));
  String get _numberWords => '(?:\\d{1,4}|${_any(pack.numbers.keys)})';
  String get _partWords => _any(pack.parts.keys);

  /// «on the 5th», «on the fifth».
  String get _dayNumber =>
      '(?:\\d{1,2}(?:st|nd|rd|th)|${_any(pack.ordinals.keys)})';

  /// Lo que viene justo después es una fecha.
  String get _dateNext =>
      '(?=\\s+(?:(?:on|the|this|next)\\s+)*'
      '(?:$_dayWords|${_list('tomorrow')}|${_list('today')}|'
      '${_list('tonight')}|${_list('dayAfterTomorrow')}|'
      '(?:$_monthWords)\\s+(?:the\\s+)?\\d|'
      '\\d{1,2}(?:st|nd|rd|th)?\\s+(?:of\\s+)?(?:$_monthWords)|'
      '\\d{1,2}(?:st|nd|rd|th)|20\\d\\d-|week(?:end)?|month|'
      'in\\s+(?:$_numberWords)\\s+(?:day|week|month)))';

  /// La fecha que empieza donde estaba [m], sin mirar más allá del siguiente
  /// «until», «starting» o «from».
  DateTime? _dateAt(RegExpMatch m) {
    final at = m.start < s.length ? m.start : s.length;
    final head = s.substring(0, at).trim();
    var rest = s.substring(at).trim(), tail = '';
    final next = RegExp(
      r'\s(?:until|till|through|starting|beginning|from)\s',
      caseSensitive: false,
    ).firstMatch(rest);
    if (next != null) {
      tail = rest.substring(next.start).trim();
      rest = rest.substring(0, next.start);
    }
    s = rest;
    final found = _date();
    s = '$head $s $tail'.replaceAll(RegExp(r'\s+'), ' ').trim();
    return found;
  }

  static String _spaced(String v) =>
      v.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  int _number(String v) => int.tryParse(v) ?? pack.numbers[_spaced(v)]!;

  int _ordinal(String v) =>
      pack.ordinals[_spaced(v)] ?? int.parse(v.replaceAll(RegExp(r'\D'), ''));

  int _weekday(String v) =>
      pack.weekdays.indexWhere((w) => w.contains(v.toLowerCase())) + 1;

  int _month(String v) =>
      pack.months.indexWhere((m) => m.contains(v.toLowerCase())) + 1;

  DateTime _plus(int days) =>
      DateTime(today.year, today.month, today.day + days);

  DateTime _monthsAhead(int n) {
    final first = DateTime(today.year, today.month + n);
    final last = DateTime(first.year, first.month + 1, 0).day;
    return DateTime(
      first.year,
      first.month,
      today.day < last ? today.day : last,
    );
  }

  static _Problem get _noDate =>
      _Problem(tr('Esa fecha no existe.', 'That date does not exist.'));

  /// La próxima vez que caiga ese día de ese mes.
  DateTime _yearly(int month, int number) {
    for (var y = today.year; y <= today.year + 4; y++) {
      final d = DateTime(y, month, number);
      if (d.month == month && d.day == number && !d.isBefore(today)) return d;
    }
    throw _noDate;
  }

  DateTime _monthDay(int number) {
    if (number >= 1 && number <= 31) {
      for (var i = 0; i <= 12; i++) {
        final d = DateTime(today.year, today.month + i, number);
        if (d.day == number && !d.isBefore(today)) return d;
      }
    }
    throw _noDate;
  }

  DateTime _nextWeekday(int weekday, {bool after = false}) {
    var n = (weekday - today.weekday) % 7;
    if (n == 0 && after) n = 7;
    return _plus(n);
  }

  /// Lee una fecha suelta y la quita del texto. `null` si no queda ninguna.
  DateTime? _date() {
    final p = '(?:\\s+($_partWords))?';
    void partOf(String? v) {
      if (v != null) part = pack.parts[v.toLowerCase()]!;
    }

    if (_take('(?:on\\s+)?${_list('dayAfterTomorrow')}$p') case final m?) {
      partOf(m[1]);
      return _plus(2);
    }
    if (_take(_list('tonight')) != null) {
      part = 'pm';
      return today;
    }
    if (_take('${_list('tomorrow')}$p') case final m?) {
      partOf(m[1]);
      return _plus(1);
    }
    if (_take('${_list('today')}$p') case final m?) {
      partOf(m[1]);
      return today;
    }
    if (_take('in\\s+($_numberWords)\\s+(day|week|month)s?(?:\\s+time)?')
        case final m?) {
      final n = _number(m[1]!);
      return switch (m[2]!.toLowerCase()) {
        'day' => _plus(n),
        'week' => _plus(7 * n),
        _ => _monthsAhead(n),
      };
    }
    if (_take('next\\s+(week|month)') case final m?) {
      final week = m[1]!.toLowerCase() == 'week';
      notes.add(
        week
            ? tr(
                '«Next week»: puesta dentro de siete días.',
                '"Next week": set to seven days from now.',
              )
            : tr(
                '«Next month»: puesta el mismo día del mes que viene.',
                '"Next month": set to the same day next month.',
              ),
      );
      return week ? _plus(7) : _monthsAhead(1);
    }
    if (_take('(?:on\\s+|at\\s+)?(this|next|the)\\s+weekend') case final m?) {
      notes.add(
        tr('Fin de semana: puesta el sábado.', 'Weekend: set to Saturday.'),
      );
      final saturday = _nextWeekday(6);
      return m[1]!.toLowerCase() == 'next' && today.weekday >= 6
          ? DateTime(saturday.year, saturday.month, saturday.day + 7)
          : saturday;
    }
    if (_take('(?:on\\s+)?(?:(next|this)\\s+)?($_dayWords)$p') case final m?) {
      partOf(m[3]);
      final next = m[1]?.toLowerCase() == 'next';
      final d = _nextWeekday(_weekday(m[2]!), after: next);
      if (next) {
        notes.add(
          tr(
            '«Next»: el primero que viene. Revisa la fecha.',
            '"Next": the first one coming up. Check the date.',
          ),
        );
      }
      return d;
    }
    final number = '(\\d{1,2})(?:st|nd|rd|th)?';
    const year = r'(?:,?\s+(20\d\d))?';
    DateTime full(int month, int number, String? y) {
      if (y == null) {
        final d = _yearly(month, number);
        if (d.year != today.year) {
          notes.add(tr('Es del año ${d.year}.', 'It is in ${d.year}.'));
        }
        return d;
      }
      final d = DateTime(int.parse(y), month, number);
      if (d.month != month || d.day != number) throw _noDate;
      return d;
    }

    if (_take(
          '(?:on\\s+)?(?:the\\s+)?$number\\s+(?:of\\s+)?($_monthWords)$year',
        )
        case final m?) {
      return full(_month(m[2]!), int.parse(m[1]!), m[3]);
    }
    if (_take('(?:on\\s+)?($_monthWords)\\s+(?:the\\s+)?$number$year')
        case final m?) {
      return full(_month(m[1]!), int.parse(m[2]!), m[3]);
    }
    if (_take(r'(?:on\s+)?(20\d\d)-(\d\d)-(\d\d)') case final m?) {
      return full(int.parse(m[2]!), int.parse(m[3]!), m[1]);
    }
    if (_take('on\\s+the\\s+($_dayNumber)') case final m?) {
      return _monthDay(_ordinal(m[1]!));
    }
    if (_has(r'\d{1,2}/\d{1,2}(?:/\d{2,4})?')) {
      throw _Problem(
        tr(
          'No sé si es día/mes o mes/día. Escribe el mes con letras.',
          'I cannot tell day/month from month/day. Write the month as a word.',
        ),
      );
    }
    return null;
  }

  Suggestion _read(int index) {
    s = original
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceFirst(RegExp(r'[.!]+$'), '');
    // «Can you remind me to…?» es una petición, no una pregunta.
    final prefix = RegExp(
      '^(?:${_list('prefixes')})(?![\\w\'])[\\s,:]*',
      caseSensitive: false,
    );
    var asked = false;
    void strip() {
      for (var m = prefix.firstMatch(s); m != null; m = prefix.firstMatch(s)) {
        asked = true;
        s = s.substring(m.end);
      }
    }

    strip();
    if (RegExp(
          '^(?:${_list('questions')})(?![\\w\'])',
          caseSensitive: false,
        ).hasMatch(s) ||
        !asked && s.endsWith('?')) {
      throw _Problem(
        tr(
          'Parece una pregunta. Aquí solo saco tareas.',
          'That looks like a question. I only pick out tasks here.',
        ),
      );
    }
    s = s.replaceFirst(RegExp(r'\?+$'), '').trim();
    if (_has(_list('medication'))) {
      throw _Problem(
        tr(
          'Las tareas de medicación se crean a mano, para que no haya errores.',
          'Medication tasks are created by hand, to avoid mistakes.',
        ),
      );
    }
    if (_has('yesterday|ago|last\\s+(?:week|month|year|night|$_dayWords)')) {
      throw _Problem(tr('Eso ya ha pasado.', 'That is in the past.'));
    }
    if (_has('next\\s+year|someday|some\\s+day|sometime')) {
      throw _Problem(tr('Falta una fecha concreta.', 'I need a precise date.'));
    }

    var title = '';
    int? spanDays;
    String spanText = '';
    if (_take('for\\s+($_numberWords)\\s+(day|week)s?') case final m?) {
      spanDays = _number(m[1]!) * (m[2]!.toLowerCase() == 'week' ? 7 : 1);
      spanText = m[0]!;
    }
    if (_take(
          'for\\s+(half\\s+an|$_numberWords)\\s+(minutes?|mins?|hours?|hrs?)',
        )
        case final m?) {
      final hours = m[2]!.toLowerCase().startsWith('h');
      final half = m[1]!.toLowerCase().startsWith('half');
      final n = half ? 30 : _number(m[1]!);
      title = ' · $n ${hours && !half ? 'h' : 'min'}';
    }

    // Horas. Van antes que las fechas para que «until 6» no parezca un día.
    String time = '', deadline = '';
    const clock = r'(\d{1,2})(?::([0-5]\d))?\s*(am|pm)?';
    final notDate =
        '(?!\\s*(?:st|nd|rd|th)\\b|\\s*[/-]\\d|\\s+(?:of\\s+)?(?:$_monthWords)(?![\\w\']))';
    final range = _take(
      'from\\s+$clock\\s*(?:to|until|till|-)\\s*$clock$notDate',
    );
    final limit = range == null
        ? _take(
            '(?:by|before|until|till|no\\s+later\\s+than)\\s+$clock$notDate',
          )
        : null;

    // Repetición.
    var frequency = 'once';
    var weekdays = <int>[], months = <int>[], monthDays = <int>[];
    var interval = 1;
    var weekly = false, monthly = false, yearly = false;
    int? everyMonths;
    DateTime? until, start;

    if (_take(
          '(?:starting(?:\\s+from|\\s+on)?|beginning(?:\\s+on)?|from)$_dateNext',
        )
        case final m?) {
      start = _dateAt(m);
    }
    // «monday through friday» es una repetición, no un final.
    if (_take('(?<!(?:$_dayWords)\\s)(?:until|till|through)$_dateNext')
        case final m?) {
      until = _dateAt(m);
      if (until == null) {
        throw _Problem(
          tr(
            'No entiendo hasta cuándo es.',
            'I do not understand until when it is.',
          ),
        );
      }
    }
    if (_take('(?:due(?:\\s+on)?|by|before|no\\s+later\\s+than)$_dateNext') !=
        null) {
      notes.add(
        tr('Fecha límite: la pongo ese día.', 'Due date: set to that day.'),
      );
    }

    if (_has(
      'twice\\s+(?:a|per)\\s+\\w+|hourly|'
      '(?:two|three|four|five|\\d+)\\s+times\\s+(?:a|per)\\s+(?:day|week|month|year)',
    )) {
      throw _Problem(
        tr(
          'Di qué días o crea una tarea por cada vez.',
          'Say which days, or create one task for each time.',
        ),
      );
    }

    final separator = r'(?:\s*,\s*(?:and\s+)?|\s+and\s+|\s*&\s*)';
    final dayList = '(?:$_dayWords)(?:$separator(?:$_dayWords))*';
    List<int> daysIn(String v) =>
        {for (final m in _re(_dayWords).allMatches(v)) _weekday(m[0]!)}.toList()
          ..sort();

    int? everyOther;
    if (_take('every\\s+other\\s+($_dayWords)') case final m?) {
      frequency = 'interval';
      interval = 14;
      everyOther = _weekday(m[1]!);
    } else if (_take('every\\s+other\\s+(day|week)') case final m?) {
      frequency = 'interval';
      interval = m[1]!.toLowerCase() == 'day' ? 2 : 14;
    } else if (_take('every\\s+($_numberWords)\\s+(day|week)s') case final m?) {
      frequency = 'interval';
      interval = _number(m[1]!) * (m[2]!.toLowerCase() == 'day' ? 1 : 7);
    } else if (_take('every\\s+($_numberWords)\\s+months') case final m?) {
      everyMonths = _number(m[1]!);
      if (everyMonths < 1 || 12 % everyMonths != 0) {
        throw _Problem(
          tr(
            'No puedo repetir cada $everyMonths meses.',
            'I cannot repeat every $everyMonths months.',
          ),
        );
      }
      monthly = true;
    } else if (_take(_list('weekdayDays')) != null) {
      frequency = 'repeat';
      weekdays = [1, 2, 3, 4, 5];
    } else if (_take(_list('weekends')) != null) {
      frequency = 'repeat';
      weekdays = [6, 7];
    } else if (_take('(?:every|each)\\s+($dayList)(?:\\s+($_partWords))?')
        case final m?) {
      frequency = 'repeat';
      weekdays = daysIn(m[1]!);
      if (m[2] != null) part = pack.parts[m[2]!.toLowerCase()]!;
    } else if (_re(
          '(?:on\\s+)?(?:$_dayWords)(?:$separator(?:$_dayWords))+',
        ).hasMatch(s) ||
        _has(_any(pack.weekdays.map((w) => w.last)))) {
      // «on Mondays», «Mondays and Thursdays». Sin plural no se sabe si es
      // una sola semana.
      final m = _take('(?:on\\s+)?($dayList)')!;
      final plural = _re(
        _any(pack.weekdays.map((w) => w.last)),
      ).hasMatch(m[1]!);
      if (!plural) {
        throw _Problem(
          tr(
            'Hay más de un día. Di «every Monday and Friday» o separa las tareas.',
            'There is more than one day. Say "every Monday and Friday" or split the tasks.',
          ),
        );
      }
      frequency = 'repeat';
      weekdays = daysIn(m[1]!);
    } else if (_take('(?:every|each)\\s+($_partWords)') case final m?) {
      frequency = 'repeat';
      part = pack.parts[m[1]!.toLowerCase()]!;
    } else if (_take(_list('daily')) != null) {
      frequency = 'repeat';
    } else if (_take(_list('weekly')) != null) {
      weekly = true;
    }

    // «On the 5th of every month», «monthly on the 5th».
    if (frequency == 'once' && !weekly) {
      final dom = '(?:on\\s+)?(?:the\\s+)?($_dayNumber)';
      final m =
          _take('$dom\\s+of\\s+(?:every|each)\\s+month') ??
          _take('(?:${_list('monthly')})\\s+on\\s+the\\s+($_dayNumber)') ??
          _take('on\\s+the\\s+($_dayNumber)\\s+(?:${_list('monthly')})');
      if (m != null) {
        monthly = true;
        final n = _ordinal(m[1]!);
        if (n < 1 || n > 31) throw _noDate;
        monthDays = [n];
      } else if (_take(_list('monthly')) != null) {
        monthly = true;
      } else if (_take(_list('yearly')) != null) {
        yearly = true;
      }
    }

    final date = _date();
    if (date != null) {
      if (start != null) throw _twoDates;
      start = date;
      if (_date() != null) throw _twoDates;
    }
    if (everyOther != null) start ??= _nextWeekday(everyOther);

    // Hora de inicio.
    int minutes(String h, String? m, String? half, {bool warn = true}) {
      var hour = int.parse(h);
      final minute = int.parse(m ?? '0');
      final suffix = (half ?? '').toLowerCase();
      if (hour > 23 || suffix.isNotEmpty && (hour < 1 || hour > 12)) {
        throw _Problem(tr('Esa hora no existe.', 'That time does not exist.'));
      }
      if (suffix == 'pm' || suffix == 'am') {
        hour = hour % 12 + (suffix == 'pm' ? 12 : 0);
      } else if (part == 'pm' && hour < 12) {
        hour += 12;
      } else if (part == 'am' && hour == 12) {
        hour = 0;
      } else if (part.isEmpty &&
          hour >= 1 &&
          hour <= 12 &&
          !h.startsWith('0')) {
        if (hour <= 6) hour += 12;
        if (warn) {
          notes.add(
            tr(
              'Comprueba la hora: no dice si es de mañana o de tarde.',
              'Check the time: it does not say am or pm.',
            ),
          );
        }
      }
      return hour * 60 + minute;
    }

    String clockText(int total) =>
        '${(total ~/ 60).toString().padLeft(2, '0')}:${(total % 60).toString().padLeft(2, '0')}';

    if (_take('(?:in\\s+the|at|this)\\s+($_partWords)') case final m?) {
      part = pack.parts[m[1]!.toLowerCase()]!;
    }
    if (range != null) {
      // «from 9 to 5»: el final va después del principio.
      var a = minutes(range[1]!, range[2], range[3] ?? range[6]);
      final b = minutes(range[4]!, range[5], range[6], warn: false);
      // «from 11 to 1pm»: el principio es de la mañana.
      if (a > b && range[3] == null && range[6] != null && a >= 720) a -= 720;
      var end = b;
      if (end <= a && range[6] == null && end < 720) end += 720;
      if (end <= a) throw _backwards;
      time = clockText(a);
      deadline = clockText(end);
    } else {
      final spoken = _any(
        pack.numbers.keys.where((k) => pack.numbers[k]! <= 12 && k.length > 2),
      );
      // «half past nine», «quarter to 5».
      final spokenTime = _take(
        '(?:at\\s+|around\\s+)?(half\\s+past|quarter\\s+past|quarter\\s+to)'
        '\\s+(\\d{1,2}|$spoken)(?:\\s*(am|pm))?',
      );
      if (spokenTime != null) {
        final words = _spaced(spokenTime[1]!);
        final hour = minutes('${_number(spokenTime[2]!)}', null, spokenTime[3]);
        final shift = words == 'half past'
            ? 30
            : words == 'quarter past'
            ? 15
            : -15;
        time = clockText((hour + shift) % 1440);
      }
      final m = spokenTime != null
          ? null
          : _take(
                  '(?:at\\s+|around\\s+)?(\\d{1,2})(?::([0-5]\\d))?\\s*(am|pm)',
                ) ??
                _take(
                  '(?:at\\s+|around\\s+)?([01]?\\d|2[0-3]):([0-5]\\d)\\s*(am|pm)?',
                ) ??
                _take(
                  '(?:at|around)\\s+(\\d{1,2})()(?:\\s*o\'clock)?()$notDate',
                );
      if (m != null) {
        time = clockText(
          minutes(m[1]!, m[2]?.isEmpty ?? true ? null : m[2], m[3]),
        );
      } else if (spokenTime != null) {
        // Ya está puesta.
      } else if (_take('(?:at|around)\\s+($spoken)(?:\\s+o\'clock)?')
          case final m?) {
        time = clockText(minutes('${_number(m[1]!)}', null, null));
      } else if (_take('(?:at\\s+|around\\s+)?${_list('noon')}') != null) {
        time = '12:00';
      }
    }
    if (limit != null) {
      deadline = clockText(minutes(limit[1]!, limit[2], limit[3]));
      if (time.isNotEmpty && deadline.compareTo(time) < 0) throw _backwards;
    }
    if (time.isNotEmpty &&
        _has(
          '(?:at|around)\\s+\\d{1,2}(?::\\d\\d)?|\\d{1,2}(?::\\d\\d)?\\s*(?:am|pm)',
        )) {
      throw _Problem(
        tr(
          'Veo más de una hora. Separa las tareas.',
          'I see more than one time. Split the tasks.',
        ),
      );
    }

    s = s.replaceFirst(RegExp(r'^[,:\- ]+'), '');
    strip();
    // Dudas y negaciones, ya sin las fechas (para que «May 5» no cuente).
    if (_has(
      'every\\s+(?:other|$_numberWords|$_dayWords|$_partWords|'
      'day|week|month|year|hour|minute)s?',
    )) {
      throw _Problem(
        tr(
          'No entiendo esa repetición. Créala a mano.',
          'I do not understand that repetition. Create it by hand.',
        ),
      );
    }
    if (_has(_list('negations'))) {
      throw _Problem(
        tr(
          'Suena a que no hay que hacerlo, así que no la propongo.',
          'It sounds like something not to do, so I am not proposing it.',
        ),
      );
    }
    if (_has('(?:until|till)\\s+(?:$_monthWords|the\\s+end)')) {
      throw _Problem(
        tr(
          'No entiendo hasta cuándo es.',
          'I do not understand until when it is.',
        ),
      );
    }
    if (_has(_list('unsure'))) {
      throw _Problem(
        tr(
          'Parece que no está decidido. Escríbela como algo seguro.',
          'It seems undecided. Write it as something certain.',
        ),
      );
    }
    if (_has(
      '(?:${_list('manage')})\\s+(?:(?:the|my|that|this|a)\\s+)?(?:\\w+\\s+)?${_list('managed')}',
    )) {
      throw _Problem(
        tr(
          'No puedo cambiar ni borrar tareas. Hazlo en la lista.',
          'I cannot change or delete tasks. Do it in the list.',
        ),
      );
    }

    var name = s
        .replaceAll(RegExp(r'\s+([,.])'), r'$1')
        .replaceAll(RegExp(r',{2,}'), ',')
        .trim();
    final edge = RegExp(
      r"^(?:and|then|also|to)\s+|^[,:\- ]+|(?:^|\s+)(?:and|for|starting|every|each)$|[,:\- ]+$",
      caseSensitive: false,
    );
    while (edge.hasMatch(name)) {
      name = name.replaceFirst(edge, '').trim();
    }
    if (!RegExp(r'[a-zA-Z]{2}').hasMatch(name)) {
      throw _Problem(
        tr('No veo qué hay que hacer.', 'I cannot find what to do.'),
      );
    }
    name = name[0].toUpperCase() + name.substring(1) + title;
    if (name.length > 512) name = name.substring(0, 512);

    var first = start ?? inherited ?? today;
    if (start == null && inherited != null && inherited != today) {
      notes.add(
        tr('El mismo día que la anterior.', 'Same day as the one before.'),
      );
    }
    if (weekly) {
      frequency = 'repeat';
      weekdays = [first.weekday];
    }
    if (monthly) {
      frequency = 'repeat';
      if (monthDays.isEmpty) monthDays = [first.day];
      if (start == null) first = _monthDay(monthDays.single);
      if (everyMonths != null && everyMonths > 1) {
        months = [
          for (var m = first.month; m < first.month + 12; m += everyMonths)
            (m - 1) % 12 + 1,
        ]..sort();
      }
      final lacking =
          (months.isEmpty ? List.generate(12, (i) => i + 1) : months).any(
            (m) => DateTime(2027, m, monthDays.single).month != m,
          );
      if (lacking) {
        notes.add(
          tr(
            'Los meses sin día ${monthDays.single} se saltan.',
            'Months without day ${monthDays.single} are skipped.',
          ),
        );
      }
    }
    if (yearly) {
      frequency = 'repeat';
      months = [first.month];
      monthDays = [first.day];
    }
    if (interval < 1 || interval > 1000000) throw _noDate;
    if (first.isBefore(today)) {
      throw _Problem(tr('Eso ya ha pasado.', 'That is in the past.'));
    }
    if (spanDays != null) {
      if (spanDays < 1 || spanDays > 3660) throw _noDate;
      if (frequency == 'once') {
        // «book a room for 3 days»: es parte del nombre, no una repetición.
        name = '$name $spanText';
      } else {
        until ??= DateTime(first.year, first.month, first.day + spanDays - 1);
      }
    }
    if (until != null) {
      if (frequency == 'once') {
        frequency = 'repeat';
        notes.add(
          tr(
            'Se repite cada día hasta esa fecha.',
            'Repeats every day until that date.',
          ),
        );
      }
      if (until.isBefore(first)) throw _backwards;
    }
    day = first;
    final quest = Quest(
      id: '${now.microsecondsSinceEpoch + index}',
      title: name,
      start: dayKey(first),
      end: until == null ? '' : dayKey(until),
      frequency: frequency,
      time: time,
      deadline: deadline,
      weekdays: weekdays,
      months: months,
      monthDays: monthDays,
      interval: interval,
    );
    final nowText = clockText(now.hour * 60 + now.minute);
    if (quest.due(today) && time.isNotEmpty && time.compareTo(nowText) < 0) {
      notes.add(
        tr('Esa hora ya ha pasado hoy.', 'That time has already passed today.'),
      );
    }
    return Suggestion(original, notes: notes, quest: quest);
  }

  static _Problem get _twoDates => _Problem(
    tr(
      'Veo más de una fecha. Separa las tareas.',
      'I see more than one date. Split the tasks.',
    ),
  );

  static _Problem get _backwards => _Problem(
    tr(
      'El final queda antes del principio.',
      'The end is before the beginning.',
    ),
  );
}
