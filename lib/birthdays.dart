import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'calendar_memory.dart';
import 'model.dart';
import 'phone.dart';
import 'i18n.dart';

final _birthdayCalendar = RegExp(r'cumplea|birthday', caseSensitive: false);
bool isBirthdayCalendar(String label) => _birthdayCalendar.hasMatch(label);

const _word = r'(?:cumplea(?:ñ|n)os|cumple)';
final _before = RegExp(
  '^$_word(?![a-zñ])\\s*(?:de(?![a-zñ])|del(?![a-zñ])|[:\\-–—])?\\s*',
  caseSensitive: false,
);
final _after = RegExp(
  '(?:\\s+|\\s*[:\\-–—]\\s*)$_word\$',
  caseSensitive: false,
);
final _english = RegExp(
  r"(?:['’]s\s+birthday$|\s*[:\-–—]?\s*birthday$|^birthday\s+(?:of\s+|[:\-–—]\s*)?)",
  caseSensitive: false,
);
final _mine = RegExp(
  r'(?:feliz|happy|^mi\s|^my\s|(?:^|\s)m[ií]o$)',
  caseSensitive: false,
);

/// El nombre de quien cumple, o `null` si el evento no es un cumpleaños de
/// otra persona.
String? birthdayName(String title, {bool birthdayCalendar = false}) {
  var text = title
      .replaceAll(RegExp(r'\([^)]*\)'), '')
      // Tartas, globos y demás adornos.
      .replaceAll(
        RegExp(
          r'[^\p{L}\p{M}\p{N}\s.,:&+\-–—’'
          "'"
          r']',
          unicode: true,
        ),
        '',
      )
      .replaceAll(RegExp('[\uFE0F\u200D\u20E3]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      // «Cumple del abuelo» → «Felicitar al abuelo».
      .replaceFirst(
        RegExp('^$_word\\s+del\\s+', caseSensitive: false),
        'cumple de el ',
      );
  if (text.isEmpty || _mine.hasMatch(text)) return null;
  var found = false;
  for (final pattern in [_before, _after, _english]) {
    final next = text.replaceFirst(pattern, '').trim();
    if (next != text) {
      text = next;
      found = true;
      break;
    }
  }
  if (!found && !birthdayCalendar) return null;
  if (text.length < 2 || _mine.hasMatch(text)) return null;
  // «Cumple de la abuela» → «Felicitar a la abuela».
  text = text.replaceFirst(
    RegExp(r'^(?:de\s+|a\s+)', caseSensitive: false),
    '',
  );
  return text.length > 80 ? text.substring(0, 80) : text;
}

String birthdayTitle(String name) => name.startsWith('el ')
    ? tr(
        'Felicitar al ${name.substring(3)}',
        'Wish ${name.substring(3)} a happy birthday',
      )
    : tr('Felicitar a $name', 'Wish $name a happy birthday');

/// Identificador estable: el mismo cumpleaños no se crea dos veces.
String birthdayId(String name, DateTime day) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(name.toLowerCase())) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return 'bday-${dayKey(day)}-${hash.toRadixString(16)}';
}

/// Los cumpleaños de los próximos siete días en los calendarios elegidos.
Future<List<Quest>> upcomingBirthdays(
  SharedPreferences prefs,
  String space,
  DateTime now,
) async {
  if (!androidPhone || prefs.getBool(birthdaysKey(space)) == false) return [];
  final chosen = selectedCalendars(prefs, space);
  if (chosen.isEmpty) return [];
  final out = <String, Quest>{};
  try {
    final rows = List<Map>.from(
      await phone.invokeListMethod('calendars') ?? [],
    );
    for (final c in chosen) {
      final row = rows
          .where((r) => r['id'] == c['id'] && r['account'] == c['account'])
          .firstOrNull;
      if (row == null || row['available'] == false) continue;
      final events = List<Map>.from(
        await phone.invokeListMethod('day', {
              'calendar': row['id'],
              'account': row['account'],
              'start': DateTime(
                now.year,
                now.month,
                now.day,
              ).millisecondsSinceEpoch,
              'end': DateTime(
                now.year,
                now.month,
                now.day + 7,
              ).millisecondsSinceEpoch,
              'utc': DateTime.utc(
                now.year,
                now.month,
                now.day,
              ).millisecondsSinceEpoch,
              'utcEnd': DateTime.utc(
                now.year,
                now.month,
                now.day + 7,
              ).millisecondsSinceEpoch,
            }) ??
            [],
      );
      final special = isBirthdayCalendar('${row['label']}');
      for (final e in events) {
        // Un cumpleaños dura el día entero.
        if (e['all'] != true) continue;
        final date = DateTime.fromMillisecondsSinceEpoch(
          e['start'] as int,
          isUtc: true,
        );
        final day = DateTime(date.year, date.month, date.day);
        final ahead = dayDistance(DateTime(now.year, now.month, now.day), day);
        if (ahead < 0 || ahead >= 7) continue;
        final name = birthdayName(
          e['title'] as String? ?? '',
          birthdayCalendar: special,
        );
        if (name == null) continue;
        final id = birthdayId(name, day);
        out[id] = Quest(
          id: id,
          title: birthdayTitle(name),
          start: dayKey(day),
          // No rompe la racha si se te pasa.
          required: false,
        );
      }
    }
  } catch (_) {
    // Sin permiso o sin calendario: no se crea nada.
  }
  return out.values.toList();
}
