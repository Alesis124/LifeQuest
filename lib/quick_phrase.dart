import 'model.dart';
import 'style.dart' show weekdays, capitalize;

/// Small offline grammar. Returns an editable proposal, never a saved task.
Quest? quickPhrase(String raw, DateTime today) {
  if (raw.runes.length > 16000 || raw.contains('\n')) return null;
  var s = raw
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceFirst(RegExp(r'\.$'), '');
  if (RegExp(
    r'[.?!¿¡;"/#]|(?:^|\s)(?:no|ni|quiz[aá]s?|si|salvo|menos|o|cuando|excepto|igual|pero|mejor|antes|despu[eé]s|aunque|puede|nunca|dudo|luego|tambi[eé]n|posiblemente|probablemente|sin|seg[uú]n|tal vez|a lo mejor|podr[ií]a|a ver|creo|ya|borrar|quitar|cancelar|eliminar|cambiar|mover|hecho|hice|pasado|cada dos|sobre)(?:\s|,|$)|pastilla|medicaci|medicamento|dosis|insulina|inyec|jarabe|antibi[oó]tico',
    caseSensitive: false,
  ).hasMatch(s))
    return null;
  var start = dateOnly(today);
  var time = '', frequency = 'once';
  final selected = <int>[];
  final h = RegExp(
    r'\ba (?:la|las) ([01]?\d|2[0-3]):([0-5]\d)(?: h)?(?= |$)',
    caseSensitive: false,
  ).firstMatch(s);
  if (h != null) {
    time = h[1]!.padLeft(2, '0') + ':' + h[2]!;
    s = s.replaceRange(h.start, h.end, ' ').trim();
  }
  final when = RegExp(
    r'\b(hoy|mañana|todos los d[ií]as|cada d[ií]a|de lunes a viernes|los fines de semana|a diario|(?:los|cada|el) (?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bados?|domingos?)(?:(?:, *| y )(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bados?|domingos?))*)(?=,| |$)',
    caseSensitive: false,
  ).firstMatch(s);
  if (when != null) {
    final w = when[1]!
        .toLowerCase()
        .replaceAll('miercoles', 'miércoles')
        .replaceAll('sabado', 'sábado');
    s = s.replaceRange(when.start, when.end, ' ').trim();
    if (w == 'mañana') {
      start = DateTime(start.year, start.month, start.day + 1);
    } else if (w != 'hoy') {
      if (w == 'los fines de semana') {
        selected.addAll([6, 7]);
      } else if (w == 'de lunes a viernes') {
        selected.addAll([1, 2, 3, 4, 5]);
      } else {
        for (var i = 0; i < 7; i++) {
          if (w.contains(weekdays[i])) selected.add(i + 1);
        }
      }
      if (w.startsWith('el ')) {
        if (selected.length != 1) return null;
        start = DateTime(
          start.year,
          start.month,
          start.day + (selected.single - start.weekday) % 7,
        );
        selected.clear();
      } else {
        frequency = 'repeat';
      }
    }
  }
  s = s.replaceAll(RegExp(r'\s+'), ' ').replaceFirst(RegExp('^, *'), '').trim();
  s = s
      .replaceFirst(
        RegExp(
          r'^(?:tengo que|debo|necesito|quiero|me toca|recu[eé]rdame|ap[uú]ntame|an[oó]tame|voy a) ',
          caseSensitive: false,
        ),
        '',
      )
      .trim();
  if (!RegExp(
        r'^(?:ir|[a-záéíóúüñ]+(?:ar|er|ir))(?:me|lo|la|le|se)?(?: |$)',
        caseSensitive: false,
      ).hasMatch(s) ||
      RegExp(
        r'[^a-záéíóúüñ ]|\b(?:las|por el|de|a)$',
        caseSensitive: false,
      ).hasMatch(s) ||
      RegExp(
        r'\b(?:y|e|hasta|entre|por la|a las|de la mañana|tarde|noche|hoy|mañana|manana|ayer|cada|diariamente|todos|todas|diario|lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bados?|domingos?|semana|mes|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre|durante|minutos?|horas?|fin de|a partir)\b',
        caseSensitive: false,
      ).hasMatch(s))
    return null;
  return Quest(
    id: '',
    title: capitalize(s),
    start: dayKey(start),
    frequency: frequency,
    time: time,
    weekdays: selected,
  );
}

