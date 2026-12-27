import 'a11y.dart';
import 'package:material_ui/material_ui.dart';
import 'model.dart';
import 'agenda_picker.dart';
import 'i18n.dart';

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
      setState(
        () => error = tr(
          'Escribe el nombre de la tarea.',
          'Write the task name.',
        ),
      );
      return;
    }
    if (time.text.isNotEmpty &&
        deadline.text.isNotEmpty &&
        deadline.text.compareTo(time.text) < 0) {
      setState(
        () => error = tr(
          'La hora límite debe ser posterior al inicio.',
          'The deadline must be after the start time.',
        ),
      );
      return;
    }
    if (frequency != 'once' &&
        months.isNotEmpty &&
        dates.isNotEmpty &&
        !months.any(
          (m) => dates.any((day) => DateTime(2024, m, day).month == m),
        )) {
      setState(
        () => error = tr(
          'Ese día no existe en los meses elegidos.',
          'That day does not exist in the chosen months.',
        ),
      );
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
        () => error = tr(
          'Comprueba nombre, fechas AAAA-MM-DD, horas HH:mm e intervalo.',
          'Check the name, YYYY-MM-DD dates, HH:mm times and interval.',
        ),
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
    if (d == null) return tr('Elegir fecha', 'Choose date');
    if (dayKey(d) == dayKey(DateTime.now())) return tr('Hoy', 'Today');
    final now = DateTime.now();
    if (dayKey(d) == dayKey(DateTime(now.year, now.month, now.day + 1)))
      return tr('Mañana', 'Tomorrow');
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
          tooltip: tr('Quitar $label', 'Remove $label'),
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
        child: Text(tr('Cancelar', 'Cancel')),
      ),
      FilledButton(
        onPressed: save,
        child: Text(
          widget.existing == null
              ? tr('Crear tarea', 'Create task')
              : tr('Guardar cambios', 'Save changes'),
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
                              ? tr('Nueva tarea', 'New task')
                              : tr('Editar tarea', 'Edit task'),
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                    TextField(
                      controller: title,
                      autofocus: widget.existing == null,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => save(),
                      decoration: InputDecoration(
                        labelText: tr(
                          '¿Qué tienes que hacer?',
                          'What do you have to do?',
                        ),
                        hintText: tr('Ej. Comprar pan', 'E.g. Buy bread'),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final (i, label) in [
                          tr('Hoy', 'Today'),
                          tr('Mañana', 'Tomorrow'),
                        ].indexed)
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
                          selected:
                              dateLabel != tr('Hoy', 'Today') &&
                              dateLabel != tr('Mañana', 'Tomorrow'),
                          showCheckmark: false,
                          label: Text(
                            dateLabel == tr('Hoy', 'Today') ||
                                    dateLabel == tr('Mañana', 'Tomorrow')
                                ? tr('Otra fecha', 'Another date')
                                : dateLabel,
                          ),
                          onSelected: (_) => pickDate(start),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.schedule, size: 18),
                          onPressed: () => pickTime(time),
                          label: Text(
                            time.text.isEmpty
                                ? tr('Añadir hora', 'Add time')
                                : time.text,
                          ),
                        ),
                        if (time.text.isNotEmpty)
                          IconButton(
                            tooltip: tr('Quitar hora', 'Remove time'),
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
                      title: Text(tr('Más opciones', 'More options')),
                      shape: const Border(),
                      collapsedShape: const Border(),
                      children: [
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: frequency,
                          decoration: InputDecoration(
                            labelText: tr('Repetir', 'Repeat'),
                          ),
                          items: [
                            DropdownMenuItem(
                              value: 'once',
                              child: Text(tr('No repetir', 'Do not repeat')),
                            ),
                            DropdownMenuItem(
                              value: 'repeat',
                              child: Text(
                                tr('Personalizar días', 'Custom days'),
                              ),
                            ),
                            DropdownMenuItem(
                              value: 'interval',
                              child: Text(tr('Cada N días', 'Every N days')),
                            ),
                          ],
                          onChanged: (v) => setState(() => frequency = v!),
                        ),
                        const SizedBox(height: 12),
                        if (frequency != 'once') ...[
                          if (frequency == 'interval')
                            field(
                              interval,
                              tr('Intervalo en días', 'Interval in days'),
                            ),
                          if (frequency == "repeat")
                            Wrap(
                              spacing: 6,
                              children: [
                                for (final preset in [
                                  (tr('Toda la semana', 'Every day'), <int>[]),
                                  (
                                    tr('Lunes a viernes', 'Monday to Friday'),
                                    [1, 2, 3, 4, 5],
                                  ),
                                  (tr('Fin de semana', 'Weekend'), [6, 7]),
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
                          Text(
                            tr(
                              'Días de semana (vacío = todos)',
                              'Weekdays (empty = all)',
                            ),
                          ),
                          chips(List.generate(7, (i) => i + 1), days, [
                            tr('L', 'Mon'),
                            tr('M', 'Tue'),
                            tr('X', 'Wed'),
                            tr('J', 'Thu'),
                            tr('V', 'Fri'),
                            tr('S', 'Sat'),
                            tr('D', 'Sun'),
                          ]),
                          const SizedBox(height: 12),
                          Text(
                            tr('Meses (vacío = todos)', 'Months (empty = all)'),
                          ),
                          chips(List.generate(12, (i) => i + 1), months, [
                            tr('Ene', 'Jan'),
                            'Feb',
                            'Mar',
                            tr('Abr', 'Apr'),
                            'May',
                            'Jun',
                            'Jul',
                            tr('Ago', 'Aug'),
                            'Sep',
                            'Oct',
                            'Nov',
                            tr('Dic', 'Dec'),
                          ]),
                          const SizedBox(height: 12),
                          Text(
                            tr(
                              'Días del mes (vacío = todos)',
                              'Days of the month (empty = all)',
                            ),
                          ),
                          chips(
                            List.generate(31, (i) => i + 1),
                            dates,
                            List.generate(31, (i) => '${i + 1}'),
                          ),
                          const SizedBox(height: 12),
                        ],
                        pickerRow(
                          tr('Fecha de fin', 'End date'),
                          end,
                          () => pickDate(end),
                          Icons.event_outlined,
                        ),
                        const SizedBox(height: 12),
                        pickerRow(
                          tr('Hora límite', 'Deadline'),
                          deadline,
                          () => pickTime(deadline),
                          Icons.schedule,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            tr('Cuenta para la racha', 'Counts for the streak'),
                          ),
                          value: required,
                          onChanged: (v) => setState(() => required = v),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            tr('Registro de medicación', 'Medication log'),
                          ),
                          value: medication,
                          onChanged: (v) => setState(() => medication = v),
                        ),
                        if (!medication)
                          DropdownButtonFormField<int>(
                            isExpanded: true,
                            initialValue: xp,
                            decoration: InputDecoration(
                              labelText: tr('Experiencia', 'Experience'),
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
                        field(
                          items,
                          tr(
                            'Subtareas: una por línea',
                            'Subtasks: one per line',
                          ),
                          lines: 3,
                        ),
                      ],
                    ),
                    if (error != null)
                      Announce(
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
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
