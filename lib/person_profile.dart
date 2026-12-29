import 'a11y.dart';
import 'package:material_ui/material_ui.dart';

import 'achievements.dart';
import 'api.dart';
import 'avatar.dart';
import 'friends.dart' show friendIssue;
import 'model.dart';
import 'showcase.dart' show BadgeArt;
import 'spark.dart';
import 'style.dart';
import 'i18n.dart';

/// Los logros que enseña un amigo: los que eligió, o si no eligió, los que
/// tiene. Como en su propio perfil, nunca más de cinco.
List<Achievement> friendBadges(Object? data) {
  if (data is! Map) return const [];
  List<String>? texts(Object? v) =>
      v is List ? v.whereType<String>().toList() : null;
  final earned = {...?texts(data['earned'])};
  final chosen =
      texts(data['pinned']) ??
      [
        for (final a in achievements)
          if (earned.contains(a.id)) a.id,
      ];
  return [
    for (final id in chosen) ?achievement(id),
  ].take(maxPinnedAchievements).toList();
}

/// El perfil de otra persona: un amigo o alguien a quien has buscado. Si su
/// cuenta es privada y no sois amigos, solo se ve el usuario.
class PersonProfilePage extends StatefulWidget {
  /// Usuario o código de amistad exactos.
  final String name;
  final Future<dynamic> Function(String) read;

  /// Envía `request`, `accept`, `remove`, `block` o `unblock` sobre esa persona.
  final Future<void> Function(String action, String name)? change;
  const PersonProfilePage({
    super.key,
    required this.name,
    this.read = api,
    this.change,
  });
  @override
  State<PersonProfilePage> createState() => _PersonProfilePageState();
}

