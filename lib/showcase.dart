import 'a11y.dart';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'achievements.dart';
import 'model.dart';
import 'style.dart';
import 'vector.dart';
import 'i18n.dart';

const _glyphs = <String, IconData>{
  'flag': Icons.flag_rounded,
  'check': Icons.task_alt_rounded,
  'rocket': Icons.rocket_launch_rounded,
  'bolt': Icons.bolt_rounded,
  'thunder': Icons.flash_on_rounded,
  'fire': Icons.local_fire_department_rounded,
  'crown': Icons.workspace_premium_rounded,
  'medal': Icons.military_tech_rounded,
  'gem': Icons.diamond_rounded,
  'note': Icons.sticky_note_2_rounded,
  'sun': Icons.wb_sunny_rounded,
  'moon': Icons.dark_mode_rounded,
  'speed': Icons.speed_rounded,
  'replay': Icons.replay_rounded,
  'party': Icons.celebration_rounded,
};

Path _shape(BadgeShape shape, Size size) {
  final c = size.center(Offset.zero);
  final r = size.shortestSide / 2;
  Path polygon(int points, {double inner = 1, double turn = 0}) {
    final path = Path();
    final total = inner == 1 ? points : points * 2;
    for (var i = 0; i < total; i++) {
      final radius = inner != 1 && i.isOdd ? r * inner : r;
      final a = -math.pi / 2 + turn + 2 * math.pi * i / total;
      final p = c + Offset(math.cos(a), math.sin(a)) * radius;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  switch (shape) {
    case BadgeShape.circle:
      return Path()..addOval(Rect.fromCircle(center: c, radius: r));
    case BadgeShape.hexagon:
      return polygon(6);
    case BadgeShape.pentagon:
      return polygon(5);
    case BadgeShape.octagon:
      return polygon(8, turn: math.pi / 8);
    case BadgeShape.diamond:
      return polygon(4);
    case BadgeShape.star:
      return polygon(5, inner: .62);
    case BadgeShape.burst:
      return polygon(12, inner: .82);
    case BadgeShape.shield:
      final w = size.width, h = size.height;
      return Path()
        ..moveTo(w * .5, 0)
        ..lineTo(w * .92, h * .15)
        ..lineTo(w * .92, h * .52)
        ..quadraticBezierTo(w * .9, h * .82, w * .5, h)
        ..quadraticBezierTo(w * .1, h * .82, w * .08, h * .52)
        ..lineTo(w * .08, h * .15)
        ..close();
  }
}

class _BadgePainter extends CustomPainter {
  final BadgeShape shape;
  final Color color;
  final bool unlocked;
  const _BadgePainter(this.shape, this.color, this.unlocked);
  @override
  void paint(Canvas canvas, Size size) {
    final path = _shape(shape, size);
    final paint = Paint();
    if (unlocked) {
      paint.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color.lerp(color, Colors.white, .28)!, color],
      ).createShader(Offset.zero & size);
    } else {
      paint.color = color;
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_BadgePainter old) =>
      old.shape != shape || old.color != color || old.unlocked != unlocked;
}

/// Bloqueado: solo la sombra de la forma. Desbloqueado: color y dibujo.
class BadgeArt extends StatelessWidget {
  final Achievement achievement;
  final bool unlocked;
  final double size;
  const BadgeArt(
    this.achievement, {
    super.key,
    required this.unlocked,
    this.size = 56,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: unlocked
        ? tr('Desbloqueado', 'Unlocked')
        : tr('Bloqueado', 'Locked'),
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _BadgePainter(
          achievement.shape,
          unlocked
              ? Color(achievement.color)
              : context.lq.subtle.withValues(alpha: .28),
          unlocked,
        ),
        child: unlocked
            ? Icon(
                _glyphs[achievement.glyph],
                color: Colors.white,
                size: size * .44,
              )
            : null,
      ),
    ),
  );
}

/// Con la letra muy grande, el botón baja a otra línea en vez de salirse.
Widget _title(String text, {Widget? action}) => SizedBox(
  width: double.infinity,
  child: Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Heading(
        Text(
          text,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
      ),
      ?action,
    ],
  ),
);

