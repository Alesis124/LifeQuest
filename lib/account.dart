import 'api.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'avatar.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

export 'api.dart';

const lifeQuestLogoSvg =
    '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><path d="M32 3L58 17V46L32 61L6 46V17Z" fill="#9580ed" fill-opacity="0.13333" stroke="#9580ed" stroke-width="2"/><path d="M35 10L17 35H31L28 54L48 26H34Z" fill="#9580ed"/></svg>''';

class AccountGate extends StatelessWidget {
  final Widget Function(User) home;
  const AccountGate({super.key, required this.home});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    builder: (context, s) {
      if (s.connectionState == ConnectionState.waiting)
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      final u = s.data;
      return u == null
          ? const LoginPage()
          : KeyedSubtree(
              key: ValueKey(u.uid),
              child: ProfileGate(user: u, home: home),
            );
    },
  );
}

// A server-backed gate: existing provisional accounts use the same flow.
bool provisionalName(String name) =>
    RegExp(r'^user_[a-f0-9]{12}$', caseSensitive: false).hasMatch(name);
String? usernameError(String name) {
  if (!RegExp(r'^[A-Za-z0-9_]{3,32}$').hasMatch(name))
    return 'Usa entre 3 y 32 letras sin tildes, números o guiones bajos.';
  if (provisionalName(name))
    return 'Elige un nombre distinto del identificador provisional.';
  return null;
}

class ProfileGate extends StatefulWidget {
  final User user;
  final Widget Function(User) home;
  const ProfileGate({super.key, required this.user, required this.home});
  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  late Future<dynamic> profile;
  @override
  void initState() {
    super.initState();
    profile = api('/profile');
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
    future: profile,
    builder: (context, s) {
      if (s.connectionState != ConnectionState.done)
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      if (s.hasError)
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off, size: 48),
                  const SizedBox(height: 16),
                  Text(apiErrorMessage(s.error!), textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => setState(() {
                      profile = api('/profile');
                    }),
                    child: const Text('Reintentar'),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => FirebaseAuth.instance.signOut(),
                    child: const Text('Cerrar sesión'),
                  ),
                ],
              ),
            ),
          ),
        );
      final name = (s.data as Map)['name'] as String;
      if (provisionalName(name))
        return WelcomeProfile(
          user: widget.user,
          onDone: () => setState(() {
            profile = api('/profile');
          }),
        );
      return widget.home(widget.user);
    },
  );
}

class WelcomeProfile extends StatefulWidget {
  final User user;
  final VoidCallback onDone;
  const WelcomeProfile({super.key, required this.user, required this.onDone});
  @override
  State<WelcomeProfile> createState() => _WelcomeProfileState();
}