class _PersonProfilePageState extends State<PersonProfilePage> {
  Map? data;
  String? error;
  bool busy = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await widget.read(
        '/people/${Uri.encodeComponent(widget.name)}',
      );
      if (r is! Map || r['name'] is! String) throw const FormatException();
      if (mounted) data = r;
    } catch (e) {
      if (mounted) {
        error = e.toString().contains('User not found')
            ? tr(
                'No hay nadie con ese usuario o código.',
                'There is nobody with that username or code.',
              )
            : e.toString().contains('Servidor 404')
            ? tr(
                'Falta actualizar el servidor para ver perfiles.',
                'The server needs updating before profiles can be shown.',
              )
            : apiErrorMessage(e);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// El usuario tal como lo guarda el servidor (se puede llegar por código).
  String get user => data?['name'] as String? ?? widget.name;
  String get relation => '${data?['relation']}';

  Future<void> act(String action) async {
    if (busy) return;
    final who = user;
    setState(() {
      busy = true;
      error = null;
    });
    String? failed;
    try {
      final change = widget.change;
      if (change != null) {
        await change(action, who);
      } else {
        final path = switch (action) {
          'block' => '/blocks',
          'unblock' => '/blocks/remove',
          _ => '/friends/$action',
        };
        await api(path, method: 'POST', body: {'name': who});
      }
    } catch (e) {
      failed = friendIssue(e);
    }
    if (!mounted) return;
    // Aunque falle, se vuelve a leer: la relación pudo cambiar al otro lado.
    await load();
    if (mounted && failed != null) setState(() => error = failed);
  }

  void bigPhoto() => showDialog<void>(
    context: context,
    builder: (c) {
      final side = MediaQuery.sizeOf(c).shortestSide;
      return Dialog(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                image: true,
                label: tr(
                  'Foto de perfil de @$user',
                  'Profile photo of @$user',
                ),
                child: ProfilePhoto(
                  name: user,
                  radius: (side / 2 - 70).clamp(70.0, 190.0),
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(tr('Cerrar', 'Close')),
              ),
            ],
          ),
        ),
      );
    },
  );

  Future<bool> sure(String title, String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(tr('Cancelar', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> remove() async {
    if (await sure(
          tr('¿Quitar a @$user?', 'Remove @$user?'),
          tr(
            'Dejaréis de ser amigos y de compartir retos. Si una cuenta es privada, el otro ya no podrá verla.',
            'You will no longer be friends or share challenges. If an account is private, the other person will no longer see it.',
          ),
          tr('Quitar', 'Remove'),
        ) &&
        mounted)
      await act('remove');
  }

  Future<void> block() async {
    if (await sure(
          tr('¿Bloquear a @$user?', 'Block @$user?'),
          tr(
            'Dejaréis de ser amigos y se borrarán vuestros retos. No podrá encontrarte, ver tu perfil ni enviarte solicitudes. No se le avisa.',
            'You will stop being friends and your challenges will be deleted. They will not be able to find you, see your profile or send you requests. They are not told.',
          ),
          tr('Bloquear', 'Block'),
        ) &&
        mounted)
      await act('block');
  }

  /// Lo que se puede hacer con esta persona, según lo que seáis.
  List<Widget> actions() {
    Widget note(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: context.lq.subtle),
      ),
    );
    return switch (relation) {
      'none' => [
        FilledButton.icon(
          onPressed: busy ? null : () => act('request'),
          icon: const Icon(Icons.person_add_alt_1_outlined),
          label: Text(tr('Enviar solicitud de amistad', 'Send friend request')),
        ),
      ],
      'outgoing' => [
        note(tr('Solicitud enviada', 'Request sent')),
        OutlinedButton.icon(
          onPressed: busy ? null : () => act('remove'),
          icon: const Icon(Icons.close),
          label: Text(tr('Cancelar solicitud', 'Cancel request')),
        ),
      ],
      'incoming' => [
        note(tr('Te quiere añadir como amigo', 'Wants to be your friend')),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: busy ? null : () => act('accept'),
              icon: const Icon(Icons.check),
              label: Text(tr('Aceptar', 'Accept')),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : () => act('remove'),
              icon: const Icon(Icons.close),
              label: Text(tr('Rechazar', 'Decline')),
            ),
          ],
        ),
      ],
      'blocked' => [
        note(
          tr('Has bloqueado a esta persona', 'You have blocked this person'),
        ),
        OutlinedButton.icon(
          onPressed: busy ? null : () => act('unblock'),
          icon: const Icon(Icons.lock_open_outlined),
          label: Text(tr('Desbloquear', 'Unblock')),
        ),
      ],
      _ => const [],
    };
  }

  Widget stat(String value, String label, {Widget? art}) => MergeSemantics(
    child: SizedBox(
      width: 132,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ?art,
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 22,
                    ),
                  ),
                ),
              ),
            ],
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.lq.subtle, fontSize: 12),
          ),
        ],
      ),
    ),
  );

  Widget heading(String text) => Heading(
    Text(
      text,
      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
    ),
  );

  List<Widget> numbers(Map p) {
    int read(String key) => p[key] is int ? p[key] as int : 0;
    final day = DateTime.tryParse('${p['streak_day']}');
    // Una racha de hace días puede haber cambiado: se dice de cuándo es.
    final recent = day != null && dayDistance(day, DateTime.now()) <= 1;
    final badges = friendBadges(p['badges']);
    return [
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading(tr('Progreso', 'Progress')),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 16,
              children: [
                stat('${read('level')}', tr('Nivel total', 'Total level')),
                stat(
                  '${read('season_level')}',
                  tr('Nivel de pase', 'Pass level'),
                ),
                if (day != null && p['streak'] is int)
                  stat(
                    '${p['streak']}',
                    recent
                        ? tr('Racha', 'Streak')
                        : tr(
                            'Racha el ${day.day}/${day.month}',
                            'Streak on ${day.day}/${day.month}',
                          ),
                    art: StreakFlame(read('streak'), lit: recent, size: 23),
                  ),
                stat(
                  '${read('completed')}',
                  tr('Tareas completadas', 'Tasks completed'),
                ),
                stat(
                  '${read('week_xp')}',
                  tr('XP esta semana', 'XP this week'),
                ),
                stat('${read('season_xp')}', tr('XP del pase', 'Pass XP')),
                stat('${read('xp')}', tr('XP en total', 'XP in total')),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading(tr('Logros', 'Achievements')),
            const SizedBox(height: 12),
            if (badges.isEmpty)
              Text(
                tr(
                  'Todavía no enseña ningún logro.',
                  'No achievements on show yet.',
                ),
                style: TextStyle(color: context.lq.subtle),
              )
            else
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 14,
                children: [
                  for (final a in badges)
                    MergeSemantics(
                      child: SizedBox(
                        width: 84,
                        child: Column(
                          children: [
                            BadgeArt(a, unlocked: true, size: 52),
                            const SizedBox(height: 6),
                            Text(
                              a.name,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 12),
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
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = data;
    final open = p?['open'] == true;
    final bio = p?['bio'] is String ? (p!['bio'] as String).trim() : '';
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Perfil', 'Profile')),
        actions: [
          if (p != null && relation != 'blocked' && relation != 'self')
            PopupMenuButton<void>(
              tooltip: tr('Más opciones', 'More options'),
              enabled: !busy,
              itemBuilder: (_) => [
                PopupMenuItem<void>(
                  onTap: block,
                  child: Text(tr('Bloquear', 'Block')),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (p != null) ...[
                    Center(
                      child: Tooltip(
                        message: tr(
                          'Ver la foto en grande',
                          'See the photo larger',
                        ),
                        child: Semantics(
                          button: true,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: open ? bigPhoto : null,
                            // La clave hace que se vuelva a pedir la foto
                            // cuando cambia lo que se puede ver.
                            child: ProfilePhoto(
                              key: ValueKey('$user-$open'),
                              name: user,
                              radius: 56,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Heading(
                      Text(
                        '@$user',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (bio.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(bio, textAlign: TextAlign.center),
                      ),
                    const SizedBox(height: 16),
                  ],
                  if (busy) const LoadingBar(),
                  if (error != null)
                    Panel(
                      Column(
                        children: [
                          Announce(Text(error!, textAlign: TextAlign.center)),
                          TextButton.icon(
                            onPressed: busy ? null : load,
                            icon: const Icon(Icons.refresh),
                            label: Text(tr('Reintentar', 'Retry')),
                          ),
                        ],
                      ),
                    ),
                  if (p != null && relation != 'friend') ...[
                    ...actions(),
                    const SizedBox(height: 12),
                  ],
                  if (p != null && open) ...numbers(p),
                  if (p != null && !open && relation != 'blocked')
                    Panel(
                      Column(
                        children: [
                          Icon(
                            Icons.lock_outline,
                            size: 34,
                            color: context.lq.subtle,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            tr(
                              'Esta cuenta es privada',
                              'This account is private',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            tr(
                              'Su foto, su biografía y su progreso solo los ven sus amigos.',
                              'Only their friends see their photo, bio and progress.',
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: context.lq.subtle),
                          ),
                        ],
                      ),
                    ),
                  if (p != null && relation == 'friend') ...[
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: busy ? null : remove,
                      icon: const Icon(Icons.person_remove_outlined),
                      label: Text(tr('Quitar amigo', 'Remove friend')),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
