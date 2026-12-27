import 'package:material_ui/material_ui.dart';
import 'vector.dart';
import 'spark.dart';
import 'i18n.dart';

/// Real examples from the same privacy-filtered daily record as RemoteViews.
class WidgetPreview extends StatelessWidget {
  const WidgetPreview(this.index, this.data, this.dateKey, {super.key});
  final int index;
  final Map<String, dynamic> data;
  final String dateKey;
  @override
  Widget build(BuildContext context) {
    final day = data['days'][dateKey] as Map;
    final n = day['streak'] as int,
        lit = day['lit'] as bool,
        level = day['level'] as int;
    final left = day['pending'] as int, total = day['total'] as int;
    final count = data['count'] as int;
    final accent = Color(data['accent'] as int);
    const mint = Color(0xff62e0bd), muted = Color(0xffc4c5da);
    Widget label(
      String v, {
      double size = 13,
      bool bold = false,
      Color color = muted,
      int lines = 1,
    }) => Text(
      v,
      maxLines: lines,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        height: 1.22,
        color: color,
        fontSize: size,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      ),
    );
    Widget group(Widget icon, List<Widget> info) => Row(
      children: [
        icon,
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: info,
          ),
        ),
      ],
    );
    final fire = group(StreakFlame(n, lit: lit, size: 43), [
      label('$n', size: 22, bold: true, color: Colors.white),
      label(n == 1 ? tr('día', 'day') : tr('días', 'days')),
    ]);
    final pass =
        group(Crest(rank: day['rank'], season: '', year: '', size: 44), [
          label(
            tr('Nv. $level', 'Lv. $level'),
            size: 17,
            bold: true,
            color: Colors.white,
          ),
          label(day['shield']),
        ]);
    final duo = Row(
      children: [
        Expanded(child: fire),
        Container(
          height: 32,
          width: 1,
          margin: const EdgeInsets.symmetric(horizontal: 10),
          color: Colors.white12,
        ),
        Expanded(child: pass),
      ],
    );
    final noteLabel = count == 0
        ? tr('Sin notas', 'No notes')
        : count == 1
        ? tr('1 nota', '1 note')
        : tr('$count notas', '$count notes');
    final noteNames = data['notes'] as String;
    final titles = day['tasks'] as String;
    final notes = group(
      Icon(
        Icons.sticky_note_2_rounded,
        color: accent,
        size: index == 4 ? 23 : 37,
      ),
      [
        label(
          index == 4 && noteNames.isNotEmpty
              ? '$noteLabel  ·  ${noteNames.split('\n').first}'
              : noteLabel,
          bold: true,
          size: index == 4 ? 14 : 18,
          color: Colors.white,
        ),
      ],
    );
    final done = left == 0;
    final tasks = group(
      SizedBox.square(
        dimension: 40,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: CircularProgressIndicator(
                value: total == 0 ? 1 : (total - left) / total,
                color: done ? mint : accent,
                strokeWidth: 4,
                strokeCap: StrokeCap.round,
                backgroundColor: const Color(0xff383949),
              ),
            ),
            Icon(
              done ? Icons.check_rounded : Icons.bolt_rounded,
              color: done ? mint : accent,
              size: 27,
            ),
          ],
        ),
      ),
      [
        label(
          done
              ? tr('Estás al día', 'You\'re up to date')
              : tr('Pendientes', 'Pending'),
          color: done ? mint : accent,
        ),
        label(
          done
              ? (total == 0
                    ? tr('Día libre', 'Free day')
                    : tr('$total de $total', '$total of $total'))
              : (left == 1
                    ? tr('1 tarea', '1 task')
                    : tr('$left tareas', '$left tasks')),
          bold: true,
          size: 18,
          color: Colors.white,
        ),
      ],
    );
    const div = Divider(height: 20, color: Colors.white12);
    final list = label(
      done
          ? tr('Nada pendiente para hoy', 'Nothing pending for today')
          : titles.isEmpty
          ? tr('Toca para ver las pendientes', 'Tap to see the pending ones')
          : titles,
      lines: 3,
    );
    return Center(
      child: Container(
        width: index == 0
            ? 136
            : index == 1 || index == 2
            ? 235
            : 320,
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 15),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xff141720), Color(0xff212330)],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xff3d404f)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: switch (index) {
            0 => [fire],
            1 => [tasks, div, list],
            2 => [
              notes,
              div,
              label(
                noteNames.isEmpty
                    ? tr('Toca para abrir Notas', 'Tap to open Notes')
                    : noteNames,
                lines: 3,
              ),
            ],
            3 => [duo],
            _ => [duo, div, tasks, const SizedBox(height: 8), list, div, notes],
          },
        ),
      ),
    );
  }
}
