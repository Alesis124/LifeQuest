import 'dart:async';

import 'onboarding.dart';
import 'session.dart';
import 'device_access.dart';
import 'api.dart';

import 'package:flutter_svg/flutter_svg.dart';

export 'ranking.dart' show SocialPage;

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'google_access.dart';
import 'phone.dart' show androidPhone;
import 'spark.dart';
import 'style.dart';

export 'api.dart';

const lifeQuestLogoSvg =
    '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><path d="M32 3L58 17V46L32 61L6 46V17Z" fill="#9580ed" fill-opacity="0.13333" stroke="#9580ed" stroke-width="2"/><path d="M35 10L17 35H31L28 54L48 26H34Z" fill="#9580ed"/></svg>''';

class AccountGate extends StatefulWidget {
  final Widget Function(LifeUser, Future<dynamic>) home;
  final VoidCallback? guest;
  final bool Function(String)? hasCache;
  const AccountGate({super.key, required this.home, this.guest, this.hasCache});
  @override
  State<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<AccountGate> {
  // A theme update must not re-subscribe, drop the profile and restart sync.
  late final Stream<LifeUser?> session = LifeSession.changes();
  String? _visibleUid;
  void _updateAccount(String? next) {
    final prior = _visibleUid;
    _visibleUid = next;
    if (prior == null || prior == next) return;
    // A revoked refresh token can end the session while a note, profile
    // or settings route is still covering the home screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _visibleUid != prior) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<LifeUser?>(
    stream: session,
    builder: (context, s) {
      if (s.connectionState == ConnectionState.waiting)
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      final u = s.data;
      _updateAccount(u?.uid);
      return u == null
          ? LoginPage(guest: widget.guest)
          : KeyedSubtree(
              key: ValueKey(u.uid),
              child: ProfileGate(
                user: u,
                home: widget.home,
                allowCached: widget.hasCache?.call(u.uid) ?? false,
              ),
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
  final LifeUser user;
  final Widget Function(LifeUser, Future<dynamic>) home;
  final bool allowCached;
  const ProfileGate({
    super.key,
    required this.user,
    required this.home,
    this.allowCached = false,
  });
  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  late Future<dynamic> profile;
  bool offline = false;
  late final bool quickStart = androidPhone && widget.allowCached;
  // Only for the UID restored by Firebase. Never retain the home view or
  // a route above it when access is explicitly denied or onboarding is needed.
  void _closeCachedRoutes() {
    if (!quickStart || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    });
  }

  Future<dynamic> _fetch() async {
    try {
      final result = await api('/profile', expectedUser: widget.user.uid);
      if (result is! Map || result['name'] is! String) {
        throw const FormatException('Perfil inválido');
      }
      if (provisionalName(result['name'])) _closeCachedRoutes();
      return result;
    } catch (e) {
      if (!isConnectionError(e)) _closeCachedRoutes();
      rethrow;
    }
  }

  @override
  void initState() {
    super.initState();
    profile = _fetch();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
    future: profile,
    builder: (context, s) {
      if (s.connectionState != ConnectionState.done) {
        if (quickStart && widget.allowCached)
          return widget.home(widget.user, profile);
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (s.hasError &&
          (offline || quickStart) &&
          widget.allowCached &&
          isConnectionError(s.error!))
        return widget.home(widget.user, profile);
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
                  if (widget.allowCached && isConnectionError(s.error!))
                    TextButton.icon(
                      icon: const Icon(Icons.cloud_off),
                      label: const Text('Abrir la copia de esta cuenta'),
                      onPressed: () => setState(() => offline = true),
                    ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => setState(() {
                      profile = _fetch();
                    }),
                    child: const Text('Reintentar'),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => LifeSession.signOut(),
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
            profile = _fetch();
          }),
        );
      return widget.home(widget.user, profile);
    },
  );
}

class WelcomeProfile extends StatefulWidget {
  final LifeUser user;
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
  // 0: nombre y usuario · 1: foto · 2: calendario.
  int step = 0;
  Timer? typing;
  bool? available;
  int asked = 0;
  bool edited = false;

  @override
  void initState() {
    super.initState();
    display = TextEditingController(text: widget.user.displayName ?? '');
    if (widget.user.providers.contains('google.com')) {
      username.text = suggestUsername(
        widget.user.displayName,
        widget.user.email,
      );
      _findFree(username.text);
    }
  }

  @override
  void dispose() {
    typing?.cancel();
    username.dispose();
    display.dispose();
    super.dispose();
  }

  /// `null` si no se pudo preguntar: se comprobará al guardar.
  Future<bool?> _isFree(String name) async {
    try {
      final answer = await api(
        '/username/${Uri.encodeComponent(name)}',
        expectedUser: widget.user.uid,
      );
      return answer['available'] as bool?;
    } catch (_) {
      return null;
    }
  }

  /// Si el sugerido está ocupado, prueba con un número detrás.
  Future<void> _findFree(String base) async {
    final turn = ++asked;
    for (var i = 1; i <= 6; i++) {
      final name = i == 1 ? base : '$base$i';
      final free = await _isFree(name);
      if (!mounted || turn != asked || edited || free == null) return;
      if (free) {
        setState(() {
          username.text = name;
          available = true;
        });
        return;
      }
    }
    setState(() => available = false);
  }

  void _typed(String value) {
    edited = true;
    typing?.cancel();
    final turn = ++asked;
    final name = value.trim().replaceFirst(RegExp(r'^@'), '');
    setState(() {
      available = null;
      error = null;
    });
    if (usernameError(name) != null) return;
    typing = Timer(const Duration(milliseconds: 500), () async {
      final free = await _isFree(name);
      if (mounted && turn == asked) setState(() => available = free);
    });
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
      await api(
        '/profile',
        method: 'PUT',
        body: {'name': name},
        expectedUser: widget.user.uid,
      );
      typing?.cancel();
      asked++;
      if (mounted) setState(() => step = 1);
    } catch (e) {
      debugPrint('LifeQuest onboarding failed at $stage: ${apiDiagnostic(e)}');
      if (mounted) setState(() => error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _names(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Vamos a configurar',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 12),
      const Text(
        'Elige cómo te encontrarán tus amigos.',
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 24),
      TextField(
        controller: display,
        enabled: !busy,
        maxLength: 64,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Tu nombre'),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: username,
        enabled: !busy,
        maxLength: 32,
        autocorrect: false,
        onChanged: _typed,
        decoration: InputDecoration(
          labelText: 'Nombre de usuario único',
          prefixText: '@',
          helperText: available == true
              ? 'Disponible'
              : 'Será visible en la clasificación.',
          errorText: available == false
              ? 'Ese nombre de usuario ya está ocupado.'
              : null,
        ),
      ),
      const SizedBox(height: 16),
      if (error != null) ...[
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 12),
      ],
      FilledButton(
        onPressed: busy || available == false ? null : save,
        child: const Text('Continuar'),
      ),
      const SizedBox(height: 12),
      TextButton(
        onPressed: busy ? null : () => LifeSession.signOut(),
        child: const Text('Cerrar sesión'),
      ),
      if (busy) const LinearProgressIndicator(),
    ],
  );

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
                  'Paso ${step + 1} de ${androidPhone ? 3 : 2}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 24),
                if (step == 0)
                  _names(context)
                else if (step == 1)
                  PhotoStep(
                    user: widget.user,
                    onNext: () => androidPhone
                        ? setState(() => step = 2)
                        : widget.onDone(),
                  )
                else
                  CalendarStep(uid: widget.user.uid, onDone: widget.onDone),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class LoginPage extends StatefulWidget {
  final VoidCallback? guest;
  const LoginPage({super.key, this.guest});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController(), password = TextEditingController();
  bool register = false, busy = false, hide = true;
  String error = '';
  GoogleIssue? issue;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> run(
    Future<void> Function() action, {
    bool withGoogle = false,
  }) async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      issue = null;
      error = '';
    });
    try {
      await action();
    } catch (e) {
      if (mounted)
        setState(() {
          issue = withGoogle ? googleIssue(e) : null;
          error = issue?.message ?? loginError(e);
        });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> google() async {
    if (kIsWeb) {
      await FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider());
    } else if (androidPhone) {
      final credential = await googleCredential();
      if (credential == null || !mounted) return;
      await FirebaseAuth.instance.signInWithCredential(credential);
    } else {
      throw Exception(
        'Usa correo o la versión web para Google en este escritorio.',
      );
    }
  }

  Future<void> submit({bool reset = false}) async {
    issue = null;
    final address = email.text.trim(), secret = password.text;
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(address)) {
      setState(() => error = 'Escribe un correo electrónico válido.');
      return;
    }
    if (!reset && (secret.isEmpty || register && secret.length < 6)) {
      setState(
        () => error = register
            ? 'Usa al menos 6 caracteres.'
            : 'Escribe tu contraseña.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    await run(() async {
      if (portableAuth) {
        if (reset) {
          await LifeSession.desktop.send('PASSWORD_RESET', {'email': address});
          if (mounted)
            setState(
              () => error =
                  'Si hay una cuenta disponible, recibirás un enlace de recuperación.',
            );
        } else {
          await LifeSession.desktop.login(address, secret, register: register);
        }
        return;
      }
      final auth = FirebaseAuth.instance;
      if (reset) {
        await auth.sendPasswordResetEmail(email: address);
        if (mounted)
          setState(
            () => error =
                'Si hay una cuenta disponible, recibirás un enlace de recuperación.',
          );
      } else if (register) {
        final result = await auth.createUserWithEmailAndPassword(
          email: address,
          password: secret,
        );
        try {
          await result.user?.sendEmailVerification();
        } on FirebaseAuthException {
          /* The account already exists; verification can be requested again in Settings. */
        }
      } else {
        await auth.signInWithEmailAndPassword(email: address, password: secret);
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Aura(
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 414),
              child: QuestEntrance(
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          SvgPicture.string(
                            lifeQuestLogoSvg,
                            width: 34,
                            height: 34,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'LifeQuest',
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -.8,
                                      ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 26),
                      QuestEntrance(
                        key: ValueKey(('access-title', register)),
                        child: Text(
                          register ? 'Crea tu cuenta' : 'Inicia sesión',
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -1,
                              ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tus tareas y tu progreso en todos tus dispositivos.',
                        style: TextStyle(
                          color: context.lq.subtle,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        key: const ValueKey('login-email'),
                        controller: email,
                        enabled: !busy,
                        autocorrect: false,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.alternate_email_rounded),
                          labelText: 'Correo electrónico',
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        key: const ValueKey('login-password'),
                        controller: password,
                        enabled: !busy,
                        obscureText: hide,
                        autocorrect: false,
                        enableSuggestions: false,
                        onSubmitted: (_) {
                          if (!busy) submit();
                        },
                        autofillHints: [
                          register
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ],
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          labelText: 'Contraseña',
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
                      if (!register)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: busy ? null : () => submit(reset: true),
                            child: const Text('Recuperar contraseña'),
                          ),
                        ),
                      if (register) const SizedBox(height: 16),
                      AnimatedSize(
                        alignment: Alignment.topCenter,
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        child: error.isEmpty
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    error,
                                    style: TextStyle(color: context.lq.lilac),
                                  ),
                                ),
                              ),
                      ),
                      FilledButton(
                        onPressed: busy ? null : () => submit(),
                        child: Text(
                          register ? 'Crear cuenta' : 'Iniciar sesión',
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (portableAuth)
                        OutlinedButton.icon(
                          onPressed: busy
                              ? null
                              : () => showAccessHelp(context),
                          icon: const Icon(Icons.devices_rounded),
                          label: const Text('Ya entro con Google'),
                        )
                      else
                        OutlinedButton.icon(
                          onPressed: busy
                              ? null
                              : () => run(google, withGoogle: true),
                          icon: const Icon(Icons.account_circle_outlined),
                          label: const Text('Continuar con Google'),
                        ),
                      if (androidPhone && issue?.configuration == true)
                        TextButton.icon(
                          onPressed: busy
                              ? null
                              : () => showGoogleDetails(context, issue),
                          icon: const Icon(Icons.info_outline_rounded),
                          label: const Text('Ver detalles de Google'),
                        ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                register = !register;
                                issue = null;
                                error = '';
                                hide = true;
                                password.clear();
                              }),
                        child: Text(
                          register ? 'Ya tengo cuenta' : 'Crear una cuenta',
                        ),
                      ),
                      if (busy) const LinearProgressIndicator(),
                      if (widget.guest != null) ...[
                        const Divider(height: 24),
                        TextButton.icon(
                          icon: const Icon(Icons.phone_android_rounded),
                          onPressed: busy ? null : widget.guest,
                          label: const Text('Usar solo este dispositivo'),
                        ),
                        Text(
                          'El perfil local se guarda en este dispositivo y se mantiene separado de tu cuenta.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: context.lq.subtle,
                          ),
                        ),
                      ],
                      if (androidPhone && issue?.configuration != true)
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => showGoogleDetails(
                                  context,
                                  issue?.code == 'cancelled' ? null : issue,
                                ),
                          child: Text(
                            '¿Problemas con Google?',
                            style: TextStyle(
                              color: context.lq.subtle,
                              fontSize: 13,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

String loginError(Object e) {
  if (e is FirebaseAuthException)
    return switch (e.code) {
      'email-already-in-use' =>
        'Este correo ya tiene una cuenta. Inicia sesión o recupera tu contraseña.',
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' ||
      'invalid-login-credentials' => 'Revisa el correo y la contraseña.',
      'invalid-email' => 'Revisa el formato del correo.',
      'weak-password' => 'Elige una contraseña más segura.',
      'too-many-requests' =>
        'Hay demasiados intentos. Espera un poco y vuelve a probar.',
      'user-disabled' => 'Esta cuenta está desactivada.',
      'network-request-failed' =>
        'Comprueba tu conexión y vuelve a intentarlo.',
      'operation-not-allowed' =>
        'Ese método de acceso no está habilitado en Firebase.',
      'app-not-authorized' =>
        'El proyecto de Firebase no permite este cliente. Revisa la clave pública de autenticación.',
      'multi-factor-auth-required' =>
        'Esta cuenta requiere un segundo factor. Entra desde un cliente compatible.',
      'account-exists-with-different-credential' =>
        'Usa tu método habitual y vincula Google en Ajustes.',
      _ => 'No se pudo acceder a tu cuenta (${e.code}).',
    };
  if (e is PlatformException)
    return googleIssue(e)?.message ??
        'No se pudo completar el acceso. Vuelve a intentarlo.';
  return apiErrorMessage(e);
}
