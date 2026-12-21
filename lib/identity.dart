import 'session.dart';
import 'device_access.dart';
import 'dart:math';
import 'google_access.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'account.dart';
import 'avatar.dart';
import 'phone.dart';
import 'style.dart';

const localProfileKey = 'lq-personal-v1';

const localOutKey = 'lq-local-out';
const localGoogleKey = 'lq-google-calendar';
const localAliasKey = 'lq-alias';
Future<String> fallbackAlias(SharedPreferences prefs) async {
  final old = prefs.getString(localAliasKey);
  if (old != null) return old;
  final alias = 'jugador_${100000 + Random.secure().nextInt(900000)}';
  await prefs.setString(localAliasKey, alias);
  return alias;
}

({String name, String email, String handle}) person(
  bool local,
  SharedPreferences prefs,
) {
  if (!local) {
    final user = LifeSession.current;
    final value = user?.displayName?.trim() ?? '';
    return (
      name: value.isEmpty ? 'Mi perfil' : value,
      email: user?.email ?? '',
      handle: prefs.getString('lq-handle-${user?.uid}') ?? 'jugador',
    );
  }
  final alias = prefs.getString(localAliasKey) ?? 'jugador';
  try {
    final p = jsonDecode(prefs.getString(localProfileKey) ?? '{}');
    final name = (p['name'] as String? ?? '').trim();
    return (
      name: name.isEmpty ? 'Perfil local' : name,
      email: (p['email'] as String? ?? ''),
      handle: p['handle'] as String? ?? alias,
    );
  } catch (_) {
    return (name: 'Perfil local', email: '', handle: alias);
  }
}

String storedBio(SharedPreferences prefs, {String? uid}) {
  if (uid != null) return prefs.getString('lq-bio-$uid') ?? '';
  try {
    final data = jsonDecode(prefs.getString(localProfileKey) ?? '{}');
    return (data['bio'] as String? ?? '').trim();
  } catch (_) {
    return '';
  }
}

class StartupLock extends StatefulWidget {
  final Widget child;
  const StartupLock({super.key, required this.child});
  @override
  State<StartupLock> createState() => _StartupLockState();
}

