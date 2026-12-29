import 'session.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'i18n.dart';

const apiBase = String.fromEnvironment(
  'API_URL',
  defaultValue: 'https://lifequest.alesis.es',
);
Future<dynamic> api(
  String path, {
  String method = 'GET',
  Object? body,
  String? expectedUser,
}) async {
  final user = LifeSession.current;
  if (user == null || expectedUser != null && expectedUser != user.uid) {
    throw Exception(tr('Inicia sesión', 'Sign in'));
  }
  Future<http.Response> request(bool force) async {
    final token = await user.token(force: force);
    if (token == null ||
        token.isEmpty ||
        LifeSession.current?.uid != user.uid) {
      throw Exception(tr('La sesión ha cambiado', 'The session has changed'));
    }
    final target = Uri.parse('$apiBase$path');
    if (!target.isScheme('https') &&
        !(kDebugMode &&
            target.isScheme('http') &&
            const {'127.0.0.1', 'localhost', '::1'}.contains(target.host))) {
      throw StateError(
        tr(
          'LifeQuest requiere una conexión HTTPS',
          'LifeQuest requires an HTTPS connection',
        ),
      );
    }
    final req = http.Request(method, target)..followRedirects = false;
    req.headers.addAll({
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    });
    if (body != null) req.bodyBytes = utf8.encode(jsonEncode(body));
    const timeout = Duration(seconds: 15);
    final res = await http.Response.fromStream(
      await req.send().timeout(timeout),
    ).timeout(timeout);
    if (LifeSession.current?.uid != user.uid)
      throw Exception(tr('La sesión ha cambiado', 'The session has changed'));
    return res;
  }

  var res = await request(false);
  // A 401 from the authentication dependency occurs before a state write.
  // Never replay requests on network errors, conflicts or other statuses.
  if (res.statusCode == 401) res = await request(true);
  debugPrint(
    'LifeQuest API $method ${Uri.parse(path).path}: HTTP ${res.statusCode}',
  );
  if (LifeSession.current?.uid != user.uid)
    throw Exception(tr('La sesión ha cambiado', 'The session has changed'));
  if (res.statusCode >= 300)
    throw Exception('Servidor ${res.statusCode}: ${res.body}');
  return jsonDecode(utf8.decode(res.bodyBytes));
}

String apiDiagnostic(Object e) {
  if (e is FirebaseAuthException) return 'Firebase ${e.code}';
  final status = RegExp(
    r'Servidor (\d{3}):',
  ).firstMatch(e.toString())?.group(1);
  return status == null ? e.runtimeType.toString() : 'HTTP $status';
}

bool isConnectionError(Object e) =>
    (e is FirebaseAuthException && e.code == 'network-request-failed') ||
    [
      'Failed to fetch',
      'ClientException',
      'SocketException',
      'TimeoutException',
      'Servidor 502',
      'Servidor 503',
      'Servidor 504',
    ].any(e.toString().contains);
String apiErrorMessage(Object e) {
  if (isConnectionError(e))
    return tr(
      'Sin conexión con LifeQuest. Se conservan tus cambios en este dispositivo.',
      'No connection to LifeQuest. Your changes are kept on this device.',
    );
  if (e.toString().contains('Servidor 413'))
    return tr(
      'La copia supera el límite de 2 MB. Conserva una copia antes de reducirla.',
      'The backup is over the 2 MB limit. Keep a copy before reducing it.',
    );
  if (e is FirebaseAuthException)
    return tr(
      'Firebase: ${e.code}. Vuelve a iniciar sesión si es necesario.',
      'Firebase: ${e.code}. Sign in again if needed.',
    );
  final text = e.toString();
  if (text.contains('Failed to fetch') ||
      text.contains('ClientException') ||
      text.contains('SocketException') ||
      text.contains('TimeoutException'))
    return tr(
      'Servidor no disponible. Comprueba tu conexión e inténtalo de nuevo.',
      'Server unavailable. Check your connection and try again.',
    );
  if (text.contains('Servidor 429'))
    return tr(
      'Demasiados intentos seguidos. Espera un momento y vuelve a probar.',
      'Too many attempts in a row. Wait a moment and try again.',
    );
  if (text.contains('Servidor 401') || text.contains('Servidor 403'))
    return tr(
      'No tienes autorización para esta operación. Comprueba tu sesión.',
      'You are not authorized for this operation. Check your session.',
    );
  if (text.contains('Name taken'))
    return tr(
      'Ese nombre de usuario ya está ocupado.',
      'That username is already taken.',
    );
  if (text.contains('Invalid username'))
    return tr(
      'El nombre de usuario no es válido.',
      'The username is not valid.',
    );
  if (text.contains('Servidor 409'))
    return tr(
      'Hay cambios pendientes o un conflicto. Vuelve a sincronizar.',
      'There are pending changes or a conflict. Sync again.',
    );
  final status = RegExp(r'Servidor (\d{3}):').firstMatch(text)?.group(1);
  if (status != null)
    return tr(
      'El servidor devolvió HTTP $status. Inténtalo de nuevo.',
      'The server returned HTTP $status. Try again.',
    );
  return tr(
    'No se pudo completar la operación (${e.runtimeType}). Inténtalo de nuevo.',
    'Could not complete the operation (${e.runtimeType}). Try again.',
  );
}
