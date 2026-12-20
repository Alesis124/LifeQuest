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
import 'avatar.dart';
import 'model.dart';
import 'phone.dart';
import 'progress.dart';
import 'style.dart';
import 'vector.dart';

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
    final tag = season == Season.at(DateTime.now()).id ? 'Pase' : season;
    return 'Nivel total $total · $tag $pass\n${d.day}/${d.month}/${d.year} · ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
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
  const FriendsPanel({
    super.key,
    required this.prefs,
    required this.local,
    required this.name,
    required this.career,
    required this.pass,
    this.openRanking,
  });
  @override
  State<FriendsPanel> createState() => _FriendsPanelState();
}

class _FriendsPanelState extends State<FriendsPanel> {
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
        error = 'No se han podido leer los amigos de este móvil.';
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
            ? 'No se pudo guardar en el móvil.'
            : e is FormatException
            ? 'Revisa la tarjeta. Debe ser de otra persona y estar completa.'
            : 'No se pudo abrir la tarjeta. Comprueba el dispositivo e inténtalo otra vez.';
      } else {
        error = e.toString().contains('User not found')
            ? 'Comprueba el usuario o el código de otra persona.'
            : e.toString().contains('Incoming request')
            ? 'Ya hay una solicitud de esa persona.'
            : apiErrorMessage(e);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> online([String? action, String? name]) => run(() async {
    if (action != null)
      await api('/friends/$action', method: 'POST', body: {'name': name});
    final p = await api('/profile');
    final f = await api('/friends');
    final r = await api('/ranking?period=season');
    if (!mounted) return;
    code = p['code'];
    handle = p['name'];
    contacts = List<Map>.from(f);
    scores = {for (final row in r) row['name']: row};
    if (action == 'request') notice('Solicitud enviada.');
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
              child: const Text('Cancelar'),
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
    final input = await showDialog<String>(
      context: context,
      builder: (_) => _AddFriend(local: local),
    );
    if (!mounted || input == null) return;
    if (!local) {
      await online('request', input.replaceFirst(RegExp(r'^@'), ''));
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
          error =
              'No encuentro esa tarjeta. Conectaos a la misma Wi-Fi y activad la visibilidad en Mi tarjeta, o usa el QR.';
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
        notice('Ya tienes esa tarjeta o una más reciente.');
        return;
      }
      if (!await confirm(
            old == null ? 'Añadir a ${item.name}' : 'Actualizar a ${old.name}',
            '${item.name}\n${item.label}\n\nConfirma que conoces a quien te envió la tarjeta. Se guardará en este teléfono.',
            old == null ? 'Añadir' : 'Actualizar',
          ) ||
          !mounted)
        return;
      await persist([item, ...cards.where((x) => x.id != item.id)]);
      notice(
        old == null
            ? 'Amigo añadido. Comparte tu tarjeta para que también pueda añadirte.'
            : 'Niveles actualizados.',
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
      notice('No se pudo generar la tarjeta de amistad.');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) =>
          _FriendBadge(raw, local, local ? widget.name : '@$handle'),
    );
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
      tooltip: 'Quitar amigo',
      onPressed: busy
          ? null
          : () async {
              if (await confirm(
                    '¿Quitar a ${friend.name}?',
                    'Se eliminará su tarjeta de este dispositivo.',
                    'Quitar',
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
      leading: accepted ? ProfilePhoto(name: name, radius: 16) : null,
      title: Text('@$name'),
      subtitle: Text(
        !accepted
            ? (incoming ? 'Solicitud recibida' : 'Solicitud enviada')
            : score == null
            ? 'Niveles privados'
            : 'Nivel total ${score['level']} · Pase ${score['season_level']}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (incoming)
            IconButton(
              tooltip: 'Aceptar',
              onPressed: busy ? null : () => online('accept', name),
              icon: const Icon(Icons.check),
            ),
          IconButton(
            tooltip: accepted ? 'Quitar amigo' : 'Cancelar solicitud',
            onPressed: busy
                ? null
                : () async {
                    if (await confirm(
                          accepted
                              ? '¿Quitar a @$name?'
                              : '¿Cancelar la solicitud?',
                          'Esta acción afecta a la relación con @$name.',
                          'Confirmar',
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
                child: Text(
                  'Amigos · $count',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (!local)
                IconButton(
                  tooltip: 'Actualizar amigos',
                  onPressed: busy ? null : () => online(),
                  icon: const Icon(Icons.refresh),
                ),
              IconButton.filledTonal(
                tooltip: 'Añadir amigo',
                onPressed: busy ? null : add,
                icon: const Icon(Icons.person_add_alt_1_outlined),
              ),
            ],
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (count == 0 && !busy)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                local
                    ? 'Añade a tus amigos por código o QR para ver sus niveles.'
                    : 'Busca por usuario o código de amistad.',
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
                  child: const Text('Añadir amigo'),
                ),
              OutlinedButton.icon(
                onPressed: busy || (!local && code == null) ? null : share,
                icon: const Icon(Icons.qr_code_rounded),
                label: Text(local ? 'Mi tarjeta' : 'Mi código'),
              ),
              if (!local)
                TextButton(
                  onPressed: widget.openRanking,
                  child: const Text('Ver ranking'),
                ),
            ],
          ),
          if (local)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'En modo local, vuelve a intercambiar la tarjeta para actualizar los niveles.',
                style: TextStyle(fontSize: 12, color: context.lq.subtle),
              ),
            ),
        ],
      ),
      inset: 16,
    );
  }
}