class _WelcomeProfileState extends State<WelcomeProfile> {
  final username = TextEditingController();
  late final TextEditingController display;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    display = TextEditingController(text: widget.user.displayName ?? '');
  }

  @override
  void dispose() {
    username.dispose();
    display.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final name = username.text.trim().replaceFirst(RegExp(r'^@'), '');
    final problem = usernameError(name);
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    var stage = 'Firebase display name';
    try {
      if (display.text.trim().isNotEmpty &&
          display.text.trim() != widget.user.displayName) {
        await widget.user.updateDisplayName(display.text.trim());
      }
      stage = 'PUT /profile';
      await api('/profile', method: 'PUT', body: {'name': name});
      if (mounted) widget.onDone();
    } catch (e) {
      debugPrint('LifeQuest onboarding failed at $stage: ${apiDiagnostic(e)}');
      if (mounted) setState(() => error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: SvgPicture.string(
                    lifeQuestLogoSvg,
                    width: 64,
                    height: 64,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'lifequest.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 32),
                Text(
                  'Comienza tu aventura',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Elige cómo te encontrarán tus amigos.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                const ProfilePhoto(editable: true),
                const SizedBox(height: 24),
                TextField(
                  controller: display,
                  enabled: !busy,
                  maxLength: 64,
                  decoration: const InputDecoration(
                    labelText: 'Nombre de tu cuenta (opcional)',
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: username,
                  enabled: !busy,
                  maxLength: 32,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Nombre de usuario único',
                    prefixText: '@',
                    helperText: 'Será visible en la clasificación.',
                  ),
                ),
                const SizedBox(height: 16),
                if (error != null) ...[
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                FilledButton(
                  onPressed: busy ? null : save,
                  child: const Text('Comenzar mi aventura'),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: busy
                      ? null
                      : () => FirebaseAuth.instance.signOut(),
                  child: const Text('Cerrar sesión'),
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

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController(), password = TextEditingController();
  bool register = false, busy = false;
  String error = '';
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> google() async {
    if (kIsWeb) {
      await FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider());
    } else if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      final account = await GoogleSignIn().signIn();
      if (account == null) return;
      final a = await account.authentication;
      await FirebaseAuth.instance.signInWithCredential(
        GoogleAuthProvider.credential(
          accessToken: a.accessToken,
          idToken: a.idToken,
        ),
      );
    } else {
      throw Exception(
        'Usa correo o la versión web para Google en este escritorio.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: SvgPicture.string(
                  lifeQuestLogoSvg,
                  width: 64,
                  height: 64,
                ),
              ),
              Text(
                'lifequest.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.displaySmall,
              ),
              const SizedBox(height: 32),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Correo electrónico',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Contraseña'),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: busy
                    ? null
                    : () => run(() async {
                        if (register) {
                          final r = await FirebaseAuth.instance
                              .createUserWithEmailAndPassword(
                                email: email.text.trim(),
                                password: password.text,
                              );
                          await r.user?.sendEmailVerification();
                        } else {
                          await FirebaseAuth.instance
                              .signInWithEmailAndPassword(
                                email: email.text.trim(),
                                password: password.text,
                              );
                        }
                      }),
                child: Text(register ? 'Crear cuenta' : 'Iniciar sesión'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: busy ? null : () => run(google),
                child: const Text('Continuar con Google'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() => register = !register),
                child: Text(register ? 'Ya tengo cuenta' : 'Crear una cuenta'),
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () => run(() async {
                        await FirebaseAuth.instance.sendPasswordResetEmail(
                          email: email.text.trim(),
                        );
                        if (mounted)
                          setState(
                            () => error = 'Correo de recuperación solicitado.',
                          );
                      }),
                child: const Text('Recuperar contraseña'),
              ),
              if (busy) const LinearProgressIndicator(),
              if (error.isNotEmpty) Text(error),
            ],
          ),
        ),
      ),
    ),
  );
}

class SocialPage extends StatefulWidget {
  final Future<void> Function() sync;
  const SocialPage({super.key, required this.sync});
  @override
  State<SocialPage> createState() => _SocialPageState();
}