/// Pases y logros del perfil, siempre centrados sean uno o cinco.
class ProfileShowcase extends StatelessWidget {
  final Game game;
  final DateTime now;
  final VoidCallback onPass, onAll, onEdit;
  const ProfileShowcase({
    super.key,
    required this.game,
    required this.now,
    required this.onPass,
    required this.onAll,
    required this.onEdit,
  });
  @override
  Widget build(BuildContext context) {
    final unlocked = unlockedAchievements(game, now);
    final pinned = pinnedAchievements(game, unlocked);
    final passes = shownPasses(game, now);
    final current = dayKey(Season.at(now).start);
    final edit = IconButton(
      tooltip: tr(
        'Personalizar pases y logros',
        'Customize passes and achievements',
      ),
      onPressed: onEdit,
      icon: const Icon(Icons.tune_rounded),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Frost(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 14),
              child: Column(
                children: [
                  _title(tr('Pases', 'Passes'), action: edit),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      for (final p in passes)
                        MergeSemantics(
                          child: Semantics(
                            button: p.key == current,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: p.key == current ? onPass : null,
                              child: SizedBox(
                                width: 72,
                                child: Column(
                                  children: [
                                    Crest(
                                      rank: p.rank,
                                      season: p.season.id,
                                      year: p.season.year,
                                      size: p.key == current ? 66 : 54,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      p.key == current
                                          ? tr('Actual', 'Current')
                                          : p.season.id,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: context.lq.subtle,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!game.showcase.hideAchievements) ...[
          const SizedBox(height: 16),
          Frost(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 8, 10),
                child: Column(
                  children: [
                    _title(
                      tr('Logros', 'Achievements'),
                      action: TextButton(
                        onPressed: onAll,
                        child: Text(tr('Ver todos', 'See all')),
                      ),
                    ),
                    if (pinned.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          tr(
                            'Completa tareas para desbloquear tu primer logro.',
                            'Complete tasks to unlock your first achievement.',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: context.lq.subtle),
                        ),
                      )
                    else
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final a in pinned)
                            SizedBox(
                              width: 62,
                              child: Semantics(
                                label: tr(
                                  'Logro ${a.name}',
                                  'Achievement ${a.name}',
                                ),
                                excludeSemantics: true,
                                child: Column(
                                  children: [
                                    BadgeArt(a, unlocked: true, size: 50),
                                    const SizedBox(height: 4),
                                    Text(
                                      a.name,
                                      maxLines: 2,
                                      textAlign: TextAlign.center,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Todos los logros: los conseguidos en color y el resto en silueta.
class AchievementsPage extends StatelessWidget {
  final Game game;
  final DateTime now;
  const AchievementsPage({super.key, required this.game, required this.now});
  @override
  Widget build(BuildContext context) {
    final unlocked = unlockedAchievements(game, now);
    final count = achievements.where((a) => unlocked.contains(a.id)).length;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Logros', 'Achievements'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              tr(
                '$count de ${achievements.length} desbloqueados',
                '$count of ${achievements.length} unlocked',
              ),
              style: TextStyle(color: context.lq.subtle),
            ),
            const SizedBox(height: 8),
            for (final a in [
              ...achievements.where((a) => unlocked.contains(a.id)),
              ...achievements.where((a) => !unlocked.contains(a.id)),
            ])
              ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 4),
                leading: BadgeArt(a, unlocked: unlocked.contains(a.id)),
                title: Text(
                  a.secret && !unlocked.contains(a.id)
                      ? tr('Logro secreto', 'Secret achievement')
                      : a.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  a.secret && !unlocked.contains(a.id)
                      ? tr(
                          'Sigue usando LifeQuest para descubrirlo.',
                          'Keep using LifeQuest to discover it.',
                        )
                      : a.how,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Elegir qué se enseña en el perfil y en qué orden.
class ShowcasePage extends StatefulWidget {
  final Game Function() read;
  final void Function(void Function(Game)) change;
  const ShowcasePage({super.key, required this.read, required this.change});
  @override
  State<ShowcasePage> createState() => _ShowcasePageState();
}

class _ShowcasePageState extends State<ShowcasePage> {
  void save(void Function(Game) edit) {
    widget.change(edit);
    setState(() {});
  }

  Widget ordered<T>({
    required List<T> items,
    required String Function(T) id,
    required Widget Function(T) leading,
    required String Function(T) label,
    required bool Function(T) fixed,
    required void Function(List<String>) onChanged,
  }) => ReorderableListView(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    buildDefaultDragHandles: false,
    onReorderItem: (from, to) {
      final ids = [for (final x in items) id(x)];
      ids.insert(to, ids.removeAt(from));
      onChanged(ids);
    },
    children: [
      for (final (i, item) in items.indexed)
        ListTile(
          key: ValueKey(id(item)),
          contentPadding: EdgeInsets.zero,
          leading: leading(item),
          title: Text(label(item)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!fixed(item))
                IconButton(
                  tooltip: tr('Quitar del perfil', 'Remove from profile'),
                  onPressed: () => onChanged([
                    for (final x in items)
                      if (id(x) != id(item)) id(x),
                  ]),
                  icon: const Icon(Icons.close_rounded),
                ),
              ReorderableDragStartListener(
                index: i,
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.drag_handle_rounded),
                ),
              ),
            ],
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final game = widget.read();
    final now = DateTime.now();
    final unlocked = unlockedAchievements(game, now);
    final pinned = pinnedAchievements(game, unlocked);
    final shown = shownPasses(game, now);
    final history = passHistory(game, now);
    final current = history.first.key;
    final previous = shown.where((p) => p.key != current).length;
    void setPinned(List<String> ids) => save((g) => g.showcase.pinned = ids);
    void setPasses(List<String> ids) => save((g) => g.showcase.passes = ids);
    String passLabel(PassRecord p) =>
        '${p.season.id} · ${p.season.year} · ${ranks[p.rank]}';
    Widget crest(PassRecord p) =>
        Crest(rank: p.rank, season: p.season.id, year: p.season.year, size: 40);
    final hidden = history.where((p) => !shown.any((s) => s.key == p.key));
    final free = achievements.where(
      (a) => unlocked.contains(a.id) && !pinned.any((p) => p.id == a.id),
    );
    final claimed = game.claimed.toList()..sort();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr('Pases y logros del perfil', 'Profile passes and achievements'),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _title(tr('Pases en el perfil', 'Passes on the profile')),
            Text(
              tr(
                'El actual se ve siempre. Puedes añadir hasta 3 anteriores y '
                    'arrastrarlos para ordenarlos.',
                'The current one is always shown. You can add up to 3 previous ones and drag them into order.',
              ),
            ),
            ordered<PassRecord>(
              items: shown,
              id: (p) => p.key,
              leading: crest,
              label: passLabel,
              fixed: (p) => p.key == current,
              onChanged: setPasses,
            ),
            for (final p in hidden)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: crest(p),
                title: Text(passLabel(p)),
                trailing: IconButton(
                  tooltip: tr('Añadir al perfil', 'Add to profile'),
                  onPressed: previous >= maxPreviousPasses
                      ? null
                      : () => setPasses([for (final s in shown) s.key, p.key]),
                  icon: const Icon(Icons.add_rounded),
                ),
              ),
            if (history.length == 1)
              Text(
                tr(
                  'Cuando termine una temporada podrás enseñar ese pase aquí.',
                  'When a season ends you will be able to show that pass here.',
                ),
                style: TextStyle(color: context.lq.subtle),
              ),
            const Divider(height: 32),
            _title(tr('Logros', 'Achievements')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                tr(
                  'Mostrar logros en el perfil',
                  'Show achievements on the profile',
                ),
              ),
              value: !game.showcase.hideAchievements,
              onChanged: (v) => save((g) => g.showcase.hideAchievements = !v),
            ),
            Text(
              tr(
                'En el perfil: ${pinned.length} de $maxPinnedAchievements',
                'On the profile: ${pinned.length} of $maxPinnedAchievements',
              ),
            ),
            ordered<Achievement>(
              items: pinned,
              id: (a) => a.id,
              leading: (a) => BadgeArt(a, unlocked: true, size: 40),
              label: (a) => a.name,
              fixed: (_) => false,
              onChanged: setPinned,
            ),
            for (final a in free)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: BadgeArt(a, unlocked: true, size: 40),
                title: Text(a.name),
                trailing: IconButton(
                  tooltip: tr('Añadir al perfil', 'Add to profile'),
                  onPressed: pinned.length >= maxPinnedAchievements
                      ? null
                      : () => setPinned([for (final p in pinned) p.id, a.id]),
                  icon: const Icon(Icons.add_rounded),
                ),
              ),
            if (claimed.isNotEmpty) ...[
              const Divider(height: 32),
              _title(tr('Insignias reclamadas', 'Claimed badges')),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final key in claimed)
                    Crest(
                      rank: int.parse(key.split('|')[1]),
                      season: key.split('|')[0],
                      year: key.split('|')[2],
                      size: 54,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
