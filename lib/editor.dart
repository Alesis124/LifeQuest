import 'package:material_ui/material_ui.dart';
import 'model.dart';
import 'agenda_picker.dart';

class QuestEditor extends StatefulWidget {
  final DateTime date;
  final bool startRepeat;
  final Quest? existing, suggestion;
  const QuestEditor({
    super.key,
    required this.date,
    this.startRepeat = false,
    this.existing,
    this.suggestion,
  });
  @override
  State<QuestEditor> createState() => _QuestEditorState();
}

class _QuestEditorState extends State<QuestEditor> {
  late final TextEditingController title,
      start,
      end,
      time,
      deadline,
      items,
      interval;
  late String frequency;
  late int xp;
  late bool required, medication;
  late List<int> days, months, dates;
  String? error;
  @override
  void initState() {
    super.initState();
    final q = widget.existing ?? widget.suggestion;
    title = TextEditingController(text: q?.title ?? '');
    start = TextEditingController(text: q?.start ?? dayKey(widget.date));
    end = TextEditingController(text: q?.end ?? '');
    time = TextEditingController(text: q?.time ?? '');
    deadline = TextEditingController(text: q?.deadline ?? '');
    items = TextEditingController(text: q?.items.join('\n') ?? '');
    interval = TextEditingController(text: '${q?.interval ?? 1}');
    frequency = q?.frequency ?? (widget.startRepeat ? 'repeat' : 'once');
    xp = q?.xp ?? 25;
    required = q?.required ?? true;
    medication = q?.medication ?? false;
    days = [...?q?.weekdays];
    months = [...?q?.months];
    dates = [...?q?.monthDays];
  }

  @override
  void dispose() {
    for (final c in [title, start, end, time, deadline, items, interval])
      c.dispose();
    super.dispose();
  }