class _StartupLockState extends State<StartupLock> {
  bool? locked;
  bool busy = false;
  String? error;
  final password = TextEditingController();
  @override
  void initState() {
    super.initState();
    check();
  }

  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> check([String action = 'hasLock']) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await phone.invokeMethod<bool>(
        action,
        action == 'unlock' ? password.text : null,
      );
      if (r == null) throw StateError('empty');
      if (!mounted) return;
      if (action == 'hasLock') {
        locked = r;
      } else if (r) {
        locked = false;
        password.clear();
      } else if (action == 'unlock') {
        error = 'Contraseña incorrecta.';
      }
    } catch (_) {
      error = 'No se ha podido comprobar el bloqueo. Inténtalo otra vez.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (locked == false) return widget.child;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: Brand()),
                  const SizedBox(height: 32),
                  if (locked == true) ...[
                    Text(
                      'Desbloquea tu perfil',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: password,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: const InputDecoration(
                        labelText: 'Contraseña de apertura',
                      ),
                      onSubmitted: (_) => check('unlock'),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: busy ? null : () => check('unlock'),
                      child: const Text('Desbloquear'),
                    ),
                    TextButton(
                      onPressed: busy ? null : () => check('resetLock'),
                      child: const Text(
                        'Quitar contraseña con el bloqueo del móvil',
                      ),
                    ),
                  ],
                  if (busy) const LinearProgressIndicator(),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  if (!busy && locked == null)
                    TextButton(
                      onPressed: check,
                      child: const Text('Reintentar'),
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

class AccountEdit extends StatefulWidget {
  final bool local;
  final SharedPreferences prefs;
  final Color frame;
  const AccountEdit({
    super.key,
    required this.local,
    required this.prefs,
    required this.frame,
  });
  @override
  State<AccountEdit> createState() => _AccountEditState();
}

class _AccountEditState extends State<AccountEdit> {
  late final initial = person(widget.local, widget.prefs);
  late final name = TextEditingController(
    text: initial.name == 'Perfil local' || initial.name == 'Mi perfil'
        ? ''
        : initial.name,
  );
  late final mail = TextEditingController(text: initial.email);
  final handle = TextEditingController();
  late final accountUid = widget.local ? null : LifeSession.current?.uid;
  late final bio = TextEditingController(
    text: !widget.local && accountUid == null
        ? ''
        : storedBio(widget.prefs, uid: accountUid),
  );
  String? oldBio;
  String? oldHandle, error;
  bool busy = false;
  bool get passwordProvider =>
      widget.local ||
      LifeSession.current?.providers.contains('password') == true;
  @override
  void initState() {
    super.initState();
    if (!widget.local) {
      loadHandle();
    } else {
      handle.text = initial.handle;
    }
  }

  Future<void> loadHandle() async {
    try {
      final p = await api('/profile', expectedUser: accountUid);
      if (mounted)
        setState(() {
          oldHandle = p['name'];
          handle.text = oldHandle!;
          if (p['bio'] is String) {
            oldBio = p['bio'];
            bio.text = oldBio!;
          }
        });
    } catch (e) {
      if (mounted) setState(() => error = apiErrorMessage(e));
    }
  }

  @override
  void dispose() {
    name.dispose();
    mail.dispose();
    handle.dispose();
    bio.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final n = name.text.trim(), e = mail.text.trim(), h = handle.text.trim();
    if (busy) return;
    final about = bio.text.trim().replaceAll(RegExp(r'\r\n?'), '\n');
    if (about.runes.length > 160 ||
        about.contains(
          RegExp(r'[\x00-\x09\x0b-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]'),
        )) {
      setState(
        () =>
            error = 'Revisa los caracteres de la biografía. Admite hasta 160.',
      );
      return;
    }
    if (n.contains(RegExp(r'[\x00-\x1f\u202a-\u202e\u2066-\u2069]'))) {
      setState(() => error = 'Revisa el nombre del perfil.');
      return;
    }
    if (widget.local &&
        e.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) {
      setState(() => error = 'Revisa el correo electrónico.');
      return;
    }
    if ((widget.local || (oldHandle != null && h != oldHandle)) &&
        usernameError(h) != null) {
      setState(() => error = usernameError(h));
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (widget.local) {
        if (!await widget.prefs.setString(
          localProfileKey,
          jsonEncode({
            'name': n,
            'email': e,
            'handle': h,
            if (about.isNotEmpty) 'bio': about,
          }),
        ))
          throw StateError('storage');
      } else {
        final user = LifeSession.current!;
        if (accountUid != user.uid) throw StateError('La cuenta ha cambiado.');
        final editBio = oldBio != null && oldBio != about;
        if (oldHandle != null && (h != oldHandle || editBio)) {
          await api(
            '/profile',
            method: 'PUT',
            body: {'name': h, if (editBio) 'bio': about},
            expectedUser: user.uid,
          );
          oldHandle = h;
          if (editBio) oldBio = about;
        }
        if (oldBio != null)
          await widget.prefs.setString('lq-bio-${user.uid}', oldBio!);
        if (oldHandle != null)
          await widget.prefs.setString('lq-handle-${user.uid}', oldHandle!);
        if (n != user.displayName)
          await user.updateDisplayName(n.isEmpty ? null : n);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted)
        setState(
          () => error = widget.local
              ? 'No se pudo guardar en el teléfono.'
              : apiErrorMessage(e),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> credentials(bool email) async {
    bool locked = false;
    if (widget.local) {
      try {
        locked = await phone.invokeMethod<bool>('hasLock') == true;
      } catch (_) {
        if (mounted) setState(() => error = 'No se ha podido leer el bloqueo.');
        return;
      }
    }
    if (!mounted) return;
    final message = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CredentialForm(local: widget.local, email: email, locked: locked),
      ),
    );
    if (mounted && message != null)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Editar perfil')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ProfilePhoto(
                  localStore: widget.local ? widget.prefs : null,
                  frameColor: widget.frame,
                  editable: true,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: name,
                  maxLength: 64,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nombre',
                    hintText: 'Tu nombre personal',
                  ),
                ),
                if (widget.local || oldHandle != null)
                  TextField(
                    controller: handle,
                    maxLength: 32,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Nombre de usuario',
                      helperText: 'Así te verán tus amigos.',
                      prefixText: '@',
                    ),
                  ),
                TextField(
                  key: const ValueKey('edit-bio'),
                  controller: bio,
                  enabled: !busy && (widget.local || oldBio != null),
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 160,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: 'Biografía (opcional)',
                    hintText: 'Algo sobre ti',
                    helperText: widget.local
                        ? 'Solo en este dispositivo.'
                        : oldBio != null
                        ? 'Solo la verán tus amigos aceptados.'
                        : oldHandle == null
                        ? 'Esperando al servidor…'
                        : 'Actualiza la API de LifeQuest para editar tu biografía.',
                    helperMaxLines: 3,
                  ),
                ),
                if (widget.local)
                  TextField(
                    controller: mail,
                    keyboardType: TextInputType.emailAddress,
                    maxLength: 254,
                    decoration: const InputDecoration(
                      labelText: 'Correo de contacto',
                      helperText:
                          'Opcional y privado. Se guarda en este dispositivo.',
                      helperMaxLines: 2,
                    ),
                  ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                FilledButton(
                  onPressed: busy ? null : save,
                  child: const Text('Guardar perfil'),
                ),
                const SizedBox(height: 22),
                const Divider(),
                if (!widget.local)
                  ListTile(
                    leading: const Icon(Icons.alternate_email),
                    title: const Text('Correo de la cuenta'),
                    subtitle: Text(initial.email),
                    onTap: passwordProvider ? () => credentials(true) : null,
                    trailing: passwordProvider
                        ? const Icon(Icons.chevron_right)
                        : null,
                  ),
                if (widget.local ? androidPhone : passwordProvider)
                  ListTile(
                    leading: const Icon(Icons.lock_outline),
                    title: Text(
                      widget.local
                          ? 'Contraseña de apertura'
                          : 'Cambiar contraseña',
                    ),
                    subtitle: widget.local
                        ? const Text(
                            'Opcional. Se pide al iniciar LifeQuest en este móvil.',
                          )
                        : null,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => credentials(false),
                  )
                else if (!widget.local)
                  const ListTile(
                    title: Text('Inicio de sesión con Google'),
                    subtitle: Text(
                      'Para entrar en otros equipos, abre Ajustes › Acceso en otros dispositivos.',
                    ),
                  ),
                if (widget.local)
                  Text(
                    'Tu perfil local es independiente de la cuenta de Google Calendar. El correo de contacto no sirve para iniciar sesión.',
                    style: TextStyle(color: context.lq.subtle),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class CredentialForm extends StatefulWidget {
  final bool local, email, locked;
  const CredentialForm({
    super.key,
    required this.local,
    required this.email,
    required this.locked,
  });
  @override
  State<CredentialForm> createState() => _CredentialFormState();
}

class _CredentialFormState extends State<CredentialForm> {
  final current = TextEditingController(),
      next = TextEditingController(),
      confirm = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    current.dispose();
    next.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> apply({bool remove = false}) async {
    if (busy) return;
    void fail(String s) {
      if (mounted) setState(() => error = s);
    }

    if ((!widget.local || widget.locked) && current.text.isEmpty)
      return fail('Introduce tu contraseña actual.');
    if (widget.email) {
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(next.text.trim()))
        return fail('Revisa el correo electrónico.');
    } else if (!remove) {
      if (next.text.trim().length < 8 || next.text.length > 256)
        return fail('Usa entre 8 y 256 caracteres.');
      if (next.text != confirm.text)
        return fail('Las contraseñas no coinciden.');
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (widget.local) {
        final ok = await phone.invokeMethod<bool>('setLock', {
          'old': current.text,
          'next': remove ? '' : next.text,
        });
        if (ok != true) return fail('Revisa la contraseña actual.');
      } else {
        final u = LifeSession.current!;
        await u.changePasswordOrEmail(
          current.text,
          widget.email ? next.text.trim() : next.text,
          emailChange: widget.email,
        );
      }
      if (mounted)
        Navigator.pop(
          context,
          widget.email
              ? 'Abre el enlace enviado al nuevo correo para confirmar el cambio.'
              : remove
              ? 'Contraseña desactivada.'
              : 'Contraseña actualizada.',
        );
    } on FirebaseAuthException catch (e) {
      fail(switch (e.code) {
        'email-already-in-use' => 'Esa dirección ya está en uso.',
        'weak-password' => 'Elige una contraseña más fuerte.',
        'too-many-requests' =>
          'Has hecho varios intentos. Espera e inténtalo más tarde.',
        _ =>
          'No se pudo completar el cambio. Comprueba tu contraseña y conexión.',
      });
    } on PlatformException catch (e) {
      fail(
        e.code == 'lockscreen'
            ? 'Configura el bloqueo de pantalla de Android para poder recuperar el acceso.'
            : 'No se pudo cambiar el bloqueo. Se necesita Android 8 o posterior.',
      );
    } catch (_) {
      fail('No se pudo completar la operación.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(TextEditingController c, String label, {bool mail = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: TextField(
          controller: c,
          enabled: !busy,
          autocorrect: false,
          enableSuggestions: false,
          obscureText: !mail,
          keyboardType: mail
              ? TextInputType.emailAddress
              : TextInputType.visiblePassword,
          decoration: InputDecoration(labelText: label),
        ),
      );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.email
            ? 'Cambiar correo'
            : widget.local
            ? 'Contraseña de apertura'
            : 'Cambiar contraseña',
      ),
    ),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 510),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.local)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 20),
                    child: Text(
                      'Se pedirá al iniciar la app desde cero. Si la olvidas, podrás quitarla con el bloqueo de pantalla de Android. Los avisos y el widget siguen visibles.',
                    ),
                  ),
                if (widget.locked || !widget.local)
                  field(current, 'Contraseña actual'),
                field(
                  next,
                  widget.email ? 'Nuevo correo' : 'Nueva contraseña',
                  mail: widget.email,
                ),
                if (!widget.email) field(confirm, 'Repite la contraseña'),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                FilledButton(
                  onPressed: busy ? null : () => apply(),
                  child: Text(
                    widget.email ? 'Enviar verificación' : 'Guardar contraseña',
                  ),
                ),
                if (widget.local && widget.locked)
                  TextButton(
                    onPressed: busy ? null : () => apply(remove: true),
                    child: const Text('Quitar contraseña'),
                  ),
                if (busy) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