/// Do not translate uncertain, sensitive or incomplete proposals into tasks.
Quest? editableProposal(Map row, String? date, DateTime today) {
  if (!['draft', 'confirmed'].contains(row['status']) || row['state'] != 'firm')
    return null;
  final info = row['details'] as Map? ?? {};
  if (info.entries.any((e) => e.value != null && e.value != false)) return null;
  final title = (row['title'] ?? '').toString().trim();
  if (title.isEmpty ||
      RegExp(
        r'pastilla|medicaci|medicamento|dosis|insulina|inyec|jarabe|antibi[oó]tico',
        caseSensitive: false,
      ).hasMatch(title))
    return null;
  final f = row['fields'] as Map? ?? {};
  if (f.keys.any(
    (k) => !['date', 'time', 'days', 'repeat', 'period'].contains(k),
  ))
    return null;
  List<String> values(String k) =>
      (f[k] as List? ?? []).map((s) => s.toString()).toList();
  final times = values('time'),
      dates = values('date'),
      repeat = values('repeat'),
      days = values('days').join(' ').toLowerCase();
  if (times.length > 1 ||
      dates.length > 1 ||
      dates.isNotEmpty && date == null ||
      values('period').isNotEmpty && times.isEmpty)
    return null;
  if (times.isNotEmpty &&
      !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(times.single))
    return null;
  final start = date ?? dayKey(today);
  if (DateTime.tryParse(start) == null ||
      dayKey(DateTime.parse(start)) != start ||
      start.compareTo(dayKey(today)) < 0)
    return null;
  final selected = [
    for (int i = 0; i < 7; i++)
      if (days.contains(weekdays[i]) ||
          days.contains(weekdays[i].replaceAll('é', 'e').replaceAll('á', 'a')))
        i + 1,
  ];
  if (days.isNotEmpty &&
      (selected.isEmpty ||
          RegExp(r'\b(?:a|hasta|menos|excepto|salvo)\b').hasMatch(days)))
    return null;
  if (repeat.any(
    (x) => ![
      'todos los días',
      'cada día',
      'diariamente',
      'a diario',
      if (selected.isNotEmpty) 'cada semana',
    ].contains(x.toLowerCase()),
  ))
    return null;
  return Quest(
    id: '',
    title: capitalize(title),
    start: start,
    time: times.isEmpty ? '' : times.single,
    frequency: selected.isNotEmpty || repeat.isNotEmpty ? 'repeat' : 'once',
    weekdays: selected,
  );
}

/// Keep intervals in the title because the editor only has one start time.
/// Conditions, uncertain dates, sensitive and alternative drafts stay in chat.
Quest? editable40(Map row, String? date, DateTime today) {
  final direct = editableProposal(row, date, today);
  if (direct != null) return direct;
  final f = Map.of(row['fields'] as Map? ?? {});
  final labels = <String>[];
  final details = Map.of(row['details'] as Map? ?? {});
  if (details['completed_occurrence'] != null &&
      date != null &&
      date.compareTo(dayKey(today)) > 0)
    details.remove('completed_occurrence');
  for (final key in ['duration', 'end_time']) {
    if (f[key] == null) continue;
    final values = f.remove(key);
    if (values is! List || values.length != 1) return null;
    final v = values.single.toString();
    if (key == 'duration') {
      final n = int.tryParse(v);
      if (n == null || n <= 0) return null;
      labels.add(n % 60 == 0 ? '${n ~/ 60} h' : '$n min');
    } else {
      if (!RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(v) ||
          f['time'] == null)
        return null;
      labels.add('hasta $v');
    }
  }
  final repeat = f['repeat'];
  if (repeat is List &&
      repeat.length == 1 &&
      const [
        'todas las mañanas',
        'cada mañana',
        'todas las tardes',
        'cada tarde',
        'cada noche',
        'todas las noches',
      ].contains(repeat.single.toString().toLowerCase())) {
    if (f['time'] == null) labels.add(repeat.single.toString());
    f['repeat'] = ['cada día'];
  }
  if (f['time'] == null && f['period'] is List) {
    final period = f.remove('period') as List;
    if (period.length != 1) return null;
    if (labels.isEmpty || !labels.last.contains('mañana'))
      labels.add(period.single.toString());
  }
  final q = editableProposal(
    {...row, 'fields': f, 'details': details},
    date,
    today,
  );
  if (q != null && labels.isNotEmpty)
    q.title = [q.title, ...labels].join(' · ');
  return q;
}
