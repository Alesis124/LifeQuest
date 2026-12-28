import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart';
import 'google_access.dart';
import 'lifequest_firebase.dart';
import 'i18n.dart';

/// Android and the web keep their existing FlutterFire sessions.
/// Desktop and Apple use the same project's public Auth REST API, never a
/// service account and never the Android app ID as a desktop app ID.
bool get portableAuth =>
    !kIsWeb && defaultTargetPlatform != TargetPlatform.android;

class LifeUser {
  LifeUser.sdk(User user)
    : uid = user.uid,
      email = user.email,
      _name = user.displayName,
      providers = user.providerData.map((p) => p.providerId).toSet(),
      _sdk = user,
      _client = null;
  LifeUser.portable(
    this.uid,
    this.email,
    this._name,
    this.providers,
    PortableSession client,
  ) : _client = client,
      _sdk = null;

  final String uid;
  final String? email;
  final Set<String> providers;
  final User? _sdk;
  final PortableSession? _client;
  String? _name;
  String? get displayName => _sdk?.displayName ?? _name;

  /// Foto de la cuenta de Google, si la hay.
  String? get photo => _sdk?.photoURL;
  Future<String?> token({bool force = false}) async {
    if (_client != null) return _client.token(this, force: force);
    return _sdk!.getIdToken(force);
  }

  Future<void> updateDisplayName(String? name) async {
    if (_client == null) {
      await _sdk!.updateDisplayName(name);
    } else {
      await _client.update(
        this,
        name == null
            ? {
                'deleteAttribute': ['DISPLAY_NAME'],
              }
            : {'displayName': name},
      );
      _name = name;
      await _client.store(this);
    }
  }

  /// Vuelve a comprobar quién eres antes de algo que no tiene vuelta atrás.
  /// Sin contraseña se usa Google. Devuelve false si se cierra su ventana.
  Future<bool> confirmIdentity({String? password}) async {
    if (_client != null) {
      await _client.reauthenticate(this, password ?? '');
      return true;
    }
    if (password != null) {
      await _sdk!.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email!, password: password),
      );
    } else if (kIsWeb) {
      await _sdk!.reauthenticateWithPopup(GoogleAuthProvider());
    } else {
      // Sin esto Android repite la última cuenta sin preguntar.
      try {
        await googleClient().signOut();
      } catch (_) {}
      final credential = await googleCredential();
      if (credential == null) return false;
      await _sdk!.reauthenticateWithCredential(credential);
    }
    await _sdk.getIdToken(true);
    return true;
  }

  /// Quita el acceso de esta cuenta. Hace falta haber confirmado la identidad.
  Future<void> deleteSignIn() async {
    if (_client != null) {
      await _client.deleteAccount(this);
    } else {
      await _sdk!.delete();
    }
  }

  Future<void> changePasswordOrEmail(
    String password,
    String next, {
    required bool emailChange,
  }) async {
    if (_client != null) {
      await _client.reauthenticate(this, password);
      if (emailChange) {
        await _client.send('VERIFY_AND_CHANGE_EMAIL', {
          'idToken': await token(),
          'newEmail': next,
        });
      } else {
        await _client.update(this, {'password': next});
      }
      return;
    }
    await _sdk!.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email!, password: password),
    );
    if (emailChange) {
      await _sdk.verifyBeforeUpdateEmail(next);
    } else {
      await _sdk.updatePassword(next);
    }
  }
}

class LifeSession {
  static PortableSession desktop = PortableSession();
  static LifeUser? get current {
    if (portableAuth) return desktop.current;
    final u = FirebaseAuth.instance.currentUser;
    return u == null ? null : LifeUser.sdk(u);
  }

  static Stream<LifeUser?> changes() => portableAuth
      ? desktop.changes()
      : FirebaseAuth.instance.authStateChanges().map(
          (u) => u == null ? null : LifeUser.sdk(u),
        );
  static Future<void> signOut() =>
      portableAuth ? desktop.signOut() : FirebaseAuth.instance.signOut();
}

abstract interface class SessionStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

class SystemSessionStore implements SessionStore {
  static const _vault = FlutterSecureStorage();
  String get key => 'lifequest.auth.1.${DefaultFirebaseOptions.web.projectId}';
  // This flag never contains credentials. Disable recovery before clearing
  // a session, even if the OS vault becomes unavailable on logout.
  @override
  Future<String?> read() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('persist-$key') != true) return null;
    return _vault.read(key: key);
  }

  @override
  Future<void> write(String value) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool('persist-$key', false))
      throw StateError('storage');
    await _vault.write(key: key, value: value);
    if (await _vault.read(key: key) != value) throw StateError('vault');
    if (!await prefs.setBool('persist-$key', true)) throw StateError('storage');
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool('persist-$key', false)) {
      await _vault.delete(key: key);
      return;
    }
    try {
      await _vault.delete(key: key);
    } catch (_) {
      /* Recovery is disabled. */
    }
  }
}

