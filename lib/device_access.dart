import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'google_access.dart';
import 'session.dart';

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
            ? 'Las contraseñas no coinciden.'
            : 'Usa entre 8 y 256 caracteres.',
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
            'email-already-in-use' || 'credential-already-in-use' =>
              'Este correo está asociado a otra cuenta. No se han mezclado los perfiles.',
            'weak-password' => 'Elige una contraseña más fuerte.',
            'operation-not-allowed' =>
              'Hay que activar Correo y contraseña en Firebase Authentication.',
            'user-mismatch' =>
              'Confirma la misma cuenta de Google con el correo verificado.',
            'provider-already-linked' =>
              'Ya hay una contraseña vinculada. Si la has olvidado, usa Recuperar contraseña al iniciar sesión.',
            _ =>
              'No se pudo confirmar la cuenta. Revisa tu conexión y vuelve a intentarlo.',
          },
        );
    } catch (_) {
      if (mounted)
        setState(
          () => error = 'No se ha podido confirmar la cuenta de Google.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Acceso en otros dispositivos')),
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
                      ? 'Tu cuenta ya tiene acceso por correo'
                      : 'Usa tu perfil de Google en todos tus dispositivos',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 14),
                SelectableText(
                  initial?.email ?? '',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                if (linked) ...[
                  const Text(
                    'En el otro dispositivo pulsa Iniciar sesión con este correo y la contraseña de LifeQuest. Verás tus tareas y tu progreso en la misma cuenta.',
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'El perfil local de cada dispositivo se conserva por separado. Si acabas de hacer cambios puedes enviarlos desde Ajustes › Tus datos › Sincronizar ahora.',
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Entendido'),
                  ),
                ] else ...[
                  const Text(
                    'Crea una contraseña propia de LifeQuest. Confirmarás tu identidad con Google y mantendrás el mismo usuario, tus tareas y tu progreso. Seguirás pudiendo entrar con Google en Android y web.',
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Elige una contraseña distinta de la que usas en Google.',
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
                      labelText: 'Contraseña de LifeQuest',
                      helperText: 'Mínimo 8 caracteres',
                      suffixIcon: IconButton(
                        tooltip: hide
                            ? 'Mostrar contraseña'
                            : 'Ocultar contraseña',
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
                    decoration: const InputDecoration(
                      labelText: 'Repite la contraseña',
                    ),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: busy ? null : connect,
                    child: const Text('Confirmar con Google'),
                  ),
                  if (busy) const LinearProgressIndicator(),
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
    title: const Text('¿Ya entras con Google?'),
    content: const Text(
      '1. En Android o en la web, abre tu cuenta de LifeQuest con Google.\n\n2. Ve a Perfil › Ajustes › Acceso en otros dispositivos. Si te lo pide, crea una contraseña propia de LifeQuest y confirma con Google.\n\n3. Vuelve aquí e inicia sesión con ese correo y la contraseña de LifeQuest. Así conservarás tu perfil. No crees otra cuenta.',
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(ctx),
        child: const Text('Entendido'),
      ),
    ],
  ),
);
