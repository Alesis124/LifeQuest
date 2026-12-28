import 'package:material_ui/material_ui.dart';

import 'a11y.dart';
import 'api.dart';
import 'style.dart';
import 'i18n.dart';

/// Cuenta pública o privada. Es pública mientras no se cambie.
class PrivacyPage extends StatefulWidget {
  final Future<dynamic> Function(String) read;
  final Future<void> Function(bool private)? write;
  const PrivacyPage({super.key, this.read = api, this.write});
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