FirebaseAuthException _failure(String code) =>
    FirebaseAuthException(code: code);

class PortableSession {
  PortableSession({SessionStore? vault})
    : _vault = vault ?? SystemSessionStore();
  final SessionStore _vault;
  final _events = StreamController<LifeUser?>.broadcast();
  LifeUser? current;
  bool persistent = false;
  String? _idToken, _refreshToken;
  DateTime _expires = DateTime.fromMillisecondsSinceEpoch(0);
  Future<String>? _renewing;
  Future<void> _writes = Future.value();
  int _epoch = 0;
  static const _customKey = String.fromEnvironment('LIFEQUEST_AUTH_API_KEY');
  String get _key =>
      _customKey.isEmpty ? DefaultFirebaseOptions.web.apiKey : _customKey;

  Stream<LifeUser?> changes() => Stream.multi((sink) {
    final sub = _events.stream.listen(sink.add);
    sink.add(current);
    sink.onCancel = sub.cancel;
  });

  Future<void> _serialize(Future<void> Function() task) {
    final run = _writes.then((_) => task());
    _writes = run.catchError((Object _) {});
    return run;
  }

  /// Restore the identity only. Before any server access the refresh token
  /// is exchanged with Firebase and the returned user ID must match.
  Future<void> restore() async {
    if (current != null) return;
    final step = _epoch;
    try {
      final raw = await _vault.read();
      if (raw == null || step != _epoch) return;
      final data = jsonDecode(raw) as Map;
      final user = LifeUser.portable(
        data['uid'] as String,
        data['email'] as String?,
        data['name'] as String?,
        (data['providers'] as List).cast<String>().toSet(),
        this,
      );
      final refresh = data['refresh'] as String;
      if (refresh.isEmpty || user.uid.isEmpty) return;
      current = user;
      _refreshToken = refresh;
      persistent = true;
    } catch (_) {
      persistent = false;
    }
  }

  Future<void> store(LifeUser user) => _serialize(() async {
    if (current != user) return;
    try {
      await _vault.write(
        jsonEncode({
          'uid': user.uid,
          'email': user.email,
          'name': user.displayName,
          'providers': user.providers.toList(),
          'refresh': _refreshToken,
        }),
      );
      if (current == user) persistent = true;
    } catch (_) {
      if (current == user) persistent = false;
      try {
        await _vault.clear();
      } catch (_) {}
    }
  });

  void _check(LifeUser user) {
    if (current != user) throw _failure('user-token-expired');
  }

  Future<void> signOut() async {
    _epoch++;
    current = null;
    _refreshToken = null;
    _idToken = null;
    _renewing = null;
    persistent = false;
    _events.add(null);
    await _serialize(_vault.clear);
  }

  // Never put credentials in the URL or in diagnostics. The public Firebase
  // client key selects the project. Refuse all redirects for these requests.
  Future<Map<String, dynamic>> _call(
    String op,
    Map<String, dynamic> data,
  ) async {
    final refresh = op == 'refresh';
    final uri = Uri.https(
      refresh ? 'securetoken.googleapis.com' : 'identitytoolkit.googleapis.com',
      refresh ? '/v1/token' : '/v1/accounts:$op',
      {'key': _key},
    );
    final req = http.Request('POST', uri)..followRedirects = false;
    req.headers['X-Firebase-Locale'] = appLanguage;
    if (refresh) {
      req.bodyFields = data.cast<String, String>();
    } else {
      req.headers['Content-Type'] = 'application/json';
      req.bodyBytes = utf8.encode(jsonEncode(data));
    }
    try {
      const timeout = Duration(seconds: 15);
      final response = await http.Response.fromStream(
        await req.send().timeout(timeout),
      ).timeout(timeout);
      if (response.statusCode >= 500) throw _failure('network-request-failed');
      if (response.statusCode == 429) throw _failure('too-many-requests');
      final parsed = jsonDecode(utf8.decode(response.bodyBytes));
      if (parsed is! Map<String, dynamic>) throw _failure('invalid-response');
      if (response.statusCode != 200 || parsed['error'] != null) {
        final err = parsed['error'];
        final message = (err is Map ? err['message'] : err)?.toString() ?? '';
        final code = message.split(RegExp(r'[:\s]')).first;
        throw _failure(switch (code) {
          'INVALID_PASSWORD' ||
          'INVALID_LOGIN_CREDENTIALS' ||
          'EMAIL_NOT_FOUND' => 'invalid-credential',
          'EMAIL_EXISTS' => 'email-already-in-use',
          'INVALID_EMAIL' => 'invalid-email',
          'WEAK_PASSWORD' ||
          'PASSWORD_DOES_NOT_MEET_REQUIREMENTS' => 'weak-password',
          'USER_DISABLED' => 'user-disabled',
          'USER_NOT_FOUND' ||
          'INVALID_REFRESH_TOKEN' ||
          'TOKEN_EXPIRED' ||
          'INVALID_GRANT' ||
          'INVALID_ID_TOKEN' ||
          'CREDENTIAL_TOO_OLD_LOGIN_AGAIN' => 'user-token-expired',
          'OPERATION_NOT_ALLOWED' ||
          'PASSWORD_LOGIN_DISABLED' => 'operation-not-allowed',
          'TOO_MANY_ATTEMPTS_TRY_LATER' ||
          'QUOTA_EXCEEDED' => 'too-many-requests',
          _ =>
            response.statusCode == 403 || code == 'API_KEY_INVALID'
                ? 'app-not-authorized'
                : 'request-failed',
        });
      }
      if (parsed.containsKey('mfaPendingCredential'))
        throw _failure('multi-factor-auth-required');
      return parsed;
    } on FirebaseAuthException {
      rethrow;
    } on FormatException {
      throw _failure('invalid-response');
    } catch (_) {
      throw _failure('network-request-failed');
    }
  }

