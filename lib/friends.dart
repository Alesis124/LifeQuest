import 'a11y.dart';
import 'dart:async';
import 'package:crypto/crypto.dart';
import 'package:image_picker/image_picker.dart';
import 'progress_share.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'api.dart';
import 'friend_link.dart';
import 'package:share_plus/share_plus.dart';
import 'avatar.dart';
import 'person_profile.dart';
import 'model.dart';
import 'phone.dart';
import 'progress.dart';
import 'style.dart';
import 'vector.dart';
import 'i18n.dart';

String friendCode(String id) {
  const abc = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final bytes = sha256.convert(utf8.encode(id)).bytes;
  final result = bytes.take(12).map((b) => abc[b & 31]).toList();
  if (!result.any((c) => '23456789'.contains(c)))
    result[11] = abc[24 + (bytes[12] & 7)];
  if (!result.any((c) => abc.substring(0, 24).contains(c)))
    result[0] = abc[bytes[13] % 24];
  return result.join();
}

String cleanCode(String raw) =>
    raw.trim().replaceAll(RegExp(r'[-\s]'), '').toUpperCase();
bool codeValid(String raw) => RegExp(r'^[A-Z0-9]{12}$').hasMatch(raw);
String codeLabel(String code) => codeValid(code)
    ? '${code.substring(0, 4)} ${code.substring(4, 8)} ${code.substring(8)}'
    : code;

// The initial service used 10 hex characters. 0 is not part of the newer
// generator's alphabet. Reserve L0 plus ten hex digits for reversible aliases.
final _legacyId = RegExp(r'^[A-F0-9]{10}$');
final _bridgeId = RegExp(r'^L0[A-F0-9]{10}$');
String? onlineCardCode(String? raw) {
  final id = cleanCode(raw ?? '');
  if (_legacyId.hasMatch(id)) return 'L0$id';
  return codeValid(id) ? id : null;
}

String? friendTarget(String raw, {bool scanned = false}) {
  final value = raw.trim();
  if (value.startsWith('LQ2.') || value.length > 64) return null;
  final code = onlineCardCode(value);
  if (code != null) return _bridgeId.hasMatch(code) ? code.substring(2) : code;
  if (scanned) return null;
  if (RegExp(r'^@?[A-Za-z0-9_]{3,32}$').hasMatch(value)) {
    return value.replaceFirst(RegExp(r'^@'), '');
  }
  return null;
}

String friendIssue(Object e) {
  final message = e.toString();
  if (message.contains('User not found'))
    return tr(
      'Comprueba el usuario o el código de otra persona.',
      'Check the username or code of the other person.',
    );
  if (message.contains('User blocked'))
    return tr(
      'Tienes bloqueada a esa persona. Desbloquéala para enviarle una solicitud.',
      'You have blocked that person. Unblock them to send a request.',
    );
  if (message.contains('Too many pending requests'))
    return tr(
      'Tienes demasiadas solicitudes sin responder. Cancela alguna antes de enviar otra.',
      'You have too many unanswered requests. Cancel some before sending another.',
    );
  if (message.contains('Incoming request'))
    return tr(
      'Ya tienes una solicitud de esa persona. Ábrela en Amigos.',
      'You already have a request from that person. Open it in Friends.',
    );
  return apiErrorMessage(e);
}

Future<String?> askFriend(
  BuildContext context, {
  bool local = false,
  String? ownCode,
  String? handle,
}) => showDialog<String>(
  context: context,
  builder: (_) => _AddFriend(local: local, ownCode: ownCode, handle: handle),
);

Future<void> showFriendCard(
  BuildContext context,
  String raw,
  String alias, {
  bool local = false,
}) async {
  final id = local ? raw : onlineCardCode(raw);
  if (id == null) return;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) =>
        SizedBox(width: double.infinity, child: _FriendBadge(id, local, alias)),
  );
}

const friendsKey = 'lq-friend-cards-2';
String localCardData(
  String name,
  Progress career,
  Progress pass,
  DateTime now,
) => jsonEncode({
  'name': name,
  'total': career.level,
  'pass': pass.level,
  'season': Season.at(now).id,
  'at': now.millisecondsSinceEpoch,
});

