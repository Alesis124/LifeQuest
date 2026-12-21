import 'session.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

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
    throw Exception('Inicia sesión');
  }
  Future<http.Response> request(bool force) async {
    final token = await user.token(force: force);
    if (token == null ||
        token.isEmpty ||
        LifeSession.current?.uid != user.uid) {
      throw Exception('La sesión ha cambiado');
    }
    final target = Uri.parse('$apiBase$path');
    if (!target.isScheme('https') &&
        !(kDebugMode &&
            target.isScheme('http') &&
            const {'127.0.0.1', 'localhost', '::1'}.contains(target.host))) {
      throw StateError('LifeQuest requiere una conexión HTTPS');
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
      throw Exception('La sesión ha cambiado');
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
    throw Exception('La sesión ha cambiado');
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
    return 'Sin conexión con LifeQuest. Se conservan tus cambios en este dispositivo.';
  if (e.toString().contains('Servidor 413'))
    return 'La copia supera el límite de 2 MB. Conserva una copia antes de reducirla.';
  if (e is FirebaseAuthException)
    return 'Firebase: ${e.code}. Vuelve a iniciar sesión si es necesario.';
  final text = e.toString();
  if (text.contains('Failed to fetch') ||
      text.contains('ClientException') ||
      text.contains('SocketException') ||
      text.contains('TimeoutException'))
    return 'Servidor no disponible. Comprueba tu conexión e inténtalo de nuevo.';
  if (text.contains('Servidor 401') || text.contains('Servidor 403'))
    return 'No tienes autorización para esta operación. Comprueba tu sesión.';
  if (text.contains('Name taken'))
    return 'Ese nombre de usuario ya está ocupado.';
  if (text.contains('Invalid username'))
    return 'El nombre de usuario no es válido.';
  if (text.contains('Servidor 409'))
    return 'Hay cambios pendientes o un conflicto. Vuelve a sincronizar.';
  final status = RegExp(r'Servidor (\d{3}):').firstMatch(text)?.group(1);
  if (status != null)
    return 'El servidor devolvió HTTP $status. Inténtalo de nuevo.';
  return 'No se pudo completar la operación (${e.runtimeType}). Inténtalo de nuevo.';
}