  Widget field(TextEditingController c, String label, {int lines = 1}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: TextField(
          controller: c,
          maxLines: lines,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
        ),
      );
  Widget chips(List<int> values, List<int> selected, List<String> names) =>
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < values.length; i++)
            FilterChip(
              label: Text(names[i]),
              selected: selected.contains(values[i]),
              onSelected: (v) => setState(
                () => v ? selected.add(values[i]) : selected.remove(values[i]),
              ),
            ),
        ],
      );
  void save() {
    bool validDate(String s) {
      final d = DateTime.tryParse(s);
      return d != null && dayKey(d) == s;
    }

    bool validTime(String s) =>
        s.isEmpty || RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(s);
    if (title.text.trim().isEmpty) {
      setState(() => error = 'Escribe el nombre de la tarea.');
      return;
    }
    if (time.text.isNotEmpty &&
        deadline.text.isNotEmpty &&
        deadline.text.compareTo(time.text) < 0) {
      setState(() => error = 'La hora límite debe ser posterior al inicio.');
      return;
    }
    if (frequency != 'once' &&
        months.isNotEmpty &&
        dates.isNotEmpty &&
        !months.any(
          (m) => dates.any((day) => DateTime(2024, m, day).month == m),
        )) {
      setState(() => error = 'Ese día no existe en los meses elegidos.');
      return;
    }
    if (title.text.trim().length > 512 ||
        !validDate(start.text) ||
        (end.text.isNotEmpty &&
            (!validDate(end.text) || end.text.compareTo(start.text) < 0)) ||
        !validTime(time.text) ||
        !validTime(deadline.text) ||
        frequency == "interval" &&
            ((int.tryParse(interval.text) ?? 0) < 1 ||
                (int.tryParse(interval.text) ?? 0) > 1000000)) {
      setState(
        () => error =
            'Comprueba nombre, fechas AAAA-MM-DD, horas HH:mm e intervalo.',
      );
      return;
    }
    Navigator.pop(
      context,
      Quest(
        id:
            widget.existing?.id ??
            DateTime.now().microsecondsSinceEpoch.toString(),
        title: title.text.trim(),
        category: widget.existing?.category ?? 'Personal',
        start: start.text,
        end: end.text,
        time: time.text,
        deadline: deadline.text,
        frequency: frequency,
        weekdays: days,
        months: months,
        monthDays: dates,
        interval: frequency == "interval" ? int.parse(interval.text) : 1,
        xp: medication ? 10 : xp,
        required: required,
        medication: medication,
        items: items.text
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
      ),
    );
  }

  String get dateLabel {
    final d = DateTime.tryParse(start.text);
    if (d == null) return 'Elegir fecha';
    if (dayKey(d) == dayKey(DateTime.now())) return 'Hoy';
    final now = DateTime.now();
    if (dayKey(d) == dayKey(DateTime(now.year, now.month, now.day + 1)))
      return 'Mañana';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  Future<void> pickDate(TextEditingController c) async {
    final min = DateTime(1900), max = DateTime(2200, 12, 31);
    final current =
        DateTime.tryParse(c.text) ??
        DateTime.tryParse(start.text) ??
        widget.date;
    final initial = current.isBefore(min)
        ? min
        : current.isAfter(max)
        ? max
        : current;
    FocusScope.of(context).unfocus();
    final d = await chooseQuestDate(context, initial);
    if (d != null && mounted)
      setState(() {
        c.text = dayKey(d);
        error = null;
      });
  }

  Future<void> pickTime(TextEditingController c) async {
    final p = c.text.split(':');
    final initial = p.length == 2
        ? TimeOfDay(
            hour: int.tryParse(p[0]) ?? 9,
            minute: int.tryParse(p[1]) ?? 0,
          )
        : TimeOfDay.now();
    final t = await showTimePicker(context: context, initialTime: initial);
    if (t != null && mounted)
      setState(() {
        c.text =
            '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
        error = null;
      });
  }

  Widget pickerRow(
    String label,
    TextEditingController c,
    VoidCallback pick,
    IconData icon,
  ) => Row(
    children: [
      Expanded(
        child: OutlinedButton.icon(
          onPressed: pick,
          icon: Icon(icon),
          label: Text(c.text.isEmpty ? label : '$label: ${c.text}'),
        ),
      ),
      if (c.text.isNotEmpty)
        IconButton(
          tooltip: 'Quitar $label',
          onPressed: () => setState(() => c.clear()),
          icon: const Icon(Icons.close),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.of(context);
    final compact =
        screen.size.height -
            screen.viewInsets.bottom -
            screen.padding.vertical <
        260;
    final actions = <Widget>[
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: save,
        child: Text(
          widget.existing == null ? 'Crear tarea' : 'Guardar cambios',
        ),
      ),
    ];
    final footer = OverflowBar(
      alignment: MainAxisAlignment.end,
      spacing: 8,
      children: actions,
    );
    return Dialog(
      insetAnimationDuration: Duration.zero,
      insetPadding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: compact ? 4 : 20,
      ),
      child: SizedBox(
        width: 508,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: compact ? 10 : 20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!compact)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: Text(
                          widget.existing == null
                              ? 'Nueva tarea'
                              : 'Editar tarea',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                    TextField(
                      controller: title,
                      autofocus: widget.existing == null,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => save(),
                      decoration: const InputDecoration(
                        labelText: '¿Qué tienes que hacer?',
                        hintText: 'Ej. Comprar pan',
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final (i, label) in ['Hoy', 'Mañana'].indexed)
                          ChoiceChip(
                            key: ValueKey('task-date-$i'),
                            showCheckmark: false,
                            label: Text(label),
                            selected: dateLabel == label,
                            onSelected: (_) => setState(() {
                              final now = DateTime.now();
                              start.text = dayKey(
                                DateTime(now.year, now.month, now.day + i),
                              );
                              error = null;
                            }),
                          ),
                        ChoiceChip(
                          avatar: const Icon(
                            Icons.calendar_today_outlined,
                            size: 16,
                          ),
                          selected: dateLabel != 'Hoy' && dateLabel != 'Mañana',
                          showCheckmark: false,
                          label: Text(
                            dateLabel == 'Hoy' || dateLabel == 'Mañana'
                                ? 'Otra fecha'
                                : dateLabel,
                          ),
                          onSelected: (_) => pickDate(start),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.schedule, size: 18),
                          onPressed: () => pickTime(time),
                          label: Text(
                            time.text.isEmpty ? 'Añadir hora' : time.text,
                          ),
                        ),
                        if (time.text.isNotEmpty)
                          IconButton(
                            tooltip: 'Quitar hora',
                            onPressed: () => setState(() => time.clear()),
                            icon: const Icon(Icons.close),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(
                        top: 10,
                        bottom: 12,
                      ),
                      initiallyExpanded:
                          widget.startRepeat ||
                          widget.existing != null ||
                          widget.suggestion?.frequency == "repeat",
                      title: const Text('Más opciones'),
                      shape: const Border(),
                      collapsedShape: const Border(),
                      children: [
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: frequency,
                          decoration: const InputDecoration(
                            labelText: 'Repetir',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'once',
                              child: Text('No repetir'),
                            ),
                            DropdownMenuItem(
                              value: 'repeat',
                              child: Text('Personalizar días'),
                            ),
                            DropdownMenuItem(
                              value: 'interval',
                              child: Text('Cada N días'),
                            ),
                          ],
                          onChanged: (v) => setState(() => frequency = v!),
                        ),
                        const SizedBox(height: 12),
                        if (frequency != 'once') ...[
                          if (frequency == 'interval')
                            field(interval, 'Intervalo en días'),
                          if (frequency == "repeat")
                            Wrap(
                              spacing: 6,
                              children: [
                                for (final preset in const [
                                  ('Toda la semana', <int>[]),
                                  ('Lunes a viernes', [1, 2, 3, 4, 5]),
                                  ('Fin de semana', [6, 7]),
                                ])
                                  ActionChip(
                                    label: Text(preset.$1),
                                    onPressed: () => setState(() {
                                      days = [...preset.$2];
                                    }),
                                  ),
                              ],
                            ),
                          const SizedBox(height: 8),
                          const Text('Días de semana (vacío = todos)'),
                          chips(List.generate(7, (i) => i + 1), days, [
                            'L',
                            'M',
                            'X',
                            'J',
                            'V',
                            'S',
                            'D',
                          ]),
                          const SizedBox(height: 12),
                          const Text('Meses (vacío = todos)'),
                          chips(List.generate(12, (i) => i + 1), months, [
                            'Ene',
                            'Feb',
                            'Mar',
                            'Abr',
                            'May',
                            'Jun',
                            'Jul',
                            'Ago',
                            'Sep',
                            'Oct',
                            'Nov',
                            'Dic',
                          ]),
                          const SizedBox(height: 12),
                          const Text('Días del mes (vacío = todos)'),
                          chips(
                            List.generate(31, (i) => i + 1),
                            dates,
                            List.generate(31, (i) => '${i + 1}'),
                          ),
                          const SizedBox(height: 12),
                        ],
                        pickerRow(
                          'Fecha de fin',
                          end,
                          () => pickDate(end),
                          Icons.event_outlined,
                        ),
                        const SizedBox(height: 12),
                        pickerRow(
                          'Hora límite',
                          deadline,
                          () => pickTime(deadline),
                          Icons.schedule,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Cuenta para la racha'),
                          value: required,
                          onChanged: (v) => setState(() => required = v),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Registro de medicación'),
                          value: medication,
                          onChanged: (v) => setState(() => medication = v),
                        ),
                        if (!medication)
                          DropdownButtonFormField<int>(
                            isExpanded: true,
                            initialValue: xp,
                            decoration: const InputDecoration(
                              labelText: 'Experiencia',
                            ),
                            items: [
                              for (final x in {10, 25, 50, 100, xp})
                                DropdownMenuItem(
                                  value: x,
                                  child: Text('$x XP'),
                                ),
                            ],
                            onChanged: (v) => setState(() => xp = v!),
                          ),
                        field(items, 'Subtareas: una por línea', lines: 3),
                      ],
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (compact) footer,
                  ],
                ),
              ),
            ),
            if (!compact)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: footer,
              ),
          ],
        ),
      ),
    );
  }
}
