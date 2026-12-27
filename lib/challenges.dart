import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'calendar_memory.dart' show Server;
import 'model.dart';
import 'style.dart';

Future<dynamic> _server(String path, {String method = 'GET', Object? body}) =>
    api(path, method: method, body: body);

/// Retos de la semana: cosas que puede hacer cualquiera. A todo el mundo le
/// toca el mismo y se marca como una tarea más.
const weeklyChallenges = [
  ('Sal a caminar 20 minutos', 3),
  ('Lee diez páginas', 4),
  ('Haz tu cama al levantarte', 5),
  ('Acuéstate antes de medianoche', 4),
  ('Estira diez minutos', 4),
  ('Prepara una comida casera', 2),
  ('Apunta tres cosas buenas del día', 3),
  ('Ordena un rincón de casa', 2),
  ('Dedica 20 minutos a algo que te guste', 3),
  ('Aprende algo nuevo durante 15 minutos', 3),
  ('Deja el móvil un rato antes de dormir', 4),
  ('Bebe un vaso de agua al levantarte', 5),
  ('Sal a que te dé el aire sin mirar el móvil', 2),
  ('Planifica el día siguiente', 4),
  ('Escribe o llama a alguien con quien hace tiempo que no hablas', 1),
  ('Borra del móvil lo que ya no uses', 1),
];

class Weekly {
  final String id, title;
  final int target;
  final DateTime monday;
  const Weekly(this.id, this.title, this.target, this.monday);
  DateTime get sunday => DateTime(monday.year, monday.month, monday.day + 6);

  factory Weekly.at(DateTime now) {
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final week = dayDistance(DateTime(2026, 1, 5), monday) ~/ 7;
    final (title, target) = weeklyChallenges[week % weeklyChallenges.length];
    return Weekly('reto-s${dayKey(monday)}', title, target, monday);
  }

  /// La tarea de esta semana, desde hoy hasta el domingo. No afecta a la racha.
  Quest quest(DateTime now) => Quest(
    id: id,
    title: 'Reto: $title',
    start: dayKey(now),
    end: dayKey(sunday),
    frequency: 'repeat',
    required: false,
  );

  bool joined(Game game) => game.quests.any((q) => q.id == id);
  int progress(Game game) =>
      game.completions.keys.where((k) => k.startsWith('$id@')).length;
}

/// Semanas en las que se llegó al objetivo.
int weeklyWins(Game game) {
  final days = <String, int>{};
  for (final k in game.completions.keys) {
    if (!k.startsWith('reto-s')) continue;
    final id = k.split('@').first;
    days[id] = (days[id] ?? 0) + 1;
  }
  var wins = 0;
  for (final e in days.entries) {
    final monday = DateTime.tryParse(e.key.substring(6));
    if (monday != null && e.value >= Weekly.at(monday).target) wins++;
  }
  return wins;
}

/// Un reto entre dos amigos, tal como lo cuenta el servidor.
class Duel {
  final int id, days, mine, theirs, left;
  final String kind, title, name, start, end;
  final bool incoming, accepted, over;
  const Duel({
    required this.id,
    required this.kind,
    required this.name,
    required this.days,
    this.title = '',
    this.start = '',
    this.end = '',
    this.incoming = false,
    this.accepted = false,
    this.over = false,
    this.mine = 0,
    this.theirs = 0,
    this.left = 0,
  });
  bool get habit => kind == 'habit';
  String get questId => 'reto-f$id';
  String get label => habit ? title : 'Quién suma más XP';

  static List<Duel> list(Object? data) => [
    if (data is List)
      for (final d in data.whereType<Map>())
        if (d['id'] is int && d['name'] is String)
          Duel(
            id: d['id'],
            kind: '${d['kind']}',
            name: d['name'],
            days: d['days'] as int? ?? 1,
            title: d['title'] as String? ?? '',
            start: d['start'] as String? ?? '',
            end: d['end'] as String? ?? '',
            incoming: d['incoming'] == true,
            accepted: d['accepted'] == true,
            over: d['over'] == true,
            mine: d['mine'] as int? ?? 0,
            theirs: d['theirs'] as int? ?? 0,
            left: d['left'] as int? ?? 0,
          ),
  ];

  /// Los retos de hábito aceptados se marcan como una tarea diaria.
  Quest? quest() => !habit || !accepted || over || start.isEmpty
      ? null
      : Quest(
          id: questId,
          title: 'Reto con @$name: $title',
          start: start,
          end: end,
          frequency: 'repeat',
          required: false,
        );
}