class _SocialPageState extends State<SocialPage> {
  final name = TextEditingController();
  String period = 'day', error = '';
  Map<String, dynamic>? profile;
  List friends = [], ranking = [];
  bool busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> load([Future<void> Function()? action]) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (action != null) await action();
      await widget.sync();
      final p = await api('/profile');
      final f = await api('/friends');
      final r = await api('/ranking?period=$period');
      if (mounted)
        setState(() {
          profile = Map<String, dynamic>.from(p);
          friends = f;
          ranking = r;
          error = '';
        });
    } catch (e) {
      if (mounted) setState(() => error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> rename() async {
    final controller = TextEditingController(
      text: profile?['name'] as String? ?? '',
    );
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cambiar mi usuario'),
        content: TextField(
          controller: controller,
          maxLength: 32,
          decoration: const InputDecoration(labelText: 'Nombre de usuario'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    // Wait for the dialog's exit animation before releasing its controller.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    controller.dispose();
    if (value == null || !mounted) return;
    final problem = usernameError(value);
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    await load(() async {
      await api('/profile', method: 'PUT', body: {'name': value});
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              'Clasificación',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          IconButton(
            onPressed: busy ? null : () => load(),
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar',
          ),
        ],
      ),
      const SizedBox(height: 16),
      if (profile != null) ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Mi perfil de amistad',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Text('@${profile!['name']}'),
                const SizedBox(height: 8),
                SelectableText('Código: ${profile!['code']}'),
                const SizedBox(height: 16),
                Center(
                  child: QrImageView(
                    data: profile!['code'] as String,
                    size: 142,
                    backgroundColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => Clipboard.setData(
                        ClipboardData(text: profile!['code'] as String),
                      ),
                      icon: const Icon(Icons.copy),
                      label: const Text('Copiar código'),
                    ),
                    TextButton(
                      onPressed: busy ? null : rename,
                      child: const Text('Cambiar mi usuario'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
      ],
      Text('Añadir amigos', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 12),
      TextField(
        controller: name,
        decoration: const InputDecoration(
          labelText: 'Usuario o código de amistad',
        ),
      ),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: busy
              ? null
              : () => load(() async {
                  await api(
                    '/friends/request',
                    method: 'POST',
                    body: {
                      'name': name.text.trim().replaceFirst(RegExp(r'^@'), ''),
                    },
                  );
                  if (mounted) name.clear();
                }),
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('Agregar amigo'),
        ),
      ),
      const SizedBox(height: 16),
      if (busy) const LinearProgressIndicator(),
      if (error.isNotEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(error, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: busy ? null : () => load(),
                  child: const Text('Actualizar'),
                ),
              ],
            ),
          ),
        ),
      for (final f in friends)
        ListTile(
          title: Text(f['name']),
          subtitle: Text(
            f['accepted'] == 1
                ? 'Amigo'
                : f['outgoing'] == 1
                ? 'Solicitud enviada'
                : 'Solicitud recibida',
          ),
          trailing: Wrap(
            spacing: 8,
            children: [
              if (f['accepted'] == 0 && f['outgoing'] == 0)
                IconButton(
                  icon: const Icon(Icons.check),
                  onPressed: () => load(() async {
                    await api(
                      '/friends/accept',
                      method: 'POST',
                      body: {'name': f['name']},
                    );
                  }),
                ),
              IconButton(
                icon: const Icon(Icons.person_remove),
                onPressed: () => load(() async {
                  await api(
                    '/friends/remove',
                    method: 'POST',
                    body: {'name': f['name']},
                  );
                }),
              ),
            ],
          ),
        ),
      SwitchListTile(
        title: const Text('Compartir mis estadísticas con amigos'),
        value: profile?['visible'] == 1,
        onChanged: busy || profile == null
            ? null
            : (v) => load(() async {
                await api('/visibility', method: 'PUT', body: {'visible': v});
              }),
      ),
      const SizedBox(height: 24),
      Text('Ranking', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final p in {
            'day': 'Hoy',
            'week': 'Semana',
            'month': 'Mes',
            'season': 'Temporada',
          }.entries)
            ChoiceChip(
              label: Text(p.value),
              selected: period == p.key,
              onSelected: busy
                  ? null
                  : (_) {
                      setState(() => period = p.key);
                      load();
                    },
            ),
        ],
      ),
      const SizedBox(height: 12),
      for (var i = 0; i < ranking.length; i++)
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            leading: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${i + 1}'),
                const SizedBox(width: 8),
                ProfilePhoto(
                  key: ValueKey(ranking[i]['name']),
                  name: ranking[i]['name'] as String,
                  radius: 18,
                ),
              ],
            ),
            title: Text(ranking[i]['name']),
            subtitle: Text(
              'Nivel ${ranking[i]['level']} · Temporada ${ranking[i]['season_level']}',
            ),
            trailing: Text('${ranking[i]['xp']} XP'),
          ),
        ),
    ],
  );
}