/// A local card is a point-in-time statement, not a server ranking.
class CardSnapshot {
  final String id, name, season;
  final int total, pass, at;
  CardSnapshot._(
    this.id,
    this.name,
    this.season,
    this.total,
    this.pass,
    this.at,
  );
  factory CardSnapshot.parse(String id, String data) {
    final p = jsonDecode(data);
    if (id.isEmpty ||
        id.length > 180 ||
        p is! Map ||
        p['name'] is! String ||
        p['season'] is! String ||
        p['total'] is! int ||
        p['pass'] is! int ||
        p['at'] is! int)
      throw const FormatException();
    final name = (p['name'] as String).trim();
    final at = p['at'] as int;
    if (name.isEmpty ||
        name.runes.length > 64 ||
        RegExp(r'[\x00-\x1f\u202a-\u202e\u2066-\u2069]').hasMatch(name) ||
        !RegExp(r'^T-?\d{1,5}$').hasMatch(p['season']) ||
        p['total'] < 1 ||
        p['total'] > 10000000 ||
        p['pass'] < 1 ||
        p['pass'] > 10000000 ||
        at < 0 ||
        at > DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch)
      throw const FormatException();
    return CardSnapshot._(id, name, p['season'], p['total'], p['pass'], at);
  }
  String get label {
    final d = DateTime.fromMillisecondsSinceEpoch(at);
    final tag = season == Season.at(DateTime.now()).id
        ? tr('Pase', 'Pass')
        : season;
    return tr(
      'Nivel total $total · $tag $pass\n${d.day}/${d.month}/${d.year} · ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}',
      'Total level $total · $tag $pass\n${d.day}/${d.month}/${d.year} · ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}',
    );
  }

  String encode() => jsonEncode({
    'id': id,
    'data': jsonEncode({
      'name': name,
      'season': season,
      'total': total,
      'pass': pass,
      'at': at,
    }),
  });
}

class FriendsPanel extends StatefulWidget {
  final SharedPreferences prefs;
  final bool local;
  final String name;
  final Progress career, pass;
  final VoidCallback? openRanking;
  final ValueChanged<String>? onBio;
  const FriendsPanel({
    super.key,
    required this.prefs,
    required this.local,
    required this.name,
    required this.career,
    required this.pass,
    this.openRanking,
    this.onBio,
  });
  @override
  State<FriendsPanel> createState() => FriendsPanelState();
}

