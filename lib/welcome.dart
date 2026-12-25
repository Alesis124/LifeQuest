import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'phone.dart';
import 'reminders.dart';

const welcomeKey = 'lq-welcome';

/// La primera vez que se abre la app pide los permisos.
Future<void> welcome(BuildContext context, SharedPreferences prefs) async {
  if (!androidPhone || prefs.getBool(welcomeKey) == true) return;
  bool? installs;
  try {
    // Notificaciones, cámara, micrófono y calendario, seguidos.
    installs = await appChannel.invokeMethod<bool>('welcome');
  } on PlatformException {
    return;
  } on MissingPluginException {
    return;
  }
  // null: había otra petición abierta. Se intentará la próxima vez.
  if (installs == null || !await prefs.setBool(welcomeKey, true)) return;
  var exact = true;
  try {
    await Reminders.init();
    exact = await Reminders.precise();
  } catch (_) {}
  if ((exact && installs) || !context.mounted) return;
  final go = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: const Text('Un último paso'),
      content: Text(
        'Android pide estos permisos en sus ajustes. Activa el interruptor y vuelve atrás.'
        '${exact ? '' : '\n\n• Alarmas exactas: para que los avisos lleguen a su hora.'}'
        '${installs! ? '' : '\n\n• Instalar apps: para actualizar LifeQuest desde la propia app.'}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Ahora no'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Continuar'),
        ),
      ],
    ),
  );
  if (go != true) return;
  try {
    // Espera a que vuelvas antes de abrir la siguiente pantalla.
    if (!exact) await Reminders.android?.requestExactAlarmsPermission();
    if (!installs) await appChannel.invokeMethod<void>('allowInstalls');
  } catch (_) {}
}

/// Tras la bienvenida, lo útil viene activado. Lo que ya hayas cambiado se
/// respeta.
Future<void> applyDefaults(SharedPreferences prefs, String space) async {
  if (!androidPhone || prefs.getBool(welcomeKey) != true) return;
  for (final key in ['widget-titles-$space', 'widget-notes-$space']) {
    if (prefs.getBool(key) == null) await prefs.setBool(key, true);
  }
  if (prefs.getBool('reminders-$space') != null) return;
  try {
    await Reminders.init();
    if (await Reminders.allowed()) {
      await prefs.setBool('reminders-$space', true);
    }
  } catch (_) {}
}
