import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'i18n.dart';
import 'phone.dart';

/// Avisos de solicitudes de amistad y retos. Android mira de vez en cuando con
/// una clave que solo sirve para eso, así que no hace falta guardar la sesión.
const friendNoticesPref = 'lq-friend-notices';
String noticeKeyPref(String uid) => 'lq-notice-key-$uid';

/// Activados mientras no se apaguen.
bool friendNoticesOn(SharedPreferences prefs) =>
    prefs.getBool(friendNoticesPref) ?? true;

/// Envía algo al servidor con la sesión abierta.
typedef NoticeServer = Future<dynamic> Function(String path, Object body);

Future<dynamic> _send(String path, Object body) =>
    api(path, method: 'POST', body: body);

/// De uno en uno: si no, dos visitas a la vez pedirían dos claves.
Future<void>? _busy;
Future<void> _inTurn(Future<void> Function() task) async {
  while (_busy != null) {
    await _busy;
  }
  final done = Completer<void>();
  _busy = done.future;
  try {
    await task();
  } catch (_) {
    // Sin conexión o con un servidor sin actualizar: se reintenta al volver.
  } finally {
    _busy = null;
    done.complete();
  }
}

/// `false` si el servidor ya no reconoce la clave.
Future<bool> _tell(String? key) async =>
    await appChannel.invokeMethod<bool>('notices', {
      'key': key,
      'url': apiBase,
      'english': appLanguage == 'en',
    }) !=
    false;

/// Deja los avisos como diga el ajuste.
Future<void> syncFriendNotices(
  SharedPreferences prefs,
  String uid, {
  NoticeServer send = _send,
}) async {
  if (!androidPhone) return;
  if (!friendNoticesOn(prefs)) return stopFriendNotices(prefs, uid, send: send);
  await _inTurn(() async {
    for (var attempt = 0; attempt < 2; attempt++) {
      var key = prefs.getString(noticeKeyPref(uid));
      if (key == null) {
        final r = await send('/notices/key', const <String, Object>{});
        if (r is! Map || r['key'] is! String) return;
        key = r['key'] as String;
        await prefs.setString(noticeKeyPref(uid), key);
      }
      if (await _tell(key)) return;
      await prefs.remove(noticeKeyPref(uid));
    }
  });
}

/// Para los avisos en este móvil y anula la clave en el servidor.
Future<void> stopFriendNotices(
  SharedPreferences prefs,
  String uid, {
  NoticeServer send = _send,
}) async {
  if (!androidPhone) return;
  await _inTurn(() async {
    await _tell(null);
    final key = prefs.getString(noticeKeyPref(uid));
    if (key == null) return;
    await send('/notices/key/remove', {'key': key});
    await prefs.remove(noticeKeyPref(uid));
  });
}

/// Solo en el móvil: sin cuenta, o con la cuenta ya borrada del servidor.
Future<void> silenceFriendNotices() async {
  if (!androidPhone) return;
  await _inTurn(() async {
    await _tell(null);
  });
}