/// Qué tareas crear y cuáles retirar según los retos del servidor. `seen`
/// recuerda las que puso esta app: si borraste una, no vuelve.
({List<Quest> fresh, List<Quest> gone, List<String> seen}) planDuels(
  List<Quest> quests,
  List<Duel> duels,
  List<String> seen,
  String today,
) {
  final ids = {for (final d in duels) d.questId};
  final wanted = [for (final d in duels) ?d.quest()];
  final next = {...seen, for (final q in wanted) q.id}.toList();
  return (
    fresh: [
      for (final q in wanted)
        if (!seen.contains(q.id) && !quests.any((x) => x.id == q.id)) q,
    ],
    // Cancelado o abandonado y todavía sin terminar.
    gone: [
      for (final q in quests)
        if (seen.contains(q.id) &&
            !ids.contains(q.id) &&
            q.end.compareTo(today) >= 0)
          q,
    ],
    seen: next.length > 100 ? next.sublist(next.length - 100) : next,
  );
}

/// Tarjeta de la pantalla Hoy.
class ChallengeCard extends StatelessWidget {
  final Game game;
  final DateTime now;
  final List<Duel> duels;
  final VoidCallback onOpen;
  const ChallengeCard({
    super.key,
    required this.game,
    required this.now,
    required this.duels,
    required this.onOpen,
  });
  @override
  Widget build(BuildContext context) {
    final week = Weekly.at(now),
        done = week.progress(game),
        joined = week.joined(game),
        invites = duels.where((d) => d.incoming && !d.accepted).length,
        running = duels.where((d) => d.accepted && !d.over).length;
    return Card(
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        leading: Icon(Icons.flag_rounded, color: context.lq.lilac),
        title: const Text(
          'Retos',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          [
            done >= week.target
                ? '¡Reto de la semana conseguido!'
                : '${week.title} · ${joined ? "$done de ${week.target}" : "apúntate"}',
            if (invites > 0)
              invites == 1
                  ? '1 invitación por responder'
                  : '$invites invitaciones por responder',
            if (running > 0)
              running == 1
                  ? '1 reto con amigos en marcha'
                  : '$running retos con amigos en marcha',
          ].join('\n'),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onOpen,
      ),
    );
  }
}

class ChallengesPage extends StatefulWidget {
  final Game Function() read;
  final DateTime Function() now;

  /// Añade la tarea de un reto.
  final void Function(Quest) add;

  /// Marca o desmarca hoy.
  final void Function(Quest) check;
  final void Function(List<Duel>) onDuels;

  /// Sin cuenta no hay retos entre amigos.
  final bool online;
  final Server server;
  const ChallengesPage({
    super.key,
    required this.read,
    required this.now,
    required this.add,
    required this.check,
    required this.onDuels,
    required this.online,
    this.server = _server,
  });
  @override
  State<ChallengesPage> createState() => _ChallengesPageState();
}

