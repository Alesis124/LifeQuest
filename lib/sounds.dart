import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'look.dart';
import 'phone.dart';
import 'style.dart';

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
  Widget build(BuildContext context) => SettingsBody('Sonidos', [
    Panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sonidos de recompensa'),
            subtitle: const Text(
              'Se callan con el móvil en silencio y usan el volumen del sistema.',
            ),
            value: soundsEnabled(widget.prefs),
            onChanged: (v) async {
              await widget.prefs.setBool(soundsKey, v);
              if (mounted) setState(() {});
              if (v) playSound(widget.prefs, 'done');
            },
          ),
          sample('done', 'Tarea completada'),
          sample('streak', 'Racha del día'),
          sample('trophy', 'Logro nuevo'),
        ],
      ),
    ),
  ]);
}