class FriendsPanelState extends State<FriendsPanel> {
  List<CardSnapshot> cards = [];
  List<Map> contacts = [];
  Map<String, Map> scores = {};
  String? code, handle, error;
  bool busy = false;
  bool get local => widget.local;
  @override
  void initState() {
    super.initState();
    if (local) {
      try {
        cards = [
          for (final entry
              in widget.prefs.getStringList(friendsKey) ?? <String>[])
            CardSnapshot.parse(
              jsonDecode(entry)['id'],
              jsonDecode(entry)['data'],
            ),
        ];
      } catch (_) {
        error = tr(
          'No se han podido leer los amigos de este móvil.',
          'Could not read the friends on this phone.',
        );
      }
    } else {
      online();
    }
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await task();
    } catch (e) {
      if (!mounted) return;
      if (local) {
        error = e is StateError
            ? tr(
                'No se pudo guardar en el móvil.',
                'Could not save on the phone.',
              )
            : e is FormatException
            ? tr(
                'Revisa la tarjeta. Debe ser de otra persona y estar completa.',
                'Check the card. It must belong to another person and be complete.',
              )
            : tr(
                'No se pudo abrir la tarjeta. Comprueba el dispositivo e inténtalo otra vez.',
                'Could not open the card. Check the device and try again.',
              );
      } else {
        error = friendIssue(e);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void>? _refresh;
  Future<void> online([String? action, String? name]) =>
      _refresh = run(() async {
        if (action != null)
          await api('/friends/$action', method: 'POST', body: {'name': name});
        if (!mounted) return;
        if (action == 'request')
          notice(tr('Solicitud enviada.', 'Request sent.'));
        final results = await Future.wait([api('/profile'), api('/friends')]);
        if (!mounted) return;
        final p = results.first;
        code = onlineCardCode(p['code'] as String?);
        handle = p['name'];
        if (p['bio'] is String) widget.onBio?.call(p['bio']);
        contacts = List<Map>.from(results.last);
        scores = {};
        if (code == null)
          error = tr(
            'No se ha podido leer tu código. Actualiza el perfil.',
            'Could not read your code. Refresh your profile.',
          );
        if (contacts.any((f) => f['accepted'] == 1)) {
          final r = await api('/ranking?period=season');
          if (!mounted) return;
          scores = {for (final row in r) row['name']: row};
        }
      });
  void notice(String s) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  Future<bool> confirm(String title, String message, String action) async =>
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
  Future<void> persist(List<CardSnapshot> data) async {
    if (!await widget.prefs.setStringList(friendsKey, [
      for (final c in data) c.encode(),
    ]))
      throw StateError('storage');
    cards = data;
  }

  Future<void> add() async {
    final input = await askFriend(
      context,
      local: local,
      ownCode: code,
      handle: handle,
    );
    if (!mounted || input == null) return;
    await _use(input);
  }

  /// Un enlace de amistad abierto desde fuera de la app.
  Future<void> receive(String value) async {
    final card = local && value.startsWith('LQ2.') && value.length <= 2200;
    final target = local
        ? (card || codeValid(cleanCode(value))
              ? (card ? value : cleanCode(value))
              : null)
        : friendTarget(value, scanned: true);
    if (target == null) {
      notice(
        local
            ? tr(
                'Ese enlace es de una cuenta en línea y ahora usas el modo local.',
                'That link belongs to an online account and you are now using local mode.',
              )
            : tr(
                'Ese enlace es de un perfil local y ahora usas una cuenta en línea.',
                'That link belongs to a local profile and you are now using an online account.',
              ),
      );
      return;
    }
    if (!local) {
      if (!await confirm(
            tr('Añadir amigo', 'Add friend'),
            tr(
              'Vas a enviar una solicitud de amistad a la persona del código ${codeLabel(onlineCardCode(value)!)}.',
              'You are going to send a friend request to the person with code ${codeLabel(onlineCardCode(value)!)}.',
            ),
            tr('Enviar solicitud', 'Send request'),
          ) ||
          !mounted)
        return;
    }
    await _use(target);
  }

  Future<void> _use(String input) async {
    if (!local) {
      await _refresh;
      if (!mounted) return;
      if (input.toLowerCase() == handle?.toLowerCase() ||
          onlineCardCode(input) != null && onlineCardCode(input) == code) {
        notice(
          tr(
            'Ese es tu propio perfil. Usa el de otra persona.',
            'That is your own profile. Use someone else\'s.',
          ),
        );
        return;
      }
      await online('request', input);
      return;
    }
    await run(() async {
      final nearby = codeValid(input);
      String? raw = input;
      if (nearby) {
        try {
          raw = await phone.invokeMethod<String>('findFriend', input);
        } catch (_) {
          raw = null;
        }
        if (!mounted) return;
        if (raw == null) {
          error = tr(
            'No encuentro esa tarjeta. Conectaos a la misma Wi-Fi y activad la visibilidad en Mi tarjeta, o usa el QR.',
            'I can\'t find that card. Connect to the same Wi-Fi and turn on visibility in My card, or use the QR code.',
          );
          return;
        }
      }
      if (!raw.startsWith('LQ2.') || raw.length > 2200)
        throw const FormatException();
      Map? checked;
      try {
        checked = await phone.invokeMapMethod('readCard', raw);
      } on PlatformException {
        throw const FormatException();
      }
      if (!mounted || checked == null) return;
      if (nearby && friendCode(checked['id']) != input)
        throw const FormatException();
      final item = CardSnapshot.parse(checked['id'], checked['data']);
      final old = cards.where((x) => x.id == item.id).firstOrNull;
      if (old != null && old.at >= item.at) {
        notice(
          tr(
            'Ya tienes esa tarjeta o una más reciente.',
            'You already have that card or a more recent one.',
          ),
        );
        return;
      }
      if (!await confirm(
            old == null
                ? tr('Añadir a ${item.name}', 'Add ${item.name}')
                : tr('Actualizar a ${old.name}', 'Update to ${old.name}'),
            tr(
              '${item.name}\n${item.label}\n\nConfirma que conoces a quien te envió la tarjeta. Se guardará en este teléfono.',
              '${item.name}\n${item.label}\n\nConfirm that you know the person who sent you the card. It will be saved on this phone.',
            ),
            old == null ? tr('Añadir', 'Add') : tr('Actualizar', 'Update'),
          ) ||
          !mounted)
        return;
      await persist([item, ...cards.where((x) => x.id != item.id)]);
      notice(
        old == null
            ? tr(
                'Amigo añadido. Comparte tu tarjeta para que también pueda añadirte.',
                'Friend added. Share your card so they can add you too.',
              )
            : tr('Niveles actualizados.', 'Levels updated.'),
      );
    });
  }

  Future<void> share() async {
    String? value = code;
    if (local) {
      await run(() async {
        value = await phone.invokeMethod<String>(
          'signCard',
          localCardData(
            widget.name,
            widget.career,
            widget.pass,
            DateTime.now(),
          ),
        );
      });
    }
    final raw = value;
    if (!mounted || raw == null) return;
    if (local && (!raw.startsWith('LQ2.') || raw.split('.').length != 4)) {
      notice(
        tr(
          'No se pudo generar la tarjeta de amistad.',
          'Could not create the friend card.',
        ),
      );
      return;
    }
    await showFriendCard(
      context,
      raw,
      local ? widget.name : '@$handle',
      local: local,
    );
  }

  Future<void> open(String name) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => PersonProfilePage(name: name)),
    );
    // Allí se puede añadir, aceptar o quitar: la lista se vuelve a leer.
    if (mounted) await online();
  }

  /// Ver el perfil de cualquiera sabiendo su usuario o su código.
  Future<void> lookUp() async {
    final target = await showDialog<String>(
      context: context,
      builder: (_) => const _FindPerson(),
    );
    if (!mounted || target == null) return;
    await _refresh;
    if (!mounted) return;
    if (target.toLowerCase() == handle?.toLowerCase() ||
        onlineCardCode(target) != null && onlineCardCode(target) == code) {
      notice(
        tr(
          'Ese es tu propio perfil. Usa el de otra persona.',
          'That is your own profile. Use someone else\'s.',
        ),
      );
      return;
    }
    await open(target);
  }

  Widget localRow(CardSnapshot friend) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Crest(
      rank: rankIndex(friend.pass),
      season: friend.season,
      year: '',
      size: 48,
    ),
    title: Text(
      friend.name,
      style: const TextStyle(fontWeight: FontWeight.w700),
    ),
    isThreeLine: true,
    subtitle: Text(friend.label),
    trailing: IconButton(
      tooltip: tr('Quitar amigo', 'Remove friend'),
      onPressed: busy
          ? null
          : () async {
              if (await confirm(
                    tr('¿Quitar a ${friend.name}?', 'Remove ${friend.name}?'),
                    tr(
                      'Se eliminará su tarjeta de este dispositivo.',
                      'Their card will be deleted from this device.',
                    ),
                    tr('Quitar', 'Remove'),
                  ) &&
                  mounted)
                await run(
                  () => persist(cards.where((x) => x.id != friend.id).toList()),
                );
            },
      icon: const Icon(Icons.person_remove_outlined),
    ),
  );
  Widget remoteRow(Map f) {
    final name = f['name'] as String;
    final score = scores[name];
    final accepted = f['accepted'] == 1,
        incoming = !accepted && f['outgoing'] != 1;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: ProfilePhoto(
        key: ValueKey('$name-$accepted'),
        name: name,
        radius: 20,
      ),
      title: Text('@$name'),
      // Al tocar a alguien se abre su perfil.
      onTap: busy ? null : () => open(name),
      subtitle: Text(
        !accepted
            ? (incoming
                  ? tr('Solicitud recibida', 'Request received')
                  : tr('Solicitud enviada', 'Request sent'))
            : score == null
            ? tr('Toca para ver su perfil', 'Tap to see their profile')
            : tr(
                'Nivel total ${score['level']} · Pase ${score['season_level']}',
                'Total level ${score['level']} · Pass ${score['season_level']}',
              ),
      ),
      trailing: accepted
          ? const Icon(Icons.chevron_right_rounded)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (incoming)
                  IconButton(
                    tooltip: tr('Aceptar', 'Accept'),
                    onPressed: busy ? null : () => online('accept', name),
                    icon: const Icon(Icons.check),
                  ),
                IconButton(
                  tooltip: incoming
                      ? tr('Rechazar solicitud', 'Decline request')
                      : tr('Cancelar solicitud', 'Cancel request'),
                  onPressed: busy
                      ? null
                      : () async {
                          if (await confirm(
                                incoming
                                    ? tr(
                                        '¿Rechazar la solicitud?',
                                        'Decline the request?',
                                      )
                                    : tr(
                                        '¿Cancelar la solicitud?',
                                        'Cancel the request?',
                                      ),
                                tr(
                                  'Esta acción afecta a la relación con @$name.',
                                  'This affects your connection with @$name.',
                                ),
                                tr('Confirmar', 'Confirm'),
                              ) &&
                              mounted)
                            await online('remove', name);
                        },
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = local
        ? cards.length
        : contacts.where((f) => f['accepted'] == 1).length;
    return Panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Heading(
                  Text(
                    count == 0
                        ? tr('Tu lista', 'Your list')
                        : tr('Tu lista · $count', 'Your list · $count'),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              if (!local)
                IconButton(
                  tooltip: tr('Actualizar amigos', 'Refresh friends'),
                  onPressed: busy ? null : () => online(),
                  icon: const Icon(Icons.refresh),
                ),
              if (local || count > 0)
                IconButton.filledTonal(
                  tooltip: tr('Añadir amigo', 'Add friend'),
                  onPressed: busy ? null : add,
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                ),
            ],
          ),
          if (busy) const LoadingBar(),
          if (error != null)
            Announce(
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (count == 0 && contacts.isEmpty && !busy)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                local
                    ? tr(
                        'Añade a tus amigos por código o QR para ver sus niveles.',
                        'Add your friends by code or QR to see their levels.',
                      )
                    : tr(
                        'Añade por @usuario, código de 12 caracteres o QR.',
                        'Add by @username, 12-character code or QR.',
                      ),
                style: TextStyle(color: context.lq.subtle),
              ),
            ),
          if (local)
            for (final c in cards) localRow(c)
          else
            for (final f in contacts) remoteRow(f),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: [
              if (count == 0)
                FilledButton(
                  onPressed: busy ? null : add,
                  child: Text(tr('Añadir amigo', 'Add friend')),
                ),
              OutlinedButton.icon(
                onPressed: busy || (!local && code == null) ? null : share,
                icon: const Icon(Icons.qr_code_rounded),
                label: Text(
                  local
                      ? tr('Mi tarjeta', 'My card')
                      : tr('Mi código', 'My code'),
                ),
              ),
              if (!local)
                TextButton.icon(
                  onPressed: busy ? null : lookUp,
                  icon: const Icon(Icons.person_search_outlined),
                  label: Text(tr('Ver un perfil', 'View a profile')),
                ),
              if (!local)
                TextButton(
                  onPressed: widget.openRanking,
                  child: Text(tr('Ver ranking', 'See ranking')),
                ),
            ],
          ),
          if (local)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                tr(
                  'En modo local, vuelve a intercambiar la tarjeta para actualizar los niveles.',
                  'In local mode, exchange cards again to update the levels.',
                ),
                style: TextStyle(fontSize: 12, color: context.lq.subtle),
              ),
            ),
        ],
      ),
      inset: 16,
    );
  }
}

