import 'package:material_ui/material_ui.dart';

import 'a11y.dart';
import 'api.dart';
import 'phone.dart';
import 'style.dart';
import 'i18n.dart';

/// Abre en el navegador la política de privacidad, en el idioma de la app.
Future<void> openPrivacyPolicy(BuildContext context) async {
  try {
    if (!androidPhone) throw UnsupportedError('browser');
    await appChannel.invokeMethod<void>('openPrivacy', {'lang': appLanguage});
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr(
            'La política está en lifequest.alesis.es/privacidad',
            'The policy is at lifequest.alesis.es/privacidad',
          ),
        ),
      ),
    );
  }
}

/// Cuenta pública o privada. Es pública mientras no se cambie.
class PrivacyPage extends StatefulWidget {
  final Future<dynamic> Function(String) read;
  final Future<void> Function(bool private)? write;
  final Future<void> Function(String name)? unblock;
  const PrivacyPage({super.key, this.read = api, this.write, this.unblock});
  @override
  State<PrivacyPage> createState() => _PrivacyPageState();
}

class _PrivacyPageState extends State<PrivacyPage> {
  /// `null` mientras no se sepa: el interruptor no se enseña a ciegas.
  bool? private;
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
      final p = await widget.read('/profile');
      if (!mounted) return;
      if (p is Map && p['private'] is bool) {
        private = p['private'] as bool;
      } else {
        error = tr(
          'Falta actualizar el servidor para cambiar la privacidad.',
          'The server needs updating before privacy can be changed.',
        );
      }
    } catch (e) {
      if (mounted) error = apiErrorMessage(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> change(bool value) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final write = widget.write;
      if (write != null) {
        await write(value);
      } else {
        await api('/privacy', method: 'PUT', body: {'private': value});
      }
      if (mounted) private = value;
    } catch (e) {
      if (mounted) error = apiErrorMessage(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = private;
    final subtle = TextStyle(color: context.lq.subtle, fontSize: 13);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Privacidad de la cuenta', 'Account privacy')),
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
                  if (busy) const LoadingBar(),
                  if (error != null)
                    Panel(
                      Column(
                        children: [
                          Announce(Text(error!, textAlign: TextAlign.center)),
                          if (value == null)
                            TextButton.icon(
                              onPressed: busy ? null : load,
                              icon: const Icon(Icons.refresh),
                              label: Text(tr('Reintentar', 'Retry')),
                            ),
                        ],
                      ),
                    ),
                  if (value != null) ...[
                    Panel(
                      SwitchListTile.adaptive(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                        ),
                        title: Text(
                          tr('Cuenta privada', 'Private account'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          value
                              ? tr(
                                  'Solo tus amigos ven tu foto, biografía, niveles, racha y logros. Los demás solo ven tu usuario.',
                                  'Only your friends see your photo, bio, levels, streak and achievements. Everyone else only sees your username.',
                                )
                              : tr(
                                  'Quien tenga cuenta en LifeQuest y sepa tu usuario o tu código puede ver tu foto, biografía, niveles, racha y logros.',
                                  'Anyone with a LifeQuest account who knows your username or code can see your photo, bio, levels, streak and achievements.',
                                ),
                          style: subtle,
                        ),
                        value: value,
                        onChanged: busy ? null : change,
                      ),
                      inset: 5,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      tr(
                        'Si envías una solicitud de amistad, esa persona puede ver tu perfil para decidir. Tus tareas, notas y calendario no salen en el perfil.',
                        'If you send a friend request, that person can see your profile to decide. Your tasks, notes and calendar are not part of the profile.',
                      ),
                      style: subtle,
                    ),
                    const SizedBox(height: 14),
                    Panel(
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                        ),
                        leading: const Icon(Icons.block),
                        title: Text(
                          tr('Personas bloqueadas', 'Blocked people'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => BlockedPage(
                              read: widget.read,
                              unblock: widget.unblock,
                            ),
                          ),
                        ),
                      ),
                      inset: 5,
                    ),
                  ],
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => openPrivacyPolicy(context),
                    icon: const Icon(Icons.policy_outlined),
                    label: Text(tr('Política de privacidad', 'Privacy policy')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A quién has bloqueado. Desde aquí se puede deshacer.
class BlockedPage extends StatefulWidget {
  final Future<dynamic> Function(String) read;
  final Future<void> Function(String name)? unblock;
  const BlockedPage({super.key, this.read = api, this.unblock});
  @override
  State<BlockedPage> createState() => _BlockedPageState();
}

class _BlockedPageState extends State<BlockedPage> {
  List<String>? names;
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
      final r = await widget.read('/blocks');
      if (r is! List) throw const FormatException();
      if (mounted) {
        names = [
          for (final row in r)
            if (row is Map && row['name'] is String) row['name'] as String,
        ];
      }
    } catch (e) {
      if (mounted) error = apiErrorMessage(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> unblock(String name) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final custom = widget.unblock;
      if (custom != null) {
        await custom(name);
      } else {
        await api('/blocks/remove', method: 'POST', body: {'name': name});
      }
      if (mounted) names = [...?names?.where((n) => n != name)];
    } catch (e) {
      if (mounted) error = apiErrorMessage(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = names;
    final subtle = TextStyle(color: context.lq.subtle);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Personas bloqueadas', 'Blocked people'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (busy) const LoadingBar(),
                  if (error != null)
                    Panel(
                      Column(
                        children: [
                          Announce(Text(error!, textAlign: TextAlign.center)),
                          if (list == null)
                            TextButton.icon(
                              onPressed: busy ? null : load,
                              icon: const Icon(Icons.refresh),
                              label: Text(tr('Reintentar', 'Retry')),
                            ),
                        ],
                      ),
                    ),
                  if (list != null && list.isEmpty)
                    Text(
                      tr(
                        'No has bloqueado a nadie. Puedes hacerlo desde el menú de su perfil.',
                        'You have not blocked anyone. You can do it from the menu on their profile.',
                      ),
                      textAlign: TextAlign.center,
                      style: subtle,
                    ),
                  if (list != null)
                    for (final name in list)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.person_off_outlined),
                        title: Text('@$name'),
                        trailing: TextButton(
                          onPressed: busy ? null : () => unblock(name),
                          child: Text(tr('Desbloquear', 'Unblock')),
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
}
