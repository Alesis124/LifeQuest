import 'a11y.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'avatar.dart';
import 'friends.dart';
import 'motion.dart';
import 'spark.dart';
import 'style.dart';
import 'i18n.dart';

Map<String, String> get rankPeriods => {
  'day': tr('Hoy', 'Today'),
  'week': tr('Semana', 'Week'),
  'month': tr('Mes', 'Month'),
  'season': tr('Temporada', 'Season'),
};

class Standing {
  final String name;
  final int xp, level, pass, place;
  const Standing(this.name, this.xp, this.level, this.pass, this.place);
  static List<Standing> sorted(List data) {
    final rows = data
        .whereType<Map>()
        .where(
          (row) =>
              row['name'] is String &&
              (row['name'] as String).trim().isNotEmpty &&
              row['xp'] is int &&
              row['xp'] >= 0,
        )
        .toList();
    rows.sort((a, b) {
      final d = (b['xp'] as int).compareTo(a['xp']);
      return d == 0
          ? (a['name'] as String).toLowerCase().compareTo(
              (b['name'] as String).toLowerCase(),
            )
          : d;
    });
    final result = <Standing>[];
    for (final r in rows) {
      final place = result.isNotEmpty && result.last.xp == r['xp']
          ? result.last.place
          : result.length + 1;
      result.add(
        Standing(
          r['name'],
          r['xp'],
          r['level'] as int? ?? 1,
          r['season_level'] as int? ?? 1,
          place,
        ),
      );
    }
    return result;
  }
}

class SocialPage extends StatefulWidget {
  final Future<void> Function() sync;
  final Future<dynamic> Function(String) read;
  final Future<void> Function(bool)? changeVisibility;
  final Future<String> Function(String)? sendInvite;
  final VoidCallback? openFriends;
  final VoidCallback? openChallenges;
  final Color? frameColor;
  const SocialPage({
    this.frameColor,
    super.key,
    required this.sync,
    this.read = api,
    this.changeVisibility,
    this.sendInvite,
    this.openFriends,
    this.openChallenges,
  });
  @override
  State<SocialPage> createState() => _SocialPageState();
}

class _SocialPageState extends State<SocialPage> {
  String period = 'day', name = '', error = '';
  String? code;
  List<Standing> rows = [];
  bool visible = false, busy = true, writing = false, ready = false;
  int ticket = 0, revision = 0;
  Future<void>? _profileRequest;

