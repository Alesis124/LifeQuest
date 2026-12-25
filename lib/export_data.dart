import 'dart:convert';

import 'model.dart';
import 'note_data.dart';

/// Separado por punto y coma y con marca UTF-8, que es como Excel en español
/// abre un CSV sin estropear tildes ni columnas.
String csvTable(List<List<Object?>> rows) {
  String cell(Object? value) {
    if (value == null) return '';
    var text = value is bool ? (value ? 'Sí' : 'No') : value.toString();
    // Un texto escrito por el usuario no debe ejecutarse como fórmula.
    if (value is String && RegExp(r'^(?:[=@\t\r]|[+\-])').hasMatch(text))
      text = '\t$text';
    return text.contains(RegExp(r'[;"\n\r\t]'))
        ? '"${text.replaceAll('"', '""')}"'
        : text;
  }

  return '\uFEFF${rows.map((r) => r.map(cell).join(';')).join('\r\n')}\r\n';
}

const _days = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _frequency = {
  'once': 'Una vez',
  'repeat': 'Repetida',
  'interval': 'Cada varios días',
};

String tasksCsv(Game g) => csvTable([
  [
    'Tarea',
    'Categoría',
    'Inicio',
    'Fin',
    'Repetición',
    'Días de la semana',
    'Meses',
    'Días del mes',
    'Cada (días)',
    'Hora',
    'Hora límite',
    'XP',
    'Obligatoria',
    'Medicación',
    'Subtareas',
  ],
  for (final q in g.quests)
    [
      q.title,
      q.category,
      q.start,
      q.end,
      _frequency[q.frequency] ?? q.frequency,
      q.weekdays
          .where((d) => d >= 1 && d <= 7)
          .map((d) => _days[d - 1])
          .join(', '),
      q.months.join(', '),
      q.monthDays.join(', '),
      q.frequency == 'interval' ? q.interval : null,
      q.time,
      q.deadline,
      q.xp,
      q.required,
      q.medication,
      q.items.join('\n'),
    ],
]);

String historyCsv(Game g) {
  final quests = {for (final q in g.quests) q.id: q};
  final entries = g.completions.entries.toList()
    ..sort(
      (a, b) => '${a.value['date']} ${a.value['at']}'.compareTo(
        '${b.value['date']} ${b.value['at']}',
      ),
    );
  return csvTable([
    ['Fecha', 'Tarea', 'Categoría', 'XP', 'Marcada el'],
    for (final e in entries)
      () {
        final q = quests[e.key.split('@').first];
        final at = DateTime.tryParse('${e.value['at']}');
        return [
          e.value['date'],
          q?.title ?? '(tarea borrada)',
          q?.category ?? '',
          e.value['xp'],
          at == null
              ? ''
              : '${dayKey(at)} ${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
        ];
      }(),
  ]);
}

/// Una fila por texto y una por cada elemento de las listas.
String notesCsv(Game g) => csvTable([
  ['Nota', 'Título', 'Contenido', 'Hecho', 'Fijada', 'Adjuntos'],
  for (final (i, raw) in g.notes.indexed)
    ...() {
      final m = Memo.read(raw);
      final extra = [
        if (m.photo != null) 'Foto',
        if (m.voice != null) 'Audio',
        if (m.ink.isNotEmpty) 'Dibujo',
      ].join(', ');
      return [
        if (!m.checklist || m.lines.isEmpty || m.body.trim().isNotEmpty)
          [i + 1, m.title, m.body, null, m.pinned, extra],
        if (m.checklist)
          for (final line in m.lines)
            [i + 1, m.title, line.text, line.done, m.pinned, extra],
      ];
    }(),
]);

/// Todo lo que hay en la partida. El bloque "game" sirve para restaurarla y
/// "notas" repite las notas en un formato legible para otras herramientas.
String fullJson(Game g, DateTime now) =>
    const JsonEncoder.withIndent('  ').convert({
      'app': 'LifeQuest',
      'exportado': now.toIso8601String(),
      'game': g.toMap(),
      'notas': [
        for (final m in g.notes.map(Memo.read))
          {
            'titulo': m.title,
            'texto': m.body,
            'fijada': m.pinned,
            if (m.checklist)
              'elementos': [
                for (final line in m.lines)
                  {'texto': line.text, 'hecho': line.done},
              ],
          },
      ],
    });
