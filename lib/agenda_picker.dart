import 'motion.dart';

import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'style.dart';
import 'i18n.dart';

/// Change the year/month without letting DateTime roll 29 February into March.
DateTime calendarMove(DateTime day, int year, int month) {
  final last = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, day.day.clamp(1, last));
}

Future<int?> chooseAgendaYear(BuildContext context, int year) {
  // A page is a fixed list of literal years. There is no scroll offset from
  // a previous month or a parent PageStorageKey to reinterpret as a year.
  var first = (year - 5).clamp(1900, 2189);
  return showDialog<int>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: tr('Años anteriores', 'Previous years'),
                      icon: const Icon(Icons.chevron_left),
                      onPressed: first == 1900
                          ? null
                          : () => update(
                              () => first = (first - 12).clamp(1900, 2189),
                            ),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          '$first – ' + (first + 11).toString(),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: tr('Años siguientes', 'Next years'),
                      icon: const Icon(Icons.chevron_right),
                      onPressed: first == 2189
                          ? null
                          : () => update(
                              () => first = (first + 12).clamp(1900, 2189),
                            ),
                    ),
                  ],
                ),
                for (int row = 0; row < 4; row++)
                  Row(
                    children: [
                      for (final y in List.generate(
                        3,
                        (i) => first + row * 3 + i,
                      ))
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: TextButton(
                              key: ValueKey('year-$y'),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 44),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                backgroundColor: y == year
                                    ? Theme.of(context).colorScheme.primary
                                    : null,
                                foregroundColor: y == year
                                    ? Theme.of(context).colorScheme.onPrimary
                                    : null,
                              ),
                              onPressed: () => Navigator.pop(context, y),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('$y'),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(tr('Cancelar', 'Cancel')),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// A candidate year never reaches the calendar until a month is chosen.
Future<DateTime?> chooseYearAndMonth(
  BuildContext context,
  DateTime selected,
) async {
  var firstYear = selected.year;
  while (context.mounted) {
    final y = await chooseAgendaYear(context, firstYear);
    if (y == null || !context.mounted) return null;
    final m = await showDialog<int>(
      context: context,
      builder: (c) {
        final colors = Theme.of(c).colorScheme;
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 390),
            child: SingleChildScrollView(
              primary: false,
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: tr('Volver al año', 'Back to year'),
                        onPressed: () => Navigator.pop(c, 0),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      Expanded(
                        child: Text(
                          tr('Elige el mes de $y', 'Choose the month of $y'),
                          style: Theme.of(c).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (int row = 0; row < 4; row++)
                    Row(
                      children: [
                        for (int i = row * 3 + 1; i <= row * 3 + 3; i++)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: TextButton(
                                key: ValueKey('month-$i'),
                                onPressed: () => Navigator.pop(c, i),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(0, 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  backgroundColor: i == selected.month
                                      ? colors.primaryContainer
                                      : null,
                                  foregroundColor: i == selected.month
                                      ? colors.onPrimaryContainer
                                      : null,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    [
                                      tr('Enero', 'January'),
                                      tr('Febrero', 'February'),
                                      tr('Marzo', 'March'),
                                      tr('Abril', 'April'),
                                      tr('Mayo', 'May'),
                                      tr('Junio', 'June'),
                                      tr('Julio', 'July'),
                                      tr('Agosto', 'August'),
                                      tr('Septiembre', 'September'),
                                      tr('Octubre', 'October'),
                                      tr('Noviembre', 'November'),
                                      tr('Diciembre', 'December'),
                                    ][i - 1],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: Text(tr('Cancelar', 'Cancel')),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (m == null) return null;
    if (m > 0) return calendarMove(selected, y, m);
    firstYear = y;
  }
  return null;
}

class AgendaPicker extends StatelessWidget {
  final DateTime selected;
  final ValueChanged<DateTime> onDay;
  final bool Function(DateTime)? hasTasks;
  final Set<String> eventDays;
  final bool headerSwipeOnly;
  const AgendaPicker({
    super.key,
    required this.selected,
    required this.onDay,
    this.hasTasks,
    this.eventDays = const {},
    this.headerSwipeOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    final y = selected.year,
        m = selected.month,
        start = DateTime(y, m).weekday - 1;
    final days = DateTime(y, m + 1, 0).day;
    final scheme = Theme.of(context).colorScheme;
    final today = dayKey(DateTime.now());
    final canBack = y > 1900 || m > 1, canNext = y < 2200 || m < 12;
    void move(int delta) {
      if ((delta < 0 && !canBack) || (delta > 0 && !canNext)) return;
      onDay(calendarMove(selected, y, m + delta));
    }

    Widget dot(Color color) => Container(
      margin: const EdgeInsets.symmetric(horizontal: 1),
      width: 5,
      height: 5,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    Widget cell(int i) {
      if (i < 1 || i > days) return const Expanded(child: SizedBox());
      final d = DateTime(y, m, i), k = dayKey(d);
      final active = selected.day == i,
          task = hasTasks?.call(d) == true,
          google = eventDays.contains(k);
      return Expanded(
        child: Semantics(
          label: [
            if (k == today) tr('Hoy', 'Today'),
            pretty(d),
            '$y',
            if (task) tr('con tareas', 'with tasks'),
            if (google) tr('con eventos', 'with events'),
          ].join(', '),
          selected: active,
          button: true,
          child: InkWell(
            key: ValueKey('day-$k'),
            customBorder: const CircleBorder(),
            onTap: () => onDay(d),
            child: ExcludeSemantics(
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 170),
                alignment: Alignment.center,
                height: MediaQuery.sizeOf(context).height < 460 ? 38 : 44,
                decoration: BoxDecoration(
                  color: active
                      ? scheme.primary
                      : scheme.primary.withValues(alpha: 0),
                  shape: BoxShape.circle,
                  border: !active && k == today
                      ? Border.all(color: scheme.primary, width: 1.6)
                      : null,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      height: 23,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$i',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: active || k == today
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: active ? scheme.onPrimary : scheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 6,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (task)
                            dot(active ? scheme.onPrimary : scheme.primary),
                          if (google)
                            dot(active ? scheme.onPrimary : scheme.tertiary),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget swipe(Widget child) => GestureDetector(
      excludeFromSemantics: true,
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (e) {
        final v = e.primaryVelocity ?? 0;
        if (v.abs() > 140) move(v < 0 ? 1 : -1);
      },
      child: child,
    );
    final header = Row(
      children: [
        IconButton(
          tooltip: tr('Mes anterior', 'Previous month'),
          onPressed: canBack ? () => move(-1) : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: TextButton(
            key: const ValueKey('change-year'),
            onPressed: () async {
              final choice = await chooseYearAndMonth(context, selected);
              if (context.mounted && choice != null) onDay(choice);
            },
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    capitalize(
                      MaterialLocalizations.of(
                        context,
                      ).formatMonthYear(selected),
                    ),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  const Icon(Icons.expand_more, size: 20),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: tr('Mes siguiente', 'Next month'),
          onPressed: canNext ? () => move(1) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
    final calendar = Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          headerSwipeOnly ? swipe(header) : header,
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  for (final n in 'LMXJVSD'.split(''))
                    Expanded(
                      child: Center(
                        child: Text(
                          n,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          MonthMotion(
            month: y * 12 + m,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int row = 0; row * 7 < start + days; row++)
                  Row(
                    children: [
                      for (int col = 0; col < 7; col++)
                        cell(row * 7 + col - start + 1),
                    ],
                  ),
              ],
            ),
          ),
          if (eventDays.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  for (final label in [
                    tr('Tareas', 'Tasks'),
                    tr('Eventos', 'Events'),
                  ])
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        dot(
                          label == tr('Tareas', 'Tasks')
                              ? scheme.primary
                              : scheme.tertiary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          label,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
    return headerSwipeOnly ? calendar : swipe(calendar);
  }
}

Future<DateTime?> chooseQuestDate(BuildContext context, DateTime initial) {
  DateTime selected = initial;
  return showDialog<DateTime>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, update) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 410),
          child: SingleChildScrollView(
            primary: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AgendaPicker(
                  selected: selected,
                  onDay: (d) => update(() => selected = d),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                  child: OverflowBar(
                    alignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: Text(tr('Cancelar', 'Cancel')),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(c, selected),
                        child: Text(tr('Aceptar', 'OK')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
