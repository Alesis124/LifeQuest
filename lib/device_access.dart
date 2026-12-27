import 'a11y.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'google_access.dart';
import 'session.dart';
import 'i18n.dart';

/// Add another sign-in method to the **same** Firebase account. No account is
/// created here. Only the authenticated user's verified email can be linked.
class DeviceAccess extends StatefulWidget {
  const DeviceAccess({super.key});
  @override
  State<DeviceAccess> createState() => _DeviceAccessState();
}

class _DeviceAccessState extends State<DeviceAccess> {
  final password = TextEditingController(), repeat = TextEditingController();
  late final initial = LifeSession.current;
  String? error;
  bool busy = false, hide = true;
  late bool linked = initial?.providers.contains('password') == true;
  @override
  void dispose() {
    password.dispose();
    repeat.dispose();
    super.dispose();
  }

  Future<void> connect() async {
    if (busy || linked || portableAuth) return;
    final value = password.text;
    if (value.trim().length < 8 || value.length > 256 || value != repeat.text) {
      setState(
        () => error = value != repeat.text
            ? tr('Las contraseñas no coinciden.', 'The passwords do not match.')
            : tr(
                'Usa entre 8 y 256 caracteres.',
                'Use between 8 and 256 characters.',
              ),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final auth = FirebaseAuth.instance;
      final user = auth.currentUser;
      if (user == null ||
          user.uid != initial?.uid ||
          user.email == null ||
          !user.emailVerified ||
          !user.providerData.any((p) => p.providerId == 'google.com')) {
        throw FirebaseAuthException(code: 'user-mismatch');
      }
      if (kIsWeb) {
        await user.reauthenticateWithPopup(GoogleAuthProvider());
      } else {
        final google = await googleCredential();
        if (google == null || !mounted) return;
        await user.reauthenticateWithCredential(google);
      }
      final fresh = auth.currentUser;
      if (!mounted) return;
      if (fresh == null ||
          fresh.uid != initial?.uid ||
          fresh.email != initial?.email ||
          !fresh.emailVerified) {
        throw FirebaseAuthException(code: 'user-mismatch');
      }
      await fresh.linkWithCredential(
        EmailAuthProvider.credential(email: fresh.email!, password: value),
      );
      if (auth.currentUser?.uid != initial?.uid) return;
      await fresh.reload();
      if (mounted) {
        password.clear();
        repeat.clear();
        setState(() => linked = true);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted)
        setState(
          () => error = switch (e.code) {
            'email-already-in-use' || 'credential-already-in-use' => tr(
              'Este correo está asociado a otra cuenta. No se han mezclado los perfiles.',
              'This email is linked to another account. The profiles have not been mixed.',
            ),
            'weak-password' => tr(
              'Elige una contraseña más fuerte.',
              'Choose a stronger password.',
            ),
            'operation-not-allowed' => tr(
              'Hay que activar Correo y contraseña en Firebase Authentication.',
              'Email and password must be enabled in Firebase Authentication.',
            ),
            'user-mismatch' => tr(
              'Confirma la misma cuenta de Google con el correo verificado.',
              'Confirm the same Google account with the verified email.',
            ),
            'provider-already-linked' => tr(
              'Ya hay una contraseña vinculada. Si la has olvidado, usa Recuperar contraseña al iniciar sesión.',
              'A password is already linked. If you forgot it, use Recover password when signing in.',
            ),
            _ => tr(
              'No se pudo confirmar la cuenta. Revisa tu conexión y vuelve a intentarlo.',
              'Could not confirm the account. Check your connection and try again.',
            ),
          },
        );
    } catch (_) {
      if (mounted)
        setState(
          () => error = tr(
            'No se ha podido confirmar la cuenta de Google.',
            'Could not confirm the Google account.',
          ),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        tr('Acceso en otros dispositivos', 'Access on other devices'),
      ),
    ),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 510),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  linked ? Icons.cloud_done_outlined : Icons.devices_rounded,
                  size: 54,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 20),
                Text(
                  linked
                      ? tr(
                          'Tu cuenta ya tiene acceso por correo',
                          'Your account already has email access',
                        )
                      : tr(
                          'Usa tu perfil de Google en todos tus dispositivos',
                          'Use your Google profile on all your devices',
                        ),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 14),
                SelectableText(
                  initial?.email ?? '',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                if (linked) ...[
                  Text(
                    tr(
                      'En el otro dispositivo pulsa Iniciar sesión con este correo y la contraseña de LifeQuest. Verás tus tareas y tu progreso en la misma cuenta.',
                      'On the other device, sign in with this email and your LifeQuest password. You will see your tasks and progress in the same account.',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    tr(
                      'El perfil local de cada dispositivo se conserva por separado. Si acabas de hacer cambios puedes enviarlos desde Ajustes › Tus datos › Sincronizar ahora.',
                      'Each device keeps its local profile separately. If you just made changes you can send them from Settings › Your data › Sync now.',
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(tr('Entendido', 'Got it')),
                  ),
                ] else ...[
                  Text(
                    tr(
                      'Crea una contraseña propia de LifeQuest. Confirmarás tu identidad con Google y mantendrás el mismo usuario, tus tareas y tu progreso. Seguirás pudiendo entrar con Google en Android y web.',
                      'Create a LifeQuest password of your own. You will confirm your identity with Google and keep the same user, tasks and progress. You can still sign in with Google on Android and the web.',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    tr(
                      'Elige una contraseña distinta de la que usas en Google.',
                      'Choose a password different from your Google one.',
                    ),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: password,
                    enabled: !busy,
                    obscureText: hide,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: InputDecoration(
                      labelText: tr(
                        'Contraseña de LifeQuest',
                        'LifeQuest password',
                      ),
                      helperText: tr(
                        'Mínimo 8 caracteres',
                        'At least 8 characters',
                      ),
                      suffixIcon: IconButton(
                        tooltip: hide
                            ? tr('Mostrar contraseña', 'Show password')
                            : tr('Ocultar contraseña', 'Hide password'),
                        onPressed: () => setState(() => hide = !hide),
                        icon: Icon(
                          hide
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: repeat,
                    enabled: !busy,
                    obscureText: hide,
                    autocorrect: false,
                    enableSuggestions: false,
                    onSubmitted: (_) => connect(),
                    decoration: InputDecoration(
                      labelText: tr(
                        'Repite la contraseña',
                        'Repeat the password',
                      ),
                    ),
                  ),
                  if (error != null)
                    Announce(
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: busy ? null : connect,
                    child: Text(
                      tr('Confirmar con Google', 'Confirm with Google'),
                    ),
                  ),
                  if (busy) const LoadingBar(),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> showAccessHelp(BuildContext context) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    scrollable: true,
    icon: const Icon(Icons.devices_rounded),
    title: Text(
      tr('¿Ya entras con Google?', 'Already signing in with Google?'),
    ),
    content: Text(
      tr(
        '1. En Android o en la web, abre tu cuenta de LifeQuest con Google.\n\n2. Ve a Perfil › Ajustes › Acceso en otros dispositivos. Si te lo pide, crea una contraseña propia de LifeQuest y confirma con Google.\n\n3. Vuelve aquí e inicia sesión con ese correo y la contraseña de LifeQuest. Así conservarás tu perfil. No crees otra cuenta.',
        '1. On Android or the web, open your LifeQuest account with Google.\n\n2. Go to Profile › Settings › Access on other devices. If asked, create a LifeQuest password and confirm with Google.\n\n3. Come back here and sign in with that email and the LifeQuest password. That way you keep your profile. Do not create another account.',
      ),
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(ctx),
        child: Text(tr('Entendido', 'Got it')),
      ),
    ],
  ),
);