class _FindPerson extends StatefulWidget {
  const _FindPerson();
  @override
  State<_FindPerson> createState() => _FindPersonState();
}

class _FindPersonState extends State<_FindPerson> {
  final input = TextEditingController();
  String? error;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void apply() {
    final target = friendTarget(unwrapFriendLink(input.text));
    if (target == null) {
      setState(
        () => error = tr(
          'Escribe un @usuario o un código de amistad válido.',
          'Enter a valid @username or friend code.',
        ),
      );
    } else {
      Navigator.pop(context, target);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(tr('Ver un perfil', 'View a profile')),
    content: TextField(
      key: const ValueKey('find-person'),
      controller: input,
      autofocus: true,
      autocorrect: false,
      maxLength: 64,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => apply(),
      decoration: InputDecoration(
        labelText: tr('@usuario o código', '@username or code'),
        errorText: error,
        errorMaxLines: 3,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('Cancelar', 'Cancel')),
      ),
      FilledButton(onPressed: apply, child: Text(tr('Ver', 'View'))),
    ],
  );
}

class _AddFriend extends StatefulWidget {
  final bool local;
  final String? ownCode, handle;
  const _AddFriend({required this.local, this.ownCode, this.handle});
  @override
  State<_AddFriend> createState() => _AddFriendState();
}

