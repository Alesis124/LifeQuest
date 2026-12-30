/// Idioma del asistente y descarga del paquete de inglés.
///
/// El paquete es un JSON pequeño publicado en las versiones de LifeQuest-IA con
/// la etiqueta `ia-idioma-en-vN`. Se comprueba su huella antes de guardarlo.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'english_assistant.dart';
import 'i18n.dart';

const assistantLanguageKey = 'assistant-language';
const englishPackKey = 'assistant-pack-en';
const englishVersionKey = 'assistant-pack-en-version';
const englishPackMax = 200000;

const _releases =
    'https://api.github.com/repos/Alesis124/LifeQuest-IA/releases';
const _downloads =
    'https://github.com/Alesis124/LifeQuest-IA/releases/download/';

/// Mientras no se elija otro, el del asistente es el de la aplicación.
String assistantLanguage(SharedPreferences prefs) {
  final saved = prefs.getString(assistantLanguageKey);
  return saved == 'es' || saved == 'en' ? saved! : appLanguage;
}

/// El paquete guardado, o `null` si no lo hay o no se puede leer.
LanguagePack? installedEnglish(SharedPreferences prefs) {
  final raw = prefs.getString(englishPackKey);
  if (raw == null) return null;
  try {
    return LanguagePack.parse(raw);
  } catch (_) {
    return null;
  }
}

class PackException implements Exception {
  /// `missing` (no publicado), `network` o `damaged`.
  final String kind;
  const PackException(this.kind);
  String get message => switch (kind) {
    'missing' => tr(
      'El paquete en inglés todavía no está publicado.',
      'The English pack has not been published yet.',
    ),
    'damaged' => tr(
      'La descarga no coincide con el original. No se ha guardado.',
      'The download does not match the original. It was not saved.',
    ),
    _ => tr(
      'No se pudo descargar. Comprueba la conexión y vuelve a intentarlo.',
      'Could not download. Check the connection and try again.',
    ),
  };
}

typedef _Offer = ({int version, String url, String hash});

/// El paquete más nuevo de entre las versiones publicadas.
_Offer? _best(List releases, _Offer? best) {
  for (final r in releases) {
    if (r is! Map || r['draft'] == true || r['prerelease'] == true) continue;
    final tag = RegExp(
      r'^ia-idioma-en-v([1-9]\d{0,5})$',
    ).firstMatch('${r['tag_name']}');
    if (tag == null) continue;
    final version = int.parse(tag[1]!);
    if (best != null && version <= best.version) continue;
    final assets = r['assets'];
    if (assets is! List) continue;
    for (final a in assets) {
      if (a is! Map) continue;
      final name = RegExp(
        r'^LifeQuest-IA-en-([1-9]\d{0,5})-([a-f0-9]{64})\.json$',
      ).firstMatch('${a['name']}');
      final url = '${a['browser_download_url']}';
      final size = a['size'];
      if (name == null ||
          name[1] != tag[1] ||
          !url.startsWith(_downloads) ||
          size is! int ||
          size > englishPackMax) {
        continue;
      }
      best = (version: version, url: url, hash: name[2]!);
    }
  }
  return best;
}

/// Descarga y guarda el paquete más nuevo. Devuelve su número.
Future<int> downloadEnglish(
  SharedPreferences prefs, {
  http.Client? client,
}) async {
  final web = client ?? http.Client();
  Future<http.Response> get(String url) => web
      .get(
        Uri.parse(url),
        headers: const {
          'Accept': 'application/vnd.github+json, application/octet-stream',
          'User-Agent': 'LifeQuest',
        },
      )
      .timeout(const Duration(seconds: 25));
  try {
    _Offer? offer;
    for (var page = 1; page <= 10; page++) {
      final answer = await get('$_releases?per_page=50&page=$page');
      if (answer.statusCode != 200) throw const PackException('network');
      final list = jsonDecode(utf8.decode(answer.bodyBytes));
      if (list is! List) throw const PackException('network');
      offer = _best(list, offer);
      if (list.length < 50) break;
    }
    if (offer == null) throw const PackException('missing');
    final file = await get(offer.url);
    if (file.statusCode != 200) throw const PackException('network');
    final bytes = file.bodyBytes;
    if (bytes.length > englishPackMax ||
        sha256.convert(bytes).toString() != offer.hash) {
      throw const PackException('damaged');
    }
    final String raw;
    try {
      raw = utf8.decode(bytes);
      LanguagePack.parse(raw);
    } catch (_) {
      throw const PackException('damaged');
    }
    if (!await prefs.setString(englishPackKey, raw)) {
      throw const PackException('network');
    }
    await prefs.setInt(englishVersionKey, offer.version);
    return offer.version;
  } on PackException {
    rethrow;
  } catch (_) {
    throw const PackException('network');
  } finally {
    if (client == null) web.close();
  }
}

Future<void> removeEnglish(SharedPreferences prefs) async {
  await prefs.remove(englishPackKey);
  await prefs.remove(englishVersionKey);
}

/// Selector del idioma del asistente, independiente del de la aplicación.
class AssistantLanguagePicker extends StatefulWidget {
  const AssistantLanguagePicker({super.key});
  @override
  State<AssistantLanguagePicker> createState() =>
      _AssistantLanguagePickerState();
}

class _AssistantLanguagePickerState extends State<AssistantLanguagePicker> {
  SharedPreferences? prefs;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => prefs = p);
    });
  }

  @override
  Widget build(BuildContext context) {
    final current = prefs == null ? appLanguage : assistantLanguage(prefs!);
    return Column(
      children: [
        Text(
          tr('Idioma del asistente', 'Assistant language'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            for (final e in const {'es': 'Español', 'en': 'English'}.entries)
              ChoiceChip(
                key: ValueKey('assistant-${e.key}'),
                label: Text(e.value),
                selected: current == e.key,
                onSelected: prefs == null
                    ? null
                    : (_) async {
                        await prefs!.setString(assistantLanguageKey, e.key);
                        if (mounted) setState(() {});
                      },
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          tr(
            'En Android, el asistente en inglés se descarga aparte y es más sencillo: saca tareas con fecha, hora y repetición.',
            'On Android, the English assistant is a separate download and is simpler: it picks out tasks with a date, time and repetition.',
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
