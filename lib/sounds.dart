import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'look.dart';
import 'phone.dart';
import 'style.dart';
import 'i18n.dart';

const soundsKey = 'lifequest-sounds';
bool soundsEnabled(SharedPreferences prefs) => prefs.getBool(soundsKey) ?? true;

/// [name]: 'done', 'streak' o 'trophy'. Solo Android; si falla, no pasa nada.
Future<void> playSound(SharedPreferences prefs, String name) async {
  if (!androidPhone || !soundsEnabled(prefs)) return;
  try {
    await appChannel.invokeMethod('sound', name);
  } catch (_) {
    // Un sonido nunca debe interrumpir lo que se estaba haciendo.
  }
}

class SoundsPage extends StatefulWidget {
  final SharedPreferences prefs;
  const SoundsPage(this.prefs, {super.key});
  @override
  State<SoundsPage> createState() => _SoundsPageState();
}

class _SoundsPageState extends State<SoundsPage> {
  Widget sample(String name, String label) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.play_circle_outline),
    title: Text(label),
    enabled: soundsEnabled(widget.prefs),
    onTap: () => playSound(widget.prefs, name),
  );

  @override
  Widget build(BuildContext context) => SettingsBody(tr('Sonidos', 'Sounds'), [
    Panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Sonidos de recompensa', 'Reward sounds')),
            subtitle: Text(
              tr(
                'Se callan con el móvil en silencio y usan el volumen del sistema.',
                'They are muted when the phone is silent and use the system volume.',
              ),
            ),
            value: soundsEnabled(widget.prefs),
            onChanged: (v) async {
              await widget.prefs.setBool(soundsKey, v);
              if (mounted) setState(() {});
              if (v) playSound(widget.prefs, 'done');
            },
          ),
          sample('done', tr('Tarea completada', 'Task completed')),
          sample('streak', tr('Racha del día', 'Streak of the day')),
          sample('trophy', tr('Logro nuevo', 'New achievement')),
        ],
      ),
    ),
  ]);
}
