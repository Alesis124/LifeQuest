import 'a11y.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'calendar_memory.dart' show Server;
import 'model.dart';
import 'style.dart';
import 'i18n.dart';

Future<dynamic> _server(String path, {String method = 'GET', Object? body}) =>
    api(path, method: method, body: body);

/// Retos de la semana: cosas que puede hacer cualquiera. A todo el mundo le
/// toca el mismo y se marca como una tarea más.
List<(String, int)> get weeklyChallenges => [
  (tr('Sal a caminar 20 minutos', 'Walk for 20 minutes'), 3),
  (tr('Lee diez páginas', 'Read ten pages'), 4),
  (tr('Haz tu cama al levantarte', 'Make your bed when you get up'), 5),
  (tr('Acuéstate antes de medianoche', 'Go to bed before midnight'), 4),
  (tr('Estira diez minutos', 'Stretch for ten minutes'), 4),
  (tr('Prepara una comida casera', 'Cook a homemade meal'), 2),
  (
    tr(
      'Apunta tres cosas buenas del día',
      'Write down three good things from your day',
    ),
    3,
  ),
  (tr('Ordena un rincón de casa', 'Tidy up a corner at home'), 2),
  (
    tr(
      'Dedica 20 minutos a algo que te guste',
      'Spend 20 minutes on something you enjoy',
    ),
    3,
  ),
  (
    tr(
      'Aprende algo nuevo durante 15 minutos',
      'Learn something new for 15 minutes',
    ),
    3,
  ),
  (
    tr(
      'Deja el móvil un rato antes de dormir',
      'Put your phone away for a while before sleeping',
    ),
    4,
  ),
  (
    tr(
      'Bebe un vaso de agua al levantarte',
      'Drink a glass of water when you get up',
    ),
    5,
  ),
  (
    tr(
      'Sal a que te dé el aire sin mirar el móvil',
      'Get some fresh air without looking at your phone',
    ),
    2,
  ),
  (tr('Planifica el día siguiente', 'Plan the next day'), 4),
  (
    tr(
      'Escribe o llama a alguien con quien hace tiempo que no hablas',
      'Text or call someone you haven\'t talked to in a while',
    ),
    1,
  ),
  (
    tr(
      'Borra del móvil lo que ya no uses',
      'Delete what you no longer use from your phone',
    ),
    1,
  ),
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
    title: tr('Reto: $title', 'Challenge: $title'),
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
  String get label =>
      habit ? title : tr('Quién suma más XP', 'Who earns more XP');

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
          title: tr('Reto con @$name: $title', 'Challenge with @$name: $title'),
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
        title: Text(
          tr('Retos', 'Challenges'),
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          [
            done >= week.target
                ? tr(
                    '¡Reto de la semana conseguido!',
                    'Challenge of the week completed!',
                  )
                : tr(
                    '${week.title} · ${joined ? "$done de ${week.target}" : "apúntate"}',
                    '${week.title} · ${joined ? "$done of ${week.target}" : "join"}',
                  ),
            if (invites > 0)
              invites == 1
                  ? tr('1 invitación por responder', '1 invitation to answer')
                  : tr(
                      '$invites invitaciones por responder',
                      '$invites invitations to answer',
                    ),
            if (running > 0)
              running == 1
                  ? tr(
                      '1 reto con amigos en marcha',
                      '1 challenge with friends in progress',
                    )
                  : tr(
                      '$running retos con amigos en marcha',
                      '$running challenges with friends in progress',
                    ),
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
      setState(
        () => error = tr(
          'Añade primero un amigo desde Perfil.',
          'First add a friend from Profile.',
        ),
      );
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
            tr('Reto de la semana', 'Challenge of the week'),
            style: TextStyle(color: context.lq.subtle, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Heading(
            Text(
              week.title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
            ),
          ),
          const SizedBox(height: 10),
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: (done / week.target).clamp(0, 1).toDouble(),
              minHeight: 8,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            done >= week.target
                ? tr(
                    '¡Conseguido! $done de ${week.target}',
                    'Done! $done of ${week.target}',
                  )
                : tr(
                    '$done de ${week.target} ${week.target == 1 ? "vez" : "días"} · hasta el domingo',
                    '$done of ${week.target} ${week.target == 1 ? "time" : "days"} · until Sunday',
                  ),
          ),
          if (wins > 0)
            Text(
              wins == 1
                  ? tr('1 semana conseguida', '1 week completed')
                  : tr('$wins semanas conseguidas', '$wins weeks completed'),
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
              label: Text(tr('Apuntarme', 'Join')),
            )
          else if (quest != null && game.due(now).contains(quest))
            FilledButton.tonalIcon(
              onPressed: () {
                widget.check(quest);
                setState(() {});
              },
              icon: Icon(today ? Icons.undo_rounded : Icons.check_rounded),
              label: Text(
                today
                    ? tr('Deshacer lo de hoy', 'Undo today\'s mark')
                    : tr('Hecho hoy', 'Done today'),
              ),
            ),
        ],
      ),
    );
  }

  Widget duel(Duel d) {
    final unit = d.habit ? tr('de ${d.days} días', 'of ${d.days} days') : 'XP';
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
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: value / top,
              minHeight: 7,
              borderRadius: BorderRadius.circular(7),
            ),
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
            Heading(
              Text(
                d.label,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
            ),
            if (!d.accepted) ...[
              Text(
                d.incoming
                    ? tr(
                        'Te reta durante ${d.days} días. Al aceptar verá tu marca de este reto.',
                        'Challenges you for ${d.days} days. If you accept, they will see your score in this challenge.',
                      )
                    : tr(
                        'Esperando a que acepte · ${d.days} días',
                        'Waiting for them to accept · ${d.days} days',
                      ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  if (d.incoming)
                    FilledButton(
                      onPressed: busy ? null : () => answer(d, 'accept'),
                      child: Text(tr('Aceptar', 'Accept')),
                    ),
                  TextButton(
                    onPressed: busy ? null : () => answer(d, 'remove'),
                    child: Text(
                      d.incoming
                          ? tr('Rechazar', 'Decline')
                          : tr('Cancelar', 'Cancel'),
                    ),
                  ),
                ],
              ),
            ] else ...[
              score(tr('Tú', 'You'), d.mine),
              score('@${d.name}', d.theirs),
              const SizedBox(height: 8),
              Text(
                d.over
                    ? d.mine == d.theirs
                          ? tr('Empate.', 'Tie.')
                          : d.mine > d.theirs
                          ? tr('🏆 Has ganado.', '🏆 You won.')
                          : tr('Ha ganado @${d.name}.', '@${d.name} won.')
                    : d.left == 1
                    ? tr('Termina hoy.', 'Ends today.')
                    : tr('Quedan ${d.left} días.', '${d.left} days left.'),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: busy ? null : () => answer(d, 'remove'),
                  child: Text(
                    d.over
                        ? tr('Quitar', 'Remove')
                        : tr('Abandonar', 'Give up'),
                  ),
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
      title: Text(tr('Retos', 'Challenges')),
      actions: [
        if (widget.online)
          IconButton(
            tooltip: tr('Actualizar retos', 'Refresh challenges'),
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
              Heading(
                Text(
                  tr('Con amigos', 'With friends'),
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
                ),
              ),
              if (!widget.online)
                Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    tr(
                      'Con una cuenta puedes retar a tus amigos.',
                      'With an account you can challenge your friends.',
                    ),
                  ),
                )
              else ...[
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: busy ? null : create,
                  icon: const Icon(Icons.sports_kabaddi_rounded),
                  label: Text(tr('Retar a un amigo', 'Challenge a friend')),
                ),
                if (busy) const LoadingBar(),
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
    return tr(
      'Ya tenéis cinco retos sin terminar.',
      'You already have five unfinished challenges together.',
    );
  }
  if (text.contains('Not found')) {
    return tr(
      'El servidor todavía no tiene los retos. Actualízalo.',
      'The server does not have challenges yet. Update it.',
    );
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
    title: Text(tr('Retar a un amigo', 'Challenge a friend')),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: friend,
            decoration: InputDecoration(labelText: tr('Amigo', 'Friend')),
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
            decoration: InputDecoration(
              labelText: tr('Tipo de reto', 'Type of challenge'),
            ),
            items: [
              DropdownMenuItem(
                value: 'xp',
                child: Text(tr('Quién suma más XP', 'Who earns more XP')),
              ),
              DropdownMenuItem(
                value: 'habit',
                child: Text(tr('Un hábito los dos', 'A habit for both')),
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
                labelText: tr('¿Qué vais a hacer?', 'What will you do?'),
                errorText: error,
              ),
            ),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: days,
            decoration: InputDecoration(labelText: tr('Duración', 'Duration')),
            items: [
              DropdownMenuItem(value: 3, child: Text(tr('3 días', '3 days'))),
              DropdownMenuItem(value: 7, child: Text(tr('7 días', '7 days'))),
              DropdownMenuItem(
                value: 14,
                child: Text(tr('14 días', '14 days')),
              ),
            ],
            onChanged: (v) => days = v!,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('Cancelar', 'Cancel')),
      ),
      FilledButton(
        onPressed: () {
          if (kind == 'habit' && title.text.trim().isEmpty) {
            setState(
              () => error = tr('Escribe el hábito.', 'Write the habit.'),
            );
            return;
          }
          Navigator.pop(context, <String, Object>{
            'name': friend,
            'kind': kind,
            'title': title.text.trim(),
            'days': days,
          });
        },
        child: Text(tr('Enviar', 'Send')),
      ),
    ],
  );
}
