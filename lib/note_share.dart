import 'note_data.dart';

/// Notas que entran y salen como texto: es lo que permite usar el botón
/// «Compartir» con Google Keep y con cualquier otra app de notas.
final _box = RegExp(r'^\s*(?:[-*•]\s*)?(\[[ xX✓]?\]|[☐☑☒✅✔⬜])\s*(.*)$');
const _done = ['[x]', '[X]', '[✓]', '☑', '☒', '✅', '✔'];

Memo memoFromShared(String title, String text) {
  final memo = Memo()..title = title.trim();
  final lines = text.replaceAll('\r\n', '\n').trim().split('\n');
  final filled = [
    for (final l in lines)
      if (l.trim().isNotEmpty) l,
  ];
  // Algunas apps ponen el título como primera línea de una lista.
  final heading =
      memo.title.isEmpty &&
      filled.length > 2 &&
      !_box.hasMatch(filled.first) &&
      filled.skip(1).every(_box.hasMatch);
  final rows = heading ? filled.sublist(1) : filled;
  if (rows.isNotEmpty && rows.every(_box.hasMatch)) {
    if (heading) memo.title = filled.first.trim();
    memo.checklist = true;
    for (final l in rows) {
      final m = _box.firstMatch(l)!;
      memo.lines.add(NoteLine(m[2]!.trim(), _done.contains(m[1])));
    }
  } else {
    memo.body = text.replaceAll('\r\n', '\n').trim();
  }
  return memo;
}

String shareTextOf(Memo m) => [
  if (m.title.trim().isNotEmpty) m.title.trim(),
  if (m.body.trim().isNotEmpty) m.body.trim(),
  if (m.checklist)
    for (final l in m.lines)
      if (l.text.trim().isNotEmpty) '${l.done ? '☑' : '☐'} ${l.text.trim()}',
].join('\n');

/// Etiquetas al estilo #compras escritas en cualquier parte de la nota.
Set<String> tagsOf(Memo m) => {
  for (final match in RegExp(
    r'(?:^|\s)#([\p{L}\p{N}_\-]*\p{L}[\p{L}\p{N}_\-]*)',
    unicode: true,
  ).allMatches([m.title, m.body, ...m.lines.map((l) => l.text)].join('\n')))
    match[1]!.toLowerCase(),
};

/// Puntos de partida para escribir, como las plantillas de Notion.
final noteTemplates = <(String, Memo Function())>[
  ('Lista de la compra', () => _list('Compra', ['Fruta', 'Verdura', 'Pan'])),
  (
    'Proyecto',
    () => _list('Proyecto', [
      'Definir el objetivo',
      'Dividirlo en pasos',
      'Hacer el primer paso',
      'Revisar el resultado',
    ]),
  ),
  ('Plan semanal', () => _text('Semana', 'Lunes:\nMartes:\nMiércoles:\nJueves:\nViernes:\nSábado:\nDomingo:')),
  ('Reunión', () => _text('Reunión', 'Fecha:\nAsistentes:\nTemas:\nAcuerdos:\nPendiente:')),
  ('Estudio', () => _text('Apuntes', 'Asignatura:\nTema:\nIdeas clave:\nDudas:')),
  ('Diario', () => _text('Diario', 'Lo mejor del día:\nAlgo que mejorar:\nMañana quiero:')),
];
Memo _text(String title, String body) => Memo()
  ..title = title
  ..body = body;
Memo _list(String title, List<String> items) => Memo()
  ..title = title
  ..checklist = true
  ..lines = [for (final i in items) NoteLine(i)];