class _ChallengesPageState extends State<ChallengesPage> {
  List<Duel> duels = [];
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    // Pedir los retos puede sincronizar y redibujar la pantalla de detrás:
    // hay que esperar a que termine este primer dibujo.
    if (widget.online) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) load();
      });
    }
  }

  Future<void> load() => run(() async {});

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      final next = Duel.list(await widget.server('/challenges'));
      if (!mounted) return;
      duels = next;
      widget.onDuels(next);
    } catch (e) {
      if (mounted) error = challengeIssue(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> answer(Duel d, String what) => run(() async {
    await widget.server('/challenges/${d.id}/$what', method: 'POST');
  });

  Future<void> create() async {
    List<String> friends = [];
    await run(() async {
      final data = await widget.server('/friends');
      friends = [
        for (final f in (data as List).whereType<Map>())
          if (f['accepted'] == 1 || f['accepted'] == true) f['name'] as String,
      ];
    });
    if (!mounted || error != null) return;
    if (friends.isEmpty) {
      setState(() => error = 'Añade primero un amigo desde Perfil.');
      return;
    }
    final value = await showDialog<Map<String, Object>>(
      context: context,
      builder: (_) => _NewDuel(friends),
    );
    if (value == null || !mounted) return;
    await run(() async {
      await widget.server('/challenges', method: 'POST', body: value);
    });
  }

  Widget weekly() {
    final game = widget.read(), now = widget.now();
    final week = Weekly.at(now),
        done = week.progress(game),
        joined = week.joined(game);
    final quest = game.quests.where((q) => q.id == week.id).firstOrNull;
    final today = quest != null && game.done(quest, now);
    final wins = weeklyWins(game);
    return Panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Reto de la semana',
            style: TextStyle(color: context.lq.subtle, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            week.title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: (done / week.target).clamp(0, 1).toDouble(),
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
          ),
          const SizedBox(height: 6),
          Text(
            done >= week.target
                ? '¡Conseguido! $done de ${week.target}'
                : '$done de ${week.target} ${week.target == 1 ? "vez" : "días"} · hasta el domingo',
          ),
          if (wins > 0)
            Text(
              wins == 1 ? '1 semana conseguida' : '$wins semanas conseguidas',
              style: TextStyle(color: context.lq.subtle, fontSize: 13),
            ),
          const SizedBox(height: 12),
          if (!joined)
            FilledButton.icon(
              onPressed: () {
                widget.add(week.quest(now));
                setState(() {});
              },
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Apuntarme'),
            )
          else if (quest != null && game.due(now).contains(quest))
            FilledButton.tonalIcon(
              onPressed: () {
                widget.check(quest);
                setState(() {});
              },
              icon: Icon(today ? Icons.undo_rounded : Icons.check_rounded),
              label: Text(today ? 'Deshacer lo de hoy' : 'Hecho hoy'),
            ),
        ],
      ),
    );
  }

  Widget duel(Duel d) {
    final unit = d.habit ? 'de ${d.days} días' : 'XP';
    final top = [
      d.mine,
      d.theirs,
      d.habit ? d.days : 1,
    ].reduce((a, b) => a > b ? a : b);
    Widget score(String who, int value) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('$who: $value $unit'),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: value / top,
            minHeight: 7,
            borderRadius: BorderRadius.circular(7),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '@${d.name}',
              style: TextStyle(color: context.lq.subtle, fontSize: 13),
            ),
            Text(
              d.label,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            if (!d.accepted) ...[
              Text(
                d.incoming
                    ? 'Te reta durante ${d.days} días. Al aceptar verá tu marca de este reto.'
                    : 'Esperando a que acepte · ${d.days} días',
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  if (d.incoming)
                    FilledButton(
                      onPressed: busy ? null : () => answer(d, 'accept'),
                      child: const Text('Aceptar'),
                    ),
                  TextButton(
                    onPressed: busy ? null : () => answer(d, 'remove'),
                    child: Text(d.incoming ? 'Rechazar' : 'Cancelar'),
                  ),
                ],
              ),
            ] else ...[
              score('Tú', d.mine),
              score('@${d.name}', d.theirs),
              const SizedBox(height: 8),
              Text(
                d.over
                    ? d.mine == d.theirs
                          ? 'Empate.'
                          : d.mine > d.theirs
                          ? '🏆 Has ganado.'
                          : 'Ha ganado @${d.name}.'
                    : d.left == 1
                    ? 'Termina hoy.'
                    : 'Quedan ${d.left} días.',
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: busy ? null : () => answer(d, 'remove'),
                  child: Text(d.over ? 'Quitar' : 'Abandonar'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Retos'),
      actions: [
        if (widget.online)
          IconButton(
            tooltip: 'Actualizar retos',
            onPressed: busy ? null : load,
            icon: const Icon(Icons.refresh_rounded),
          ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              weekly(),
              const SizedBox(height: 20),
              const Text(
                'Con amigos',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
              ),
              if (!widget.online)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('Con una cuenta puedes retar a tus amigos.'),
                )
              else ...[
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: busy ? null : create,
                  icon: const Icon(Icons.sports_kabaddi_rounded),
                  label: const Text('Retar a un amigo'),
                ),
                if (busy) const LinearProgressIndicator(),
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
                for (final d in duels) duel(d),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

String challengeIssue(Object e) {
  final text = e.toString();
  if (text.contains('Too many challenges')) {
    return 'Ya tenéis cinco retos sin terminar.';
  }
  if (text.contains('Not found')) {
    return 'El servidor todavía no tiene los retos. Actualízalo.';
  }
  return apiErrorMessage(e);
}

class _NewDuel extends StatefulWidget {
  final List<String> friends;
  const _NewDuel(this.friends);
  @override
  State<_NewDuel> createState() => _NewDuelState();
}

class _NewDuelState extends State<_NewDuel> {
  late String friend = widget.friends.first;
  String kind = 'xp';
  int days = 7;
  final title = TextEditingController();
  String? error;

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Retar a un amigo'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: friend,
            decoration: const InputDecoration(labelText: 'Amigo'),
            items: [
              for (final f in widget.friends)
                DropdownMenuItem(value: f, child: Text('@$f')),
            ],
            onChanged: (v) => friend = v!,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: kind,
            decoration: const InputDecoration(labelText: 'Tipo de reto'),
            items: const [
              DropdownMenuItem(value: 'xp', child: Text('Quién suma más XP')),
              DropdownMenuItem(
                value: 'habit',
                child: Text('Un hábito los dos'),
              ),
            ],
            onChanged: (v) => setState(() => kind = v!),
          ),
          if (kind == 'habit') ...[
            const SizedBox(height: 12),
            TextField(
              controller: title,
              maxLength: 80,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: '¿Qué vais a hacer?',
                errorText: error,
              ),
            ),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: days,
            decoration: const InputDecoration(labelText: 'Duración'),
            items: const [
              DropdownMenuItem(value: 3, child: Text('3 días')),
              DropdownMenuItem(value: 7, child: Text('7 días')),
              DropdownMenuItem(value: 14, child: Text('14 días')),
            ],
            onChanged: (v) => days = v!,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (kind == 'habit' && title.text.trim().isEmpty) {
            setState(() => error = 'Escribe el hábito.');
            return;
          }
          Navigator.pop(context, <String, Object>{
            'name': friend,
            'kind': kind,
            'title': title.text.trim(),
            'days': days,
          });
        },
        child: const Text('Enviar'),
      ),
    ],
  );
}