  void _accept(Map data, String uid) {
    final id = data['idToken'] ?? data['id_token'];
    final rt = data['refreshToken'] ?? data['refresh_token'];
    final expires = int.tryParse('${data['expiresIn'] ?? data['expires_in']}');
    if ((data['localId'] ?? data['user_id']) != uid ||
        uid.isEmpty ||
        id is! String ||
        id.isEmpty ||
        rt is! String ||
        rt.isEmpty ||
        expires == null ||
        expires <= 0) {
      throw _failure('invalid-response');
    }
    _idToken = id;
    _refreshToken = rt;
    _expires = DateTime.now().add(Duration(seconds: expires));
  }

  Future<void> login(
    String email,
    String password, {
    bool register = false,
  }) async {
    if (current != null) throw _failure('session-changed');
    final step = ++_epoch;
    final data = await _call(register ? 'signUp' : 'signInWithPassword', {
      'email': email,
      'password': password,
      'returnSecureToken': true,
    });
    final uid = data['localId'];
    if (uid is! String || uid.isEmpty) throw _failure('invalid-response');
    if (step != _epoch) throw _failure('session-changed');
    final user = LifeUser.portable(
      uid,
      data['email'] ?? email,
      data['displayName'],
      {'password'},
      this,
    );
    _accept(data, uid);
    current = user;
    await store(user);
    _check(user);
    _events.add(user);
    if (register) {
      try {
        await send('VERIFY_EMAIL', {'idToken': data['idToken']});
      } on FirebaseAuthException {
        // Account creation succeeded even when the verification mail was throttled.
      }
    }
  }

  Future<void> send(String requestType, Map<String, dynamic> values) async {
    await _call('sendOobCode', {'requestType': requestType, ...values});
  }

  Future<String> token(LifeUser user, {bool force = false}) async {
    _check(user);
    if (!force &&
        _idToken != null &&
        DateTime.now().add(const Duration(minutes: 2)).isBefore(_expires))
      return _idToken!;
    final active = _renewing;
    if (active != null) return active;
    final renewal = _refresh(user);
    _renewing = renewal;
    try {
      return await renewal;
    } finally {
      if (identical(_renewing, renewal)) _renewing = null;
    }
  }

  Future<String> _refresh(LifeUser user) async {
    final prior = _refreshToken;
    try {
      final data = await _call('refresh', {
        'grant_type': 'refresh_token',
        'refresh_token': prior,
      });
      _check(user);
      if (_refreshToken != prior && _idToken != null) return _idToken!;
      if (data['user_id'] != user.uid) throw _failure('user-token-expired');
      _accept(data, user.uid);
      if (_refreshToken != prior) await store(user);
      _check(user);
      return _idToken!;
    } on FirebaseAuthException catch (e) {
      if (user == current &&
          _refreshToken == prior &&
          (e.code == 'user-disabled' || e.code == 'user-token-expired')) {
        await signOut();
      }
      rethrow;
    }
  }

  Future<void> reauthenticate(LifeUser user, String password) async {
    _check(user);
    final data = await _call('signInWithPassword', {
      'email': user.email,
      'password': password,
      'returnSecureToken': true,
    });
    _check(user);
    _accept(data, user.uid);
    await store(user);
    _check(user);
  }

  Future<void> deleteAccount(LifeUser user) async {
    _check(user);
    await _call('delete', {'idToken': await token(user)});
  }

  Future<void> update(LifeUser user, Map<String, dynamic> fields) async {
    _check(user);
    final data = await _call('update', {
      'idToken': await token(user),
      'returnSecureToken': true,
      ...fields,
    });
    _check(user);
    if (data['localId'] != user.uid) throw _failure('session-changed');
    if (data['idToken'] != null) {
      _accept(data, user.uid);
      await store(user);
    }
  }
}
