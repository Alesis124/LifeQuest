/// Pantalla del asistente en inglés: descargar el paquete, escribir, revisar.
///
/// Devuelve al cerrarse una tarea (`Quest`, para revisarla en el editor),
/// varias ya revisadas (`List<Quest>`) o `'es'` para cambiar de asistente.
library;

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'a11y.dart';
import 'english_assistant.dart';
import 'i18n.dart';
import 'language_models.dart';
import 'model.dart';
import 'style.dart';

class EnglishAssistantPage extends StatefulWidget {
  final SharedPreferences prefs;
  final http.Client? client;
  final DateTime Function() clock;
  const EnglishAssistantPage({
    super.key,
    required this.prefs,
    this.client,
    this.clock = DateTime.now,
  });
  @override
  State<EnglishAssistantPage> createState() => _EnglishAssistantPageState();
}

class _EnglishAssistantPageState extends State<EnglishAssistantPage> {
  final input = TextEditingController();
  LanguagePack? pack;
  List<Suggestion>? results;
  final chosen = <int>{};
  bool busy = false;
  String status = '';

  @override
  void initState() {
    super.initState();
    pack = installedEnglish(widget.prefs);
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> download() async {
    if (busy) return;
    final before = widget.prefs.getInt(englishVersionKey);
    setState(() {
      busy = true;
      status = '';
    });
    var message = '';
    try {
      final version = await downloadEnglish(
        widget.prefs,
        client: widget.client,
      );
      message = before == version
          ? tr('Ya tienes la última versión.', 'You have the latest version.')
          : tr('Paquete en inglés guardado.', 'English pack saved.');
    } on PackException catch (e) {
      message = e.message;
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      status = message;
      pack = installedEnglish(widget.prefs);
      results = null;
    });
  }

  Future<void> menu(String action) async {
    if (action == 'es') {
      Navigator.pop(context, 'es');
    } else if (action == 'update') {
      await download();
    } else {
      await removeEnglish(widget.prefs);
      if (!mounted) return;
      setState(() {
        pack = null;
        results = null;
        status = tr('Paquete quitado.', 'Pack removed.');
      });
    }
  }

  void suggest() {
    FocusScope.of(context).unfocus();
    final list = understand(input.text, pack!, widget.clock());
    setState(() {
      results = list;
      chosen
        ..clear()
        ..addAll([
          for (final (i, s) in list.indexed)
            if (s.quest != null) i,
        ]);
      status = list.isEmpty
          ? tr('Escribe al menos una tarea.', 'Write at least one task.')
          : '';
    });
  }

  void add() {
    final list = [for (final i in chosen.toList()..sort()) results![i].quest!];
    Navigator.pop<Object>(context, list.length == 1 ? list.single : list);
  }

  String day(String key) {
    final d = DateTime.parse(key);
    return d.year == widget.clock().year ? pretty(d) : '${pretty(d)} ${d.year}';
  }

  /// «Cada lunes y jueves · desde … · 08:00».
  String describe(Quest q) {
    String weekday(int n) => pretty(DateTime(2024, 1, n)).split(',').first;
    String join(List<String> v) => v.length < 2
        ? v.join()
        : '${v.sublist(0, v.length - 1).join(', ')} ${tr('y', 'and')} ${v.last}';
    final String repeat;
    if (q.frequency == 'once') {
      repeat = day(q.start);
    } else if (q.frequency == 'interval') {
      repeat = tr('Cada ${q.interval} días', 'Every ${q.interval} days');
    } else if (q.weekdays.isNotEmpty) {
      final names = join([for (final n in q.weekdays) weekday(n)]);
      repeat = tr('Cada ${names.toLowerCase()}', 'Every $names');
    } else if (q.months.length == 1 && q.monthDays.isNotEmpty) {
      final date = pretty(
        DateTime(2024, q.months.single, q.monthDays.single),
      ).split(', ').last;
      repeat = tr('Cada año el $date', 'Every year on $date');
    } else if (q.monthDays.isNotEmpty) {
      final n = q.monthDays.single;
      repeat = q.months.isEmpty
          ? tr('El día $n de cada mes', 'On day $n of every month')
          : tr(
              'El día $n cada ${12 ~/ q.months.length} meses',
              'On day $n every ${12 ~/ q.months.length} months',
            );
    } else {
      repeat = tr('Cada día', 'Every day');
    }
    return [
      repeat,
      if (q.frequency != 'once')
        tr('desde ${day(q.start)}', 'from ${day(q.start)}'),
      if (q.end.isNotEmpty) tr('hasta ${day(q.end)}', 'until ${day(q.end)}'),
      if (q.time.isNotEmpty) q.time,
      if (q.deadline.isNotEmpty)
        tr('límite ${q.deadline}', 'due by ${q.deadline}'),
    ].join(' · ');
  }