class _AddFriendState extends State<_AddFriend> {
  final input = TextEditingController();
  String? error;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  bool reading = false;
  void apply([String? scanned]) {
    final data = unwrapFriendLink(scanned ?? input.text);
    final code = cleanCode(data);
    if (widget.local && data.startsWith('LQ2.') && data.length <= 2200) {
      Navigator.pop(context, data);
    } else if (widget.local && codeValid(code)) {
      Navigator.pop(context, code);
    } else if (!widget.local) {
      final target = friendTarget(data, scanned: scanned != null);
      if (target == null) {
        setState(
          () => error = scanned != null || data.startsWith('LQ2.')
              ? tr(
                  'Usa el QR de una cuenta en línea.',
                  'Use the QR code of an online account.',
                )
              : tr(
                  'Escribe un @usuario o un código de amistad válido.',
                  'Enter a valid @username or friend code.',
                ),
        );
      } else if (target.toLowerCase() == widget.handle?.toLowerCase() ||
          (widget.ownCode != null &&
              onlineCardCode(data) == onlineCardCode(widget.ownCode))) {
        setState(
          () => error = tr(
            'Ese es tu propio perfil. Usa el de otra persona.',
            'That is your own profile. Use someone else\'s.',
          ),
        );
      } else if (scanned != null) {
        // Scanning alone should never send an invitation.
        setState(() {
          input.text = codeLabel(onlineCardCode(data)!);
          error = null;
        });
      } else {
        Navigator.pop(context, target);
      }
    } else {
      setState(
        () => error = tr(
          'Usa un código de 12 letras y números o un QR de un perfil local.',
          'Use a code of 12 letters and numbers or a QR code from a local profile.',
        ),
      );
    }
  }

