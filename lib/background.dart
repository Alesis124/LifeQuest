import 'package:material_ui/material_ui.dart';

import 'phone.dart';

/// Para avisar desde una tarea que sigue cuando su pantalla ya no está.
final appMessenger = GlobalKey<ScaffoldMessengerState>();

/// Si la app está delante.
bool get appVisible {
  final state = WidgetsBinding.instance.lifecycleState;
  return state == null || state == AppLifecycleState.resumed;
}

/// Mientras haya una tarea abierta, Android mantiene viva la app y enseña su
/// avance en un aviso. Con [now] en falso el aviso solo sale si tarda.
Future<void> work(
  String id,
  String title, {
  String text = '',
  int percent = -1,
  bool now = true,
}) => _send('work', {
  'id': id,
  'title': title,
  'text': text,
  'percent': percent,
  'now': now,
});

/// Cierra la tarea. Con [title] deja además un aviso con el resultado.
Future<void> workDone(String id, {String? title, String? text}) =>
    _send('workDone', {'id': id, 'title': title, 'text': text});

Future<void> _send(String method, Map<String, Object?> data) async {
  if (!androidPhone) return;
  try {
    await appChannel.invokeMethod<void>(method, data);
  } catch (_) {
    // Sin aviso: la tarea sigue igual.
  }
}

void say(String text, {SnackBarAction? action}) {
  appMessenger.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        action: action,
        persist: false,
        duration: Duration(seconds: action == null ? 4 : 10),
      ),
    );
}
