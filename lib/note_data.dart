import 'dart:convert';
import 'i18n.dart';

enum NoteKind { text, list, audio, drawing, image }

List<String> get noteLabels => [
  tr('Texto', 'Text'),
  tr('Lista', 'List'),
  'Audio',
  tr('Dibujo', 'Drawing'),
  tr('Imagen', 'Image'),
];
String noteKey(String s) {
  var out = s.toLowerCase();
  const from = 'áàäéèëíìïóòöúùü', to = 'aaaeeeiiiooouuu';
  for (int i = 0; i < from.length; i++) {
    out = out.replaceAll(from[i], to[i]);
  }
  return out
      .replaceAll(RegExp(r'[\u0300\u0301\u0308]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

class NoteLine {
  String text;
  bool done;
  NoteLine(this.text, [this.done = false]);
}

class InkLine {
  final int color;
  final List<int> points;
  InkLine(this.color, this.points);
}

/// The surrounding game document historically stores strings, including in
/// cloud backups. Preserve the format and round-trip old notes as plain text.
class Memo {
  static const prefix = 'LQNOTE1\n';
  String title = '', body = '';
  bool pinned = false, checklist = false;
  String? photo, voice;
  int duration = 0;
  List<NoteLine> lines = [];
  List<InkLine> ink = [];
  int get checked =>
      lines.where((x) => x.done && x.text.trim().isNotEmpty).length;
  bool get empty =>
      title.trim().isEmpty &&
      body.trim().isEmpty &&
      lines.every((e) => e.text.trim().isEmpty) &&
      photo == null &&
      voice == null &&
      ink.isEmpty;
  bool matches(String query) {
    final full = noteKey([title, body, ...lines.map((l) => l.text)].join(' '));
    return noteKey(query).split(' ').every(full.contains);
  }

  Iterable<String> get media => [
    if (photo != null) photo!,
    if (voice != null) voice!,
  ];
  String encode() =>
      prefix +
      jsonEncode({
        'title': title.trim(),
        'body': body.trim(),
        'pin': pinned,
        'list': checklist,
        'rows': [
          for (final x in lines)
            if (x.text.trim().isNotEmpty) [x.text.trim(), x.done],
        ],
        'ink': [
          for (final s in ink)
            if (s.points.isNotEmpty) [s.color, s.points],
        ],
        if (photo != null) 'photo': photo,
        if (voice != null) 'voice': voice,
        'duration': duration,
      });
  Memo();
  factory Memo.read(String value) {
    Memo legacy() => Memo()..body = value;
    if (!value.startsWith(prefix)) return legacy();
    try {
      final j = jsonDecode(value.substring(prefix.length)) as Map;
      final m = Memo()
        ..title = j['title']
        ..body = j['body']
        ..pinned = j['pin']
        ..checklist = j['list']
        ..photo = j['photo']
        ..voice = j['voice']
        ..duration = j['duration'] ?? 0;
      for (final x in j['rows']) {
        m.lines.add(NoteLine(x[0], x[1]));
      }
      for (final x in j['ink']) {
        final p = List<int>.from(x[1]);
        if (p.isEmpty ||
            p.length.isOdd ||
            x[0] < 0 ||
            x[0] >= 6 ||
            p.any((c) => c < 0 || c > 1000))
          return legacy();
        m.ink.add(InkLine(x[0], p));
      }
      return m;
    } catch (_) {
      return legacy();
    }
  }
}