  @override
  void initState() {
    super.initState();
    // Sync changes Home's state. Its first build must finish before we ask
    // it to rebuild. Keep the loading bar visible during that first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ticket == 0) load(refresh: true);
    });
  }

  Future<void> _refreshProfile() async {
    await widget.sync();
    if (!mounted) return;
    final p = await widget.read('/profile');
    if (!mounted) return;
    name = p['name'] as String;
    code = onlineCardCode(p['code'] as String?);
    visible = p['visible'] == 1 || p['visible'] == true;
    ready = true;
  }

  Future<void> load({bool refresh = false, String? choose}) async {
    final n = ++ticket;
    final next = choose ?? period;
    setState(() {
      busy = true;
      error = '';
      if (period != next) {
        rows = [];
        period = next;
      }
    });
    try {
      // A period change may arrive while the sync or profile read is still
      // pending. Share that work and only fetch the latest selected period.
      if (refresh || !ready || _profileRequest != null) {
        await (_profileRequest ??= _refreshProfile().whenComplete(() {
          _profileRequest = null;
        }));
        if (!mounted || ticket != n) return;
      }
      final data = await widget.read('/ranking?period=$next');
      if (!mounted || ticket != n) return;
      rows = Standing.sorted(data as List);
      revision++;
    } catch (e) {
      if (mounted && ticket == n) error = apiErrorMessage(e);
    } finally {
      if (mounted && ticket == n) setState(() => busy = false);
    }
  }

  Future<void> visibility(bool value) async {
    if (writing || busy) return;
    setState(() => writing = true);
    try {
      if (widget.changeVisibility != null) {
        await widget.changeVisibility!(value);
      } else {
        await api('/visibility', method: 'PUT', body: {'visible': value});
      }
      if (mounted) setState(() => visible = value);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(apiErrorMessage(e))));
    } finally {
      if (mounted) setState(() => writing = false);
    }
  }

  Future<void> add() async {
    final target = await askFriend(context, ownCode: code, handle: name);
    if (!mounted || target == null) return;
    setState(() => writing = true);
    try {
      var message = tr('Solicitud enviada.', 'Request sent.');
      if (widget.sendInvite != null) {
        message = await widget.sendInvite!(target);
      } else {
        await api('/friends/request', method: 'POST', body: {'name': target});
      }
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            action: widget.openFriends == null
                ? null
                : SnackBarAction(
                    label: tr('Ver amigos', 'See friends'),
                    onPressed: widget.openFriends!,
                  ),
          ),
        );
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendIssue(e))));
    } finally {
      if (mounted) setState(() => writing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.lq;
    final still = MediaQuery.disableAnimationsOf(context);
    final lookup = rows
        .where((e) => e.name.toLowerCase() == name.toLowerCase())
        .firstOrNull;
    final solo = rows.length == 1 && lookup != null;
    final multi = rows.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.openChallenges != null) ...[
          FilledButton.tonalIcon(
            onPressed: widget.openChallenges,
            icon: const Icon(Icons.flag_rounded),
            label: Text(tr('Retos', 'Challenges')),
          ),
          const SizedBox(height: 12),
        ],
        LayoutBuilder(
          builder: (ctx, b) {
            final two =
                b.maxWidth < 312 ||
                MediaQuery.textScalerOf(context).scale(14) > 16;
            return DecoratedBox(
              decoration: BoxDecoration(
                color: c.surface,
                border: Border.all(color: c.line),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Wrap(
                  children: [
                    for (final e in rankPeriods.entries)
                      SizedBox(
                        width:
                            (b.maxWidth - 10) *
                            (two
                                ? .5
                                : (e.key == 'season'
                                      ? .33
                                      : e.key == 'week'
                                      ? .29
                                      : .19)),
                        child: Semantics(
                          container: true,
                          selected: period == e.key,
                          button: true,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: period == e.key
                                  ? null
                                  : () => load(choose: e.key),
                              child: AnimatedContainer(
                                duration: Duration(
                                  milliseconds: still ? 0 : 190,
                                ),
                                curve: Curves.easeOutCubic,
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                  vertical: 3,
                                ),
                                constraints: const BoxConstraints(
                                  minHeight: 43,
                                ),
                                decoration: BoxDecoration(
                                  color: period == e.key
                                      ? c.lilac
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(
                                  e.value,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: period == e.key ? c.ink : c.subtle,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        SizedBox(
          height: 14,
          child: Center(
            child: busy ? LoadingBar(minHeight: 2, color: c.mint) : null,
          ),
        ),
        if (error.isNotEmpty)
          Announce(
            Panel(
              Column(
                children: [
                  Text(error, textAlign: TextAlign.center),
                  TextButton.icon(
                    onPressed: () => load(refresh: true),
                    icon: const Icon(Icons.refresh),
                    label: Text(tr('Reintentar', 'Retry')),
                  ),
                ],
              ),
            ),
          ),
        if (lookup != null)
          QuestEntrance(
            key: ValueKey('summary-$revision'),
            child: _PersonalScore(lookup, rows),
          ),
        if (!busy && error.isEmpty && rows.isEmpty)
          Panel(
            Text(
              tr(
                'Todavía no hay resultados para este periodo.',
                'There are no results for this period yet.',
              ),
            ),
          ),
        if (ready) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Heading(
                  Text(
                    multi
                        ? tr('Entre amigos', 'Among friends')
                        : tr('Amigos', 'Friends'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 19,
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: busy || writing ? null : () => load(refresh: true),
                tooltip: tr('Actualizar clasificación', 'Refresh ranking'),
                icon: const Icon(Icons.refresh_rounded),
              ),
              if (multi) ...[
                if (code != null)
                  IconButton(
                    onPressed: () => showFriendCard(context, code!, '@$name'),
                    tooltip: tr('Mi código', 'My code'),
                    icon: const Icon(Icons.qr_code_rounded),
                  ),
                IconButton.filledTonal(
                  onPressed: writing ? null : add,
                  tooltip: tr('Añadir amigo', 'Add friend'),
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          if (multi)
            Panel(
              Column(
                children: [
                  for (var i = 0; i < rows.length; i++)
                    _RankLine(
                      key: ValueKey(rows[i].name),
                      person: rows[i],
                      isYou: rows[i] == lookup,
                      frameColor: widget.frameColor,
                      revision: revision,
                      index: i,
                    ),
                ],
              ),
              inset: 6,
            )
          else if (!busy && error.isEmpty)
            Panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    solo
                        ? tr(
                            'Solo tú apareces por ahora. Aquí verás a los amigos que compartan sus estadísticas.',
                            'Only you appear for now. Friends who share their statistics will show up here.',
                          )
                        : tr(
                            'Invita a alguien para comparar vuestro progreso.',
                            'Invite someone to compare your progress.',
                          ),
                    style: TextStyle(color: c.subtle),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: writing ? null : add,
                        icon: const Icon(Icons.person_add_alt_1_outlined),
                        label: Text(tr('Añadir amigo', 'Add friend')),
                      ),
                      if (code != null)
                        OutlinedButton.icon(
                          onPressed: () =>
                              showFriendCard(context, code!, '@$name'),
                          icon: const Icon(Icons.qr_code_rounded),
                          label: Text(tr('Mi código', 'My code')),
                        ),
                    ],
                  ),
                ],
              ),
              inset: 16,
            ),
          const SizedBox(height: 14),
          Panel(
            SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(horizontal: 10),
              title: Text(
                tr(
                  'Compartir mis estadísticas con amigos',
                  'Share my statistics with friends',
                ),
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              subtitle: Text(
                visible
                    ? tr(
                        'Tus amigos pueden ver tus XP y niveles.',
                        'Your friends can see your XP and levels.',
                      )
                    : tr(
                        'Tus XP y niveles son privados.',
                        'Your XP and levels are private.',
                      ),
                style: TextStyle(color: c.subtle, fontSize: 13),
              ),
              value: visible,
              onChanged: writing || busy ? null : visibility,
            ),
            inset: 5,
          ),
          if (widget.openFriends != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: widget.openFriends,
                icon: const Icon(Icons.people_outline_rounded),
                label: Text(tr('Amigos y solicitudes', 'Friends and requests')),
              ),
            ),
        ],
      ],
    );
  }
}

class _PersonalScore extends StatelessWidget {
  final Standing me;
  final List<Standing> rows;
  const _PersonalScore(this.me, this.rows);
  @override
  Widget build(BuildContext context) {
    final c = context.lq;
    final above = rows.where((x) => x.xp > me.xp).lastOrNull;
    final tied = rows.where((x) => x.xp == me.xp).length > 1;
    final multi = rows.length > 1;
    final message = above != null
        ? tr(
            'A ${above.xp - me.xp} XP de igualar el siguiente puesto',
            '${above.xp - me.xp} XP to tie the next position',
          )
        : me.xp == 0
        ? tr('Completa una tarea para sumar XP.', 'Complete a task to add XP.')
        : tied
        ? tr('Compartes el primer puesto.', 'You share first place.')
        : multi
        ? tr('Lideras la clasificación.', 'You lead the ranking.')
        : tr(
            'Nivel ${me.level}  ·  Pase ${me.pass}',
            'Level ${me.level}  ·  Pass ${me.pass}',
          );
    return Container(
      padding: const EdgeInsets.fromLTRB(17, 15, 17, 15),
      decoration: BoxDecoration(
        border: Border.all(color: c.lilac.withValues(alpha: .43)),
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: [c.tint(c.panelColor, .18), c.tint(c.panelColor, .045)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                multi ? Icons.emoji_events_outlined : Icons.bolt_rounded,
                color: c.lilac,
                size: 21,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  multi
                      ? tr('Tu posición', 'Your position')
                      : tr('Tu progreso', 'Your progress'),
                  style: TextStyle(color: c.lilac, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (multi)
                  Text(
                    tr(
                      '${me.place}.º de ${rows.length}',
                      '#${me.place} of ${rows.length}',
                    ),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 27,
                      letterSpacing: -.8,
                    ),
                  ),
                Text(
                  '${me.xp} XP',
                  style: TextStyle(
                    fontSize: multi ? 22 : 27,
                    fontWeight: FontWeight.w800,
                    color: c.mint,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(message, style: TextStyle(color: c.subtle, fontSize: 14)),
        ],
      ),
    );
  }
}

class _RankLine extends StatelessWidget {
  final Standing person;
  final int index, revision;
  final bool isYou;
  final Color? frameColor;
  const _RankLine({
    this.frameColor,
    super.key,
    required this.person,
    required this.index,
    required this.revision,
    required this.isYou,
  });
  @override
  Widget build(BuildContext context) {
    final c = context.lq;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final medal = person.xp > 0 && person.place <= 3;
    final tone = medal
        ? [
            c.gold,
            c.light ? const Color(0xff515e78) : const Color(0xffced7ec),
            c.light ? const Color(0xff9a481d) : const Color(0xffffae80),
          ][person.place - 1]
        : c.subtle;
    final delay = .075 * index.clamp(0, 5);
    return TweenAnimationBuilder<double>(
      key: ValueKey(revision),
      tween: Tween(begin: reduce ? 1.0 : 0.0, end: 1),
      duration: Duration(milliseconds: reduce ? 0 : 450),
      curve: Interval(delay, 1, curve: Curves.easeOutCubic),
      builder: (context, t, child) => Opacity(
        opacity: .25 + .75 * t,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - t)),
          child: child,
        ),
      ),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 12),
        decoration: BoxDecoration(
          color: isYou ? c.tint(c.panelColor, .13) : null,
          borderRadius: BorderRadius.circular(17),
        ),
        child: LayoutBuilder(
          builder: (ctx, b) {
            final compact =
                b.maxWidth < 274 || MediaQuery.textScalerOf(ctx).scale(14) > 17;
            final points = Pulse(
              value: person.xp,
              child: Text(
                '${person.xp} XP',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: isYou ? c.lilac : null,
                ),
              ),
            );
            return Row(
              children: [
                Container(
                  width: 29,
                  height: 29,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: medal ? tone.withValues(alpha: .14) : null,
                    shape: BoxShape.circle,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${person.place}',
                      style: TextStyle(
                        color: tone,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (!compact) ...[
                  ProfilePhoto(
                    name: person.name,
                    radius: 15,
                    frameColor: isYou ? frameColor ?? c.lilac : null,
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              '@${person.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          if (isYou)
                            Text(
                              tr(' · Tú', ' · You'),
                              style: TextStyle(
                                color: c.lilac,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                      Text(
                        tr(
                          'Nivel ${person.level} · Pase ${person.pass}',
                          'Level ${person.level} · Pass ${person.pass}',
                        ),
                        style: TextStyle(color: c.subtle, fontSize: 12),
                      ),
                      if (compact) points,
                    ],
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(width: 4),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: b.maxWidth * .32),
                    child: FittedBox(fit: BoxFit.scaleDown, child: points),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