  Widget offer(BuildContext context) => Panel(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading(
          Text(
            tr('Descarga el inglés', 'Download English'),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          tr(
            'Es un paquete pequeño, aparte del asistente en español. Funciona sin conexión una vez descargado.',
            'It is a small pack, separate from the Spanish assistant. It works offline once downloaded.',
          ),
        ),
        const SizedBox(height: 10),
        Text(
          tr(
            'Es mucho más sencillo que el español: solo saca de frases en inglés tareas con fecha, hora y repetición. No conversa.',
            'It is much simpler than the Spanish one: it only picks out tasks with a date, time and repetition from English sentences. It does not chat.',
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: busy ? null : download,
          icon: const Icon(Icons.download_rounded),
          label: Text(tr('Descargar inglés', 'Download English')),
        ),
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, 'es'),
          child: Text(
            tr('Usar el asistente en español', 'Use the Spanish assistant'),
          ),
        ),
      ],
    ),
  );

  List<Widget> writer(BuildContext context) => [
    Text(
      tr(
        'Escribe en inglés, una tarea por línea. Revisa siempre antes de añadir.',
        'Write in English, one task per line. Always check before adding.',
      ),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: input,
      minLines: 3,
      maxLines: 8,
      maxLength: englishLimit,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      onChanged: (_) {
        if (results != null) setState(() => results = null);
      },
      decoration: InputDecoration(
        labelText: tr('Tus tareas en inglés', 'Your tasks'),
        hintText: 'Call mom tomorrow at 7pm\nGym every Monday and Friday',
        alignLabelWithHint: true,
      ),
    ),
    const SizedBox(height: 8),
    FilledButton.icon(
      onPressed: busy ? null : suggest,
      icon: const Icon(Icons.auto_awesome_rounded),
      label: Text(tr('Proponer tareas', 'Suggest tasks')),
    ),
  ];

  List<Widget> proposals(BuildContext context) {
    final list = results!;
    final ready = list.where((s) => s.quest != null).length;
    return [
      const SizedBox(height: 14),
      Announce(
        Text(
          tr(
            'Propuestas: $ready de ${list.length}',
            'Suggestions: $ready of ${list.length}',
          ),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      for (final (i, s) in list.indexed)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Panel(
            s.quest == null
                ? ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: Text(s.text),
                    subtitle: Text(s.problem!),
                  )
                : CheckboxListTile(
                    value: chosen.contains(i),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(s.quest!.title),
                    subtitle: Text([describe(s.quest!), ...s.notes].join('\n')),
                    onChanged: (v) => setState(
                      () => v == true ? chosen.add(i) : chosen.remove(i),
                    ),
                  ),
            inset: 5,
          ),
        ),
      if (ready > 0) ...[
        const SizedBox(height: 12),
        FilledButton(
          onPressed: chosen.isEmpty ? null : add,
          child: Text(
            chosen.length == 1
                ? tr('Revisar y añadir', 'Review and add')
                : tr(
                    'Añadir ${chosen.length} tareas',
                    'Add ${chosen.length} tasks',
                  ),
          ),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(tr('Asistente en inglés', 'English assistant')),
      actions: [
        if (pack != null)
          PopupMenuButton<String>(
            tooltip: tr('Más opciones', 'More options'),
            enabled: !busy,
            onSelected: menu,
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'update',
                child: Text(tr('Buscar actualización', 'Check for an update')),
              ),
              PopupMenuItem(
                value: 'remove',
                child: Text(tr('Quitar el paquete', 'Remove the pack')),
              ),
              PopupMenuItem(
                value: 'es',
                child: Text(
                  tr(
                    'Usar el asistente en español',
                    'Use the Spanish assistant',
                  ),
                ),
              ),
            ],
          ),
      ],
    ),
    body: Aura(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
              children: [
                if (pack == null) offer(context) else ...writer(context),
                if (busy) ...[const SizedBox(height: 12), const LoadingBar()],
                if (status.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Announce(Text(status, textAlign: TextAlign.center)),
                ],
                if (pack != null && results != null) ...proposals(context),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
