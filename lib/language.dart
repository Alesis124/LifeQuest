import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart';
import 'look.dart' show SettingsBody;
import 'style.dart' show Panel;

const languageKey = 'language';

/// Cada idioma se llama a sí mismo: se reconoce aunque la app esté en otro.
const languageNames = {'es': 'Español', 'en': 'English'};

/// Avisa al cambiar de idioma.
final languageNotifier = ValueNotifier<String>('es');

String savedLanguage(SharedPreferences prefs) =>
    prefs.getString(languageKey) == 'en' ? 'en' : 'es';

/// Deja puesto el idioma al arrancar. La primera vez usa el del móvil.
void loadLanguage(SharedPreferences prefs) {
  var code = prefs.getString(languageKey);
  if (code == null) {
    final device =
        WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    // Quien ya usaba la app la sigue viendo en español.
    code =
        prefs.getKeys().isNotEmpty ||
            const {'es', 'ca', 'gl', 'eu'}.contains(device)
        ? 'es'
        : 'en';
    prefs.setString(languageKey, code);
  }
  appLanguage = code == 'en' ? 'en' : 'es';
  languageNotifier.value = appLanguage;
}

Future<void> setLanguage(String code) async {
  appLanguage = code == 'en' ? 'en' : 'es';
  languageNotifier.value = appLanguage;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(languageKey, appLanguage);
}

/// Repinta todo lo que cuelga de [context] sin perder por dónde se iba.
void repaintAll(BuildContext context) {
  void mark(Element element) {
    element.markNeedsBuild();
    element.visitChildren(mark);
  }

  (context as Element).visitChildren(mark);
}

class LanguagePicker extends StatelessWidget {
  const LanguagePicker({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: languageNotifier,
    builder: (context, _, _) => Semantics(
      container: true,
      explicitChildNodes: true,
      label: tr('Idioma', 'Language'),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final entry in languageNames.entries)
            ChoiceChip(
              key: ValueKey('language-${entry.key}'),
              label: Text(entry.value),
              selected: appLanguage == entry.key,
              onSelected: (_) => setLanguage(entry.key),
            ),
        ],
      ),
    ),
  );
}

class LanguagePage extends StatelessWidget {
  const LanguagePage({super.key});

  @override
  Widget build(BuildContext context) => SettingsBody(tr('Idioma', 'Language'), [
    Panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LanguagePicker(),
          const SizedBox(height: 14),
          Text(
            tr(
              'El asistente de IA entiende y responde en español.',
              'The AI assistant understands and answers in Spanish.',
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  ]);
}