bool googleLinked(bool local, SharedPreferences prefs) => local
    ? prefs.containsKey(localGoogleKey)
    : LifeSession.current?.providers.contains('google.com') == true;

Future<String?> manageGoogle(
  BuildContext context,
  bool local,
  SharedPreferences prefs,
) async {
  try {
    if (local) {
      final current = prefs.getString(localGoogleKey);
      final action = await showDialog<int>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Google en este móvil'),
          content: Text(
            [
              if (current != null) current,
              'Elige la cuenta que aparecerá primero al conectar calendarios en Agenda. Tú decides qué calendarios activar.',
              'Tu perfil sigue siendo local. Para sincronizar LifeQuest, elige Iniciar sesión o registrarme en Ajustes.',
            ].join('\n\n'),
          ),
          actions: [
            if (current != null)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 0),
                child: const Text('Desvincular'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 1),
              child: Text(current == null ? 'Elegir cuenta' : 'Cambiar cuenta'),
            ),
          ],
        ),
      );
      if (action == null) return null;
      if (action == 0) {
        if (!await prefs.remove(localGoogleKey)) throw StateError('storage');
        return 'Preferencia eliminada. Puedes gestionar los calendarios en Agenda.';
      }
      final account = await phone.invokeMethod<String>('chooseGoogle');
      if (account == null || account.isEmpty) return null;
      if (!await prefs.setString(localGoogleKey, account))
        throw StateError('storage');
      return 'Cuenta preferida guardada. Elige sus calendarios en Agenda.';
    }
    if (portableAuth) return 'Vincula Google desde Android o la web.';
    final u = FirebaseAuth.instance.currentUser!;
    if (googleLinked(false, prefs)) return 'Ya puedes entrar con Google.';
    if (kIsWeb) {
      await u.linkWithPopup(GoogleAuthProvider());
    } else {
      final credential = await googleCredential();
      if (credential == null || FirebaseAuth.instance.currentUser?.uid != u.uid)
        return null;
      await u.linkWithCredential(credential);
    }
    await u.reload();
    return 'Ya puedes entrar con Google en esta cuenta.';
  } on PlatformException catch (e) {
    if (local) return 'No se pudo seleccionar la cuenta de Google.';
    final issue = googleIssue(e);
    if (issue?.code == 'cancelled') return null;
    if (androidPhone && context.mounted && issue?.configuration == true) {
      await showGoogleDetails(context, issue);
      return null;
    }
    return issue?.message ?? 'No se pudo seleccionar la cuenta de Google.';
  } on FirebaseAuthException catch (e) {
    final issue = googleIssue(e);
    if (androidPhone && context.mounted && issue?.configuration == true) {
      await showGoogleDetails(context, issue);
      return null;
    }
    if (issue != null) return issue.message;
    return switch (e.code) {
      'credential-already-in-use' || 'email-already-in-use' =>
        'Esa cuenta de Google ya está asociada a otro perfil.',
      'requires-recent-login' =>
        'Vuelve a iniciar sesión para vincular Google.',
      'provider-already-linked' => 'Google ya está vinculado.',
      _ =>
        'No se pudo vincular Google. Revisa la conexión y la configuración del proveedor.',
    };
  } catch (_) {
    return 'No se pudo seleccionar la cuenta de Google.';
  }
}

Future<void> openPassword(BuildContext context, bool local) async {
  if (!local && LifeSession.current?.providers.contains('password') != true) {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const DeviceAccess()));
    return;
  }
  try {
    final locked = local && await phone.invokeMethod<bool>('hasLock') == true;
    if (!context.mounted) return;
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CredentialForm(local: local, email: false, locked: locked),
      ),
    );
    if (context.mounted && result != null)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result)));
  } catch (_) {
    if (context.mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo consultar la contraseña de apertura.'),
        ),
      );
  }
}

class SignedOut extends StatelessWidget {
  final VoidCallback enter;
  const SignedOut(this.enter, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Aura(
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Brand(),
                const SizedBox(height: 32),
                Text(
                  'Sesión cerrada',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Tus datos siguen guardados en este dispositivo.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: enter,
                  icon: const Icon(Icons.login),
                  label: const Text('Abrir perfil local'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