class _AddFriend extends StatefulWidget {
  final bool local;
  const _AddFriend({required this.local});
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
    final data = (scanned ?? input.text).trim();
    final code = cleanCode(data);
    if (widget.local && data.startsWith('LQ2.') && data.length <= 2200) {
      Navigator.pop(context, data);
    } else if (codeValid(code)) {
      Navigator.pop(context, code);
    } else if (!widget.local &&
        RegExp(r'^@?[A-Za-z0-9_]{3,32}$').hasMatch(data)) {
      Navigator.pop(context, data);
    } else {
      setState(
        () => error = widget.local
            ? 'Usa un código de 12 letras y números o un QR de un perfil local.'
            : 'Escribe el usuario o escanea un QR de una cuenta en línea.',
      );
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
          () => error =
              'No pude leer el QR. Centra el código completo y prueba con más luz.',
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
            Text('Añadir amigo', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            if (widget.local)
              const Text(
                'Para usar el código, conectaos a la misma Wi-Fi y pídele que active la visibilidad en Mi tarjeta. El QR funciona también a distancia.',
              ),
            const SizedBox(height: 12),
            TextField(
              controller: input,
              maxLength: widget.local ? 2200 : 64,
              textCapitalization: TextCapitalization.characters,
              onSubmitted: (_) => apply(),
              autocorrect: false,
              decoration: InputDecoration(
                counterText: '',
                hintText: 'A4MT 62RK J7NY',
                labelText: widget.local
                    ? 'Código de amistad'
                    : 'Usuario o código',
                errorText: error,
                errorMaxLines: 2,
                suffixIcon: IconButton(
                  tooltip: 'Pegar',
                  onPressed: () async {
                    final d = await Clipboard.getData(Clipboard.kTextPlain);
                    if (mounted && d?.text != null)
                      input.text = d!.text!.trim();
                  },
                  icon: const Icon(Icons.content_paste_rounded),
                ),
              ),
            ),
            if (androidPhone) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: reading ? null : () => readQr(ImageSource.camera),
                label: const Text('Fotografiar QR'),
                icon: const Icon(Icons.qr_code_scanner),
              ),
              TextButton.icon(
                onPressed: reading ? null : () => readQr(ImageSource.gallery),
                label: const Text('Leer QR de una imagen'),
                icon: const Icon(Icons.image_outlined),
              ),
              if (reading) const LinearProgressIndicator(),
            ],
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: reading ? null : () => apply(),
                  child: Text(
                    widget.local ? 'Revisar tarjeta' : 'Enviar solicitud',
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
      info =
          'No se pudo iniciar en esta red. Comparte el QR o conecta el móvil a una Wi-Fi de confianza.';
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
            widget.local ? 'Mi tarjeta de amistad' : 'Mi código de amistad',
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
                data: widget.raw,
                size: 215,
                backgroundColor: Colors.white,
                semanticsLabel: 'Código QR de amistad',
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
                  tooltip: 'Copiar código',
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (mounted) setState(() => info = 'Código copiado.');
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
                    ? 'Visible durante $left s'
                    : 'Visible por Wi-Fi · 2 min',
              ),
              subtitle: const Text(
                'Solo en una red de confianza. Quien tenga el código podrá recibir tu usuario y niveles mientras esta pantalla esté abierta.',
              ),
            ),
            Text(
              'Puedes enviar la imagen del QR sin activar esta opción.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.lq.subtle),
            ),
          ],
          if (info != null) Text(info!, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => sendPng(context, qr, 'LifeQuest-amistad.png'),
            icon: const Icon(Icons.ios_share),
            label: const Text('Compartir QR'),
          ),
        ],
      ),
    ),
  );
}
