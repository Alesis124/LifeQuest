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
  final user = FirebaseAuth.instance.currentUser;
  if (user == null || expectedUser != null && expectedUser != user.uid)
    throw Exception('Inicia sesión');
  final token = await user.getIdToken();
  final req = http.Request(method, Uri.parse('$apiBase$path'));
  req.headers.addAll({
    'Authorization': 'Bearer $token',
    'Content-Type': 'application/json',
  });
  if (body != null) req.bodyBytes = utf8.encode(jsonEncode(body));
  final res = await http.Response.fromStream(
    await req.send().timeout(const Duration(seconds: 15)),
  ).timeout(const Duration(seconds: 15));
  debugPrint(
    'LifeQuest API $method ${Uri.parse(path).path}: HTTP ${res.statusCode}',
  );
  if (res.statusCode >= 400)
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

String apiErrorMessage(Object e) {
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
