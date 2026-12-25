import 'api.dart';

/// Página del servidor que abre LifeQuest o, si no está instalada, ofrece
/// descargarla. El dato va tras la almohadilla y no llega al servidor.
String friendLink(String value) => '$apiBase/amigo#${Uri.encodeFull(value)}';

/// Devuelve el código o la tarjeta de un enlace de amistad, aunque venga
/// dentro de un mensaje. Cualquier otro texto se devuelve igual.
String unwrapFriendLink(String raw) {
  final text = raw.trim();
  final found = RegExp(r'(?:https?|lifequest)://\S+').firstMatch(text)?[0];
  final uri = found == null ? null : Uri.tryParse(found);
  if (uri == null) return text;
  try {
    if (uri.scheme == 'lifequest' &&
        uri.host == 'amigo' &&
        uri.pathSegments.length == 1)
      return uri.pathSegments.single;
    if (uri.host == Uri.parse(apiBase).host &&
        uri.path.endsWith('/amigo') &&
        uri.fragment.isNotEmpty)
      return Uri.decodeComponent(uri.fragment);
  } catch (_) {}
  return text;
}
