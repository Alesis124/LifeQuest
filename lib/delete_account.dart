import 'a11y.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'avatar_edit.dart';
import 'google_access.dart';
import 'i18n.dart';

/// Borra de este dispositivo todo lo que era de una cuenta. Las claves llevan
/// el identificador, que es largo y al azar: no hay otras que lo contengan.
Future<void> forgetAccount(SharedPreferences prefs, String uid) async {
  if (uid.isEmpty) return;
  for (final key in prefs.getKeys().where((k) => k.contains(uid)).toList()) {
    await prefs.remove(key);
  }
  try {
    await AvatarArchive.forProfile(uid).clear();
  } catch (_) {
    // La copia para recortar la foto no sirve sin la cuenta.
  }
}

/// Los datos ya no están, pero el acceso no se pudo quitar.
const signInLeft = 'sign-in-left';

String deletionError(Object e) {
  if (e is StateError && e.message == signInLeft)
    return tr(
      'Tus datos ya se han borrado, pero no se pudo quitar el acceso. Vuelve a intentarlo.',
      'Your data is already deleted, but the sign-in could not be removed. Try again.',
    );
  final text = e.toString();
  if (e is FirebaseAuthException) {
    switch (e.code) {
      case 'wrong-password' || 'invalid-credential':
        return tr('La contraseña no es correcta.', 'Wrong password.');
      case 'user-mismatch':
        return tr(
          'Elige la misma cuenta de Google con la que entraste.',
          'Choose the same Google account you signed in with.',
        );
      case 'too-many-requests':
        return tr(
          'Demasiados intentos. Espera un momento y vuelve a probar.',
          'Too many attempts. Wait a moment and try again.',
        );
    }
  }
  if (e is PlatformException || e is FirebaseAuthException) {
    final issue = googleIssue(e);
    if (issue != null && issue.message.isNotEmpty) return issue.message;
  }
  if (text.contains('Servidor 404') || text.contains('Servidor 405'))
    return tr(
      'El servidor todavía no permite borrar cuentas. No se ha borrado nada.',
      'The server cannot delete accounts yet. Nothing has been deleted.',
    );
  if (text.contains('Recent login'))
    return tr(
      'Vuelve a confirmar que eres tú e inténtalo de nuevo.',
      'Confirm it is you again and retry.',
    );
  if (isConnectionError(e))
    return tr(
      'Sin conexión. Para eliminar la cuenta necesitas internet.',
      'No connection. You need internet to delete the account.',
    );
  return apiErrorMessage(e);
}

/// Los dos pasos: el aviso de siempre y demostrar que eres tú. [erase] hace el
/// borrado y devuelve false si la persona se echa atrás en la ventana de
/// Google. Devuelve true cuando la cuenta ya no existe.
Future<bool> askDeleteAccount(
  BuildContext context, {
  required String? email,
  required bool password,
  required bool google,
  required Future<bool> Function(String? password) erase,
}) async {
  final sure = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      icon: Icon(Icons.warning_amber_rounded, color: _danger(c)),
      title: Text(
        tr(
          '¿Seguro que quieres eliminar tu cuenta?',
          'Are you sure you want to delete your account?',
        ),
      ),
      content: Text(
        tr(
          'Se borrarán para siempre tus tareas, tu progreso, tus notas, tu foto, tus amigos y tus retos. No se puede deshacer.\n\nLo que tengas en Google Calendar no se toca. Si quieres guardar una copia, antes expórtala en Tus datos.',
          'Your tasks, progress, notes, photo, friends and challenges will be deleted forever. This cannot be undone.\n\nWhatever you have in Google Calendar is not touched. If you want a copy, export it first in Your data.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: Text(tr('Cancelar', 'Cancel')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: _danger(c),
            foregroundColor: Theme.of(c).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(c, true),
          child: Text(tr('Sí, eliminar', 'Yes, delete')),
        ),
      ],
    ),
  );
  if (sure != true || !context.mounted) return false;
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ProveIdentity(
          email: email,
          password: password,
          google: google,
          erase: erase,
        ),
      ) ??
      false;
}

Color _danger(BuildContext context) => Theme.of(context).colorScheme.error;

class _ProveIdentity extends StatefulWidget {
  final String? email;
  final bool password, google;
  final Future<bool> Function(String? password) erase;
  const _ProveIdentity({
    required this.email,
    required this.password,
    required this.google,
    required this.erase,
  });
  @override
  State<_ProveIdentity> createState() => _ProveIdentityState();
}

class _ProveIdentityState extends State<_ProveIdentity> {
  final secret = TextEditingController();
  bool busy = false, hide = true;
  String? error;

  @override
  void dispose() {
    secret.dispose();
    super.dispose();
  }

  Future<void> run(String? password) async {
    if (busy) return;
    if (password != null && password.isEmpty) {
      setState(
        () => error = tr('Escribe tu contraseña.', 'Enter your password.'),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (await widget.erase(password)) {
        if (mounted) Navigator.pop(context, true);
        return;
      }
    } catch (e) {
      if (mounted) error = deletionError(e);
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      scrollable: true,
      title: Text(tr('Confirma que eres tú', 'Confirm it is you')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.email == null
                ? tr(
                    'Es el último paso antes de borrar la cuenta.',
                    'This is the last step before deleting the account.',
                  )
                : tr(
                    'Es el último paso antes de borrar la cuenta ${widget.email}.',
                    'This is the last step before deleting the account ${widget.email}.',
                  ),
          ),
          if (widget.password) ...[
            const SizedBox(height: 14),
            TextField(
              controller: secret,
              enabled: !busy,
              obscureText: hide,
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: (_) => run(secret.text),
              decoration: InputDecoration(
                labelText: tr('Contraseña', 'Password'),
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
          ],
          if (busy)
            const Padding(
              padding: EdgeInsets.only(top: 14),
              child: LoadingBar(),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Announce(
                Text(error!, style: TextStyle(color: _danger(context))),
              ),
            ),
          if (widget.google) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: busy ? null : () => run(null),
              child: Text(
                tr(
                  'Confirmar con Google y eliminar',
                  'Confirm with Google and delete',
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: Text(tr('Cancelar', 'Cancel')),
        ),
        if (widget.password)
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _danger(context),
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: busy ? null : () => run(secret.text),
            child: Text(tr('Eliminar cuenta', 'Delete account')),
          ),
      ],
    ),
  );
}