  /// Escáner en directo; si el teléfono no lo tiene, se hace una foto.
  Future<void> scanQr() async {
    if (reading) return;
    setState(() {
      reading = true;
      error = null;
    });
    String? found;
    var available = true;
    try {
      found = await appChannel.invokeMethod<String>('scanQr');
    } catch (_) {
      available = false;
    }
    if (!mounted) return;
    setState(() => reading = false);
    if (!available) {
      await readQr(ImageSource.camera);
    } else if (found != null && found.isNotEmpty) {
      apply(found);
    }
  }

  Future<void> readQr(ImageSource source) async {
    if (reading) return;
    setState(() {
      reading = true;
      error = null;
    });
    try {
      if (source == ImageSource.camera && !await permit(context, 'camera'))
        return;
      if (!mounted) return;
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1900,
        maxHeight: 1900,
      );
      if (!mounted || file == null) return;
      if (await file.length() > 12000000) throw const FormatException();
      final result = await phone.invokeMethod<String>(
        'decodeFriendQr',
        await file.readAsBytes(),
      );
      if (result == null) throw const FormatException();
      if (mounted) apply(result);
    } catch (_) {
      if (mounted)
        setState(
          () => error = tr(
            'No pude leer el QR. Centra el código completo y prueba con más luz.',
            'I couldn\'t read the QR code. Center the whole code and try with more light.',
          ),
        );
    } finally {
      if (mounted) setState(() => reading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(14),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Añadir amigo', 'Add friend'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            if (widget.local)
              Text(
                tr(
                  'Para usar el código, conectaos a la misma Wi-Fi y pídele que active la visibilidad en Mi tarjeta. El QR funciona también a distancia.',
                  'To use the code, connect to the same Wi-Fi and ask them to turn on visibility in My card. The QR code also works at a distance.',
                ),
              )
            else
              Text(
                tr(
                  'Usa un @usuario, un código de 12 caracteres o un QR. Comprueba los datos antes de enviar la solicitud.',
                  'Use an @username, a 12-character code or a QR code. Check the details before sending the request.',
                ),
              ),
            const SizedBox(height: 16),
            TextField(
              controller: input,
              enabled: !reading,
              onChanged: (_) {
                if (error != null) setState(() => error = null);
              },
              maxLength: widget.local ? 2600 : 200,
              textCapitalization: widget.local
                  ? TextCapitalization.characters
                  : TextCapitalization.none,
              onSubmitted: (_) => apply(),
              autocorrect: false,
              decoration: InputDecoration(
                counterText: '',
                hintText: widget.local
                    ? 'A4MT 62RK J7NY'
                    : tr(
                        '@usuario o A4MT 62RK J7NY',
                        '@username or A4MT 62RK J7NY',
                      ),
                labelText: widget.local
                    ? tr('Código de amistad', 'Friend code')
                    : tr('Usuario o código', 'Username or code'),
                errorText: error,
                errorMaxLines: 2,
                suffixIcon: IconButton(
                  tooltip: tr('Pegar', 'Paste'),
                  onPressed: () async {
                    final d = await Clipboard.getData(Clipboard.kTextPlain);
                    if (mounted && d?.text != null) {
                      setState(() {
                        input.text = d!.text!.trim();
                        error = null;
                      });
                    }
                  },
                  icon: const Icon(Icons.content_paste_rounded),
                ),
              ),
            ),
            if (androidPhone) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: reading ? null : scanQr,
                label: Text(tr('Escanear QR', 'Scan QR')),
                icon: const Icon(Icons.qr_code_scanner),
              ),
              TextButton.icon(
                onPressed: reading ? null : () => readQr(ImageSource.gallery),
                label: Text(
                  tr('Leer QR de una imagen', 'Read QR from an image'),
                ),
                icon: const Icon(Icons.image_outlined),
              ),
              if (reading) const LoadingBar(),
            ],
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(tr('Cancelar', 'Cancel')),
                ),
                FilledButton(
                  onPressed: reading ? null : () => apply(),
                  child: Text(
                    widget.local
                        ? tr('Revisar tarjeta', 'Review card')
                        : tr('Enviar solicitud', 'Send request'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _FriendBadge extends StatefulWidget {
  final String raw, alias;
  final bool local;
  const _FriendBadge(this.raw, this.local, this.alias);
  @override
  State<_FriendBadge> createState() => _FriendBadgeState();
}

class _FriendBadgeState extends State<_FriendBadge>
    with WidgetsBindingObserver {
  late final code = widget.local
      ? friendCode(widget.raw.split('.')[1])
      : widget.raw;
  final qr = GlobalKey();
  Timer? timer;
  int left = 0;
  bool busy = false;
  String? info;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      stop();
      if (mounted) setState(() {});
    }
  }

  Future<void> stop() async {
    timer?.cancel();
    left = 0;
    if (widget.local) {
      try {
        await phone.invokeMethod('stopFriend');
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    stop();
    super.dispose();
  }

  Future<void> shareLink() async {
    final link = friendLink(widget.raw);
    try {
      final box = context.findRenderObject() as RenderBox?;
      await Share.share(
        tr('Añádeme en LifeQuest: $link', 'Add me on LifeQuest: $link'),
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: link));
      if (mounted) setState(() => info = tr('Enlace copiado.', 'Link copied.'));
    }
  }

  Future<void> change(bool v) async {
    setState(() {
      busy = true;
      info = null;
    });
    try {
      if (v) {
        await phone.invokeMethod('offerFriend', {
          'card': widget.raw,
          'code': code,
        });
        if (!mounted ||
            WidgetsBinding.instance.lifecycleState !=
                AppLifecycleState.resumed) {
          await stop();
          return;
        }
        left = 120;
        timer = Timer.periodic(const Duration(seconds: 1), (t) {
          if (!mounted) {
            t.cancel();
            return;
          }
          if (left <= 1) {
            stop();
          } else {
            left--;
          }
          setState(() {});
        });
      } else {
        await stop();
      }
    } catch (_) {
      info = tr(
        'No se pudo iniciar en esta red. Comparte el QR o conecta el móvil a una Wi-Fi de confianza.',
        'Could not start on this network. Share the QR code or connect the phone to a Wi-Fi you trust.',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.local
                ? tr('Mi tarjeta de amistad', 'My friend card')
                : tr('Mi código de amistad', 'My friend code'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            widget.alias,
            style: TextStyle(
              color: context.lq.lilac,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          RepaintBoundary(
            key: qr,
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(14),
              child: QrImageView(
                data: friendLink(widget.raw),
                size: (MediaQuery.sizeOf(context).width - 108).clamp(
                  130.0,
                  215.0,
                ),
                backgroundColor: Colors.white,
                semanticsLabel: tr('Código QR de amistad', 'Friend QR code'),
              ),
            ),
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SelectableText(
                  codeLabel(code),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 23,
                    letterSpacing: 1.6,
                  ),
                ),
                IconButton(
                  tooltip: tr('Copiar código', 'Copy code'),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (mounted)
                      setState(
                        () => info = tr('Código copiado.', 'Code copied.'),
                      );
                  },
                  icon: const Icon(Icons.copy_rounded),
                ),
              ],
            ),
          ),
          if (widget.local) ...[
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: left > 0,
              onChanged: busy ? null : change,
              title: Text(
                left > 0
                    ? tr('Visible durante $left s', 'Visible for $left s')
                    : tr(
                        'Visible por Wi-Fi · 2 min',
                        'Visible over Wi-Fi · 2 min',
                      ),
              ),
              subtitle: Text(
                tr(
                  'Solo en una red de confianza. Quien tenga el código podrá recibir tu usuario y niveles mientras esta pantalla esté abierta.',
                  'Only on a network you trust. Whoever has the code can receive your username and levels while this screen is open.',
                ),
              ),
            ),
            Text(
              tr(
                'Puedes enviar la imagen del QR sin activar esta opción.',
                'You can send the QR image without turning this on.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.lq.subtle),
            ),
          ],
          if (!widget.local)
            Text(
              tr(
                'Comparte el enlace, el código de 12 caracteres o el QR.',
                'Share the link, the 12-character code or the QR code.',
              ),
              style: TextStyle(color: context.lq.subtle),
              textAlign: TextAlign.center,
            ),
          if (info != null) Announce(Text(info!, textAlign: TextAlign.center)),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: shareLink,
            icon: const Icon(Icons.link_rounded),
            label: Text(tr('Compartir enlace', 'Share link')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => sendPng(context, qr, 'LifeQuest-amistad.png'),
            icon: const Icon(Icons.ios_share),
            label: Text(tr('Compartir QR', 'Share QR')),
          ),
        ],
      ),
    ),
  );
}
