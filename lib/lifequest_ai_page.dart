import 'a11y.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'background.dart';

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, MaxLengthEnforcement;

import 'model.dart' show dayKey, Quest;
import 'ai_history.dart';
import 'expressions40.dart';

import 'package:http/http.dart' as http;

import 'style.dart';
import 'quick_phrase.dart';
import 'i18n.dart';

/// Opt-in preview. Never sends a request to modify the real task catalog.
class LifeQuestAiPage extends StatefulWidget {
  final bool local;
  final VoidCallback? manageModel;
  final int? updateRevision;
  final int? languageRevision, nextLanguage;
  final String uid;
  final SharedPreferences prefs;
  const LifeQuestAiPage({
    super.key,
    required this.uid,
    this.manageModel,
    this.updateRevision,
    this.languageRevision,
    this.nextLanguage,
    this.local = false,
    required this.prefs,
  });
  @override
  State<LifeQuestAiPage> createState() => _LifeQuestAiPageState();
}

class _LifeQuestAiPageState extends State<LifeQuestAiPage> {
  static const prefix = '/ai/preview/v1/sessions';
  final input = TextEditingController();
  final random = Random.secure();
  final messages = <Map<String, String>>[];
  Map<String, dynamic>? data;
  Map<String, dynamic>? retry;
  bool busy = false;
  String? error;
  bool get device =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      widget.local;
  static const engine = MethodChannel('es.alesis.lifequest/assistant40');
  static const limit = 16000;
  String get classicKey => 'lifequest-ai-classic-${widget.uid}';
  bool get classic => widget.prefs.getBool(classicKey) ?? false;
  bool get rust => device && !classic && data?['inference_backend'] == 'rust45';
  // Held in memory only, reset on leaving the screen. No message is stored here.
  final _lastMs = <String, int>{};
  String get localDetail {
    if (rust) {
      final lang = data?['language_version'] ?? widget.languageRevision ?? 0;
      return lang == 0
          ? 'Rust · Local'
          : tr('Rust · Lenguaje $lang', 'Rust · Language $lang');
    }
    return data?['inference_backend'] == 'numpy'
        ? tr('Motor clásico · Local', 'Classic · Local')
        : tr('En este dispositivo', 'On this device');
  }

  Future<void> chooseEngine() async {
    final available = data?['rust45_available'] == true;
    final timings = [
      tr('Tiempo de la última respuesta local', 'Last local response time'),
      if (_lastMs.containsKey('rust45')) 'Rust 45 · ${_lastMs['rust45']} ms',
      if (_lastMs.containsKey('numpy'))
        tr(
          'Clásico · ${_lastMs['numpy']} ms',
          'Classic · ${_lastMs['numpy']} ms',
        ),
    ];
    final value = await showDialog<bool>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr('Motor de la IA', 'AI engine')),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text(
              available
                  ? tr(
                      'Ambos funcionan sin conexión. El cambio se aplicará al próximo mensaje y conservarás tus borradores.',
                      'Both work offline. The change applies to the next message and keeps your drafts.',
                    )
                  : tr(
                      'Rust no está disponible en esta instalación. Puedes seguir usando el motor clásico sin conexión.',
                      'Rust is unavailable here. You can still use the classic engine offline.',
                    ),
            ),
          ),
          if (_lastMs.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
              child: Text(timings.join('\n')),
            ),
          for (final (label, old) in [
            (tr('Rust 45 · Pruebas', 'Rust 45 · Preview'), false),
            (tr('Clásico', 'Classic'), true),
          ])
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              title: Text(label),
              leading: Icon(
                old == !rust
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
              ),
              selected: old == !rust,
              enabled: old || available,
              onTap: () => Navigator.pop(context, old),
            ),
        ],
      ),
    );
    if (!mounted || value == null || value == classic || busy) return;
    try {
      final saved = await widget.prefs.setBool(classicKey, value);
      if (!mounted) return;
      if (!saved) throw StateError('settings');
      setState(() {
        data?['inference_backend'] = value ? 'numpy' : 'rust45';
      });
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'No se pudo guardar el cambio de motor.',
                'Could not save your engine choice.',
              ),
            ),
          ),
        );
    }
  }

  String get assistantTitle {
    if (rust) return tr('LifeQuest IA 45', 'LifeQuest AI 45');
    final language =
        widget.languageRevision ??
        data?['language_version'] ??
        data?['engine_version'];
    return language == null || language == 0
        ? tr('LifeQuest IA', 'LifeQuest AI')
        : tr('LifeQuest IA $language', 'LifeQuest AI $language');
  }

  String get wordsKey => 'lifequest40-expressions-${widget.uid}';
  Map<String, String> aliases = {};
  String? expressionsTag;
  Map<String, String>? legacyExpressions;
  String get prefKey => device
      ? 'lifequest40-session-${widget.uid}'
      : 'lifequest-ai-preview-session-${widget.uid}';
  String get sid => data!['session_id'] as String;
  List<dynamic> get drafts => (data?['drafts'] as List?) ?? const [];
  Map<String, dynamic>? get pending =>
      (data?['pending_change'] as Map?)?.cast<String, dynamic>();
  @override
  void initState() {
    super.initState();
    if (device) {
      final stored = widget.prefs.getString(wordsKey);
      if (stored != null) {
        try {
          aliases = Map<String, String>.from(jsonDecode(stored) as Map);
          legacyExpressions = Map.of(aliases);
        } on FormatException {
          aliases = {};
        }
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !quick) load();
    });
  }

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() f) async {
    if (busy || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await f();
    } on MissingPluginException {
      if (mounted)
        setState(() {
          if (device) {
            error = tr(
              'No está disponible el módulo local en esta instalación.',
              'The local module is not available in this installation.',
            );
          } else {
            quick = true;
          }
        });
    } catch (e) {
      if (mounted)
        setState(() {
          final info = e.toString();
          error = info.contains('409')
              ? tr(
                  'La sesión ha cambiado. Actualiza el borrador o inicia otra conversación.',
                  'The session has changed. Refresh the draft or start another conversation.',
                )
              : device
              ? (info.contains('413') || info.contains('422')
                    ? tr(
                        'El mensaje o la conversación son demasiado largos. Divide el texto o inicia otra conversación.',
                        'The message or the conversation is too long. Split the text or start another conversation.',
                      )
                    : tr(
                        'No se pudo procesar el mensaje en este dispositivo. El texto sigue disponible. Vuelve a intentarlo.',
                        'Could not process the message on this device. The text is still available. Try again.',
                      ))
              : info.contains('503') && widget.local
              ? tr(
                  'La IA necesita sus dependencias. Ejecuta instalar-ia.cmd y vuelve a abrir LifeQuest.',
                  'The AI needs its dependencies. Run instalar-ia.cmd and open LifeQuest again.',
                )
              : info.contains('422') || info.contains('413')
              ? tr(
                  'Divide tu mensaje en partes más cortas.',
                  'Split your message into shorter parts.',
                )
              : info.contains('403')
              ? tr(
                  'El asistente no está activado para esta cuenta.',
                  'The assistant is not turned on for this account.',
                )
              : widget.local
              ? kIsWeb
                    ? tr(
                        'Abre LifeQuest desde Iniciar.cmd.',
                        'Open LifeQuest from Iniciar.cmd.',
                      )
                    : tr(
                        'Comprueba Iniciar.cmd, el USB y Conectar-movil.cmd. Puedes volver al modo sin conexión.',
                        'Check Iniciar.cmd, the USB cable and Conectar-movil.cmd. You can go back to offline mode.',
                      )
              : apiErrorMessage(e);
        });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Map? get expressionPrompt =>
      device ? (data?['expression_prompt'] as Map?) : null;

  Future<bool> saveExpressions(Map<String, String> words) async {
    if (!device || busy || data == null) return false;
    if (data?['expressions'] is Map) {
      final reply = await engine.invokeMethod<String>(
        'local',
        jsonEncode({
          'op': 'expressions',
          'uid': widget.uid,
          'day': dayKey(DateTime.now()),
          'before': expressionsTag ?? aliases,
          'entries': words,
        }),
      );
      final result = jsonDecode(reply!) as Map;
      if (result['status'] == 409) {
        throw FormatException(
          tr(
            'Las expresiones han cambiado. Cierra este panel y pulsa Actualizar.',
            'The expressions have changed. Close this panel and tap Refresh.',
          ),
        );
      }
      if (result['status'] == 422) {
        throw FormatException(
          tr(
            'Comprueba que no tengas la misma expresión con otra tilde.',
            'Check that you do not have the same expression with a different accent mark.',
          ),
        );
      }
      if (result['expressions'] is! Map) return false;
      aliases = Map<String, String>.from(result['expressions'] as Map);
      expressionsTag = result['expressions_tag'] as String?;
    } else {
      if (!await widget.prefs.setString(wordsKey, jsonEncode(words)))
        return false;
      aliases = Map.of(words);
    }
    return true;
  }

  Widget expressionActions(Map prompt) {
    final confirm = prompt['phase'] == 'confirm';
    final applies = prompt['can_reuse'] == true;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (confirm)
            Text(
              tr(
                'Podrás editarla o borrarla en Mis expresiones. El significado se guarda solo en tu perfil de este móvil.',
                'You can edit or delete it in My expressions. The meaning is saved only in your profile on this phone.',
              ),
              style: TextStyle(color: context.lq.subtle),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (confirm)
                FilledButton.icon(
                  onPressed: busy
                      ? null
                      : () => send(tr('Recordar', 'Remember')),
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: Text(tr('Recordar', 'Remember')),
                ),
              if (applies)
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => send(
                          confirm
                              ? tr('Solo esta vez', 'Just this once')
                              : tr('Tal cual', 'As is'),
                        ),
                  child: Text(
                    confirm
                        ? tr('Solo esta vez', 'Just this once')
                        : tr('Tal cual', 'As is'),
                  ),
                ),
              TextButton(
                onPressed: busy ? null : () => send(tr('Cancelar', 'Cancel')),
                child: Text(tr('Cancelar', 'Cancel')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> update(dynamic raw, {String? sent}) async {
    final v = Map<String, dynamic>.from(raw as Map);
    if (v['simulation_only'] != true || v['can_apply'] != false)
      throw StateError('Contrato de preview inválido');
    if (!mounted) return;
    await widget.prefs.setString(prefKey, v['session_id'] as String);
    if (device && v['expressions'] is Map) {
      final current = identical(v['expressions'], aliases)
          ? aliases
          : Map<String, String>.from(v['expressions'] as Map);
      expressionsTag = v['expressions_tag'] as String?;
      final imported = legacyExpressions;
      if (imported != null && imported.isNotEmpty) {
        if (imported.entries.every((e) => current[e.key] == e.value)) {
          await widget.prefs.remove(wordsKey);
        } else {
          v['notice'] = [
            if (v['notice'] != null) v['notice'].toString(),
            tr(
              'Algunas expresiones antiguas no se han importado. Las originales siguen en el móvil. Revisa Mis expresiones.',
              'Some old expressions were not imported. The originals are still on the phone. Check My expressions.',
            ),
          ].join('\n');
        }
        legacyExpressions = null;
      }
      aliases = current;
    }
    if (!mounted) return;
    setState(() {
      data = v;
      if (sent == null && v['history'] is List) {
        messages.clear();
        for (final m in (v['history'] as List).whereType<Map>()) {
          messages.add({
            'role': m['role'].toString(),
            'text': m['text'].toString(),
          });
        }
      }
      if (sent != null) messages.add({'role': 'Tú', 'text': sent});
      final r = v['result'];
      if (r is Map) {
        messages.add({
          'role': 'LifeQuest AI',
          'text':
              (r['answer'] ??
                      r['message'] ??
                      tr('Revisa el borrador.', 'Review the draft.'))
                  .toString()
                  .replaceFirst(
                    '\n\nNo he guardado ni cambiado tareas reales.',
                    '',
                  ),
        });
      }
      if (v['notice'] != null)
        messages.add({'role': 'LifeQuest AI', 'text': v['notice'].toString()});
    });
  }

  Future<void> load({bool fresh = false}) => run(() async {
    final old = fresh ? null : widget.prefs.getString(prefKey);
    dynamic raw;
    if (old == null) {
      raw = await request(prefix, method: 'POST');
    } else {
      try {
        raw = await request('$prefix/$old');
      } catch (e) {
        if (!e.toString().contains('404')) rethrow;
        raw = await request(prefix, method: 'POST');
        raw['notice'] = tr(
          'La conversación previa ya no está disponible. Se ha iniciado otra.',
          'The previous conversation is no longer available. A new one has been started.',
        );
        messages.clear();
      }
    }
    if (!mounted) return;
    retry = null;
    if (fresh || data == null) messages.clear();
    await update(raw);
  });
  Future<void> send([String? value]) => run(() async {
    if (data == null) return;
    final t = (value ?? input.text).trim();
    if (t.isEmpty) return;
    if ((value ?? input.text).runes.length > limit) {
      setState(
        () => error = tr(
          'El máximo son 16.000 caracteres. Divide el mensaje para enviar todo el texto.',
          'The maximum is 16,000 characters. Split the message to send all the text.',
        ),
      );
      return;
    }
    final rev = data!['revision'];
    final body = retry?['text'] == t && retry?['revision'] == rev
        ? retry!
        : <String, dynamic>{
            'revision': rev,
            'request_id': List.generate(
              16,
              (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
            ).join(),
            'text': t,
          };
    retry = body;
    // Si tarda, puedes salir o minimizar la app: la respuesta se guarda en la
    // conversación y se avisa al llegar.
    unawaited(
      work(
        'ai',
        assistantTitle,
        text: tr('Preparando la respuesta…', 'Preparing the answer…'),
        now: false,
      ),
    );
    var answered = false;
    dynamic raw;
    try {
      final clock = device ? (Stopwatch()..start()) : null;
      raw = await request('$prefix/$sid/turns', method: 'POST', body: body);
      clock?.stop();
      if (clock != null && raw is Map) {
        final backend = raw['inference_backend'];
        if (backend == 'numpy' || backend == 'rust45') {
          _lastMs[backend as String] = clock.elapsedMilliseconds;
        }
      }
      answered = true;
    } finally {
      unawaited(
        workDone(
          'ai',
          title: appVisible
              ? null
              : answered
              ? tr('El asistente ha respondido', 'The assistant has answered')
              : tr(
                  'El asistente no ha podido responder',
                  'The assistant could not answer',
                ),
          text: appVisible
              ? null
              : tr('Toca para abrir LifeQuest.', 'Tap to open LifeQuest.'),
        ),
      );
      if (!mounted && appVisible) {
        say(
          answered
              ? tr(
                  'El asistente ya ha respondido. Ábrelo para verlo.',
                  'The assistant has answered. Open it to see the reply.',
                )
              : tr(
                  'El asistente no ha podido responder.',
                  'The assistant could not answer.',
                ),
        );
      }
    }
    if (!mounted) return;
    retry = null;
    await update(raw, sent: t);
    if (mounted && value == null && input.text.trim() == t) input.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients)
        scroll.animateTo(
          device ? 0 : scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
    });
  });
  AiHistory get history => AiHistory(widget.prefs, widget.uid);
  Future<void> reset() async {
    if (busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Nueva conversación', 'New conversation')),
        content: Text(
          device
              ? tr(
                  'La conversación actual pasará al Historial y los borradores que no hayas añadido se descartarán. Tus tareas y expresiones se conservarán.',
                  'The current conversation will move to History and the drafts you have not added will be discarded. Your tasks and expressions are kept.',
                )
              : tr(
                  'La conversación actual pasará al Historial. ¿Quieres iniciar otra?',
                  'The current conversation will move to History. Do you want to start another?',
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('Cancelar', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Iniciar', 'Start')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await history.add(List.of(messages), DateTime.now());
    excluded.clear();
    if (mounted) await load(fresh: true);
  }

  // Borradores que el usuario ha desmarcado y los que ya se han añadido.
  final excluded = <String>{};
  String get addedKey => '$prefKey-added';
  Set<String> get added {
    try {
      final j = jsonDecode(widget.prefs.getString(addedKey) ?? '{}') as Map;
      return j['sid'] == data?['session_id']
          ? Set<String>.from(j['ids'] as List)
          : {};
    } catch (_) {
      return {};
    }
  }

  Quest? suggestionFor(Map d) => device
      ? editable40(d, resolved(d), DateTime.now())
      : widget.local
      ? editableProposal(d, resolved(d), DateTime.now())
      : null;

  Future<void> addChosen(Map<String, Quest> chosen) async {
    if (busy || chosen.isEmpty) return;
    await widget.prefs.setString(
      addedKey,
      jsonEncode({
        'sid': data?['session_id'],
        'ids': [...added, ...chosen.keys],
      }),
    );
    if (mounted) Navigator.pop(context, chosen.values.toList());
  }

  Widget selection(List<Map> rows) {
    final done = added;
    final ready = <String, Quest>{
      for (final d in rows)
        if (!done.contains('${d["id"]}'))
          if (suggestionFor(d) case final q?) '${d["id"]}': q,
    };
    final chosen = {
      for (final e in ready.entries)
        if (!excluded.contains(e.key)) e.key: e.value,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ready.length > 1) ...[
          FilledButton.icon(
            onPressed: busy || chosen.isEmpty ? null : () => addChosen(chosen),
            icon: const Icon(Icons.playlist_add_check_rounded),
            label: Text(
              chosen.length == 1
                  ? tr('Añadir 1 tarea marcada', 'Add 1 selected task')
                  : tr(
                      'Añadir ${chosen.length} tareas marcadas',
                      'Add ${chosen.length} selected tasks',
                    ),
            ),
          ),
          TextButton(
            onPressed: () => setState(() {
              if (chosen.length == ready.length) {
                excluded.addAll(ready.keys);
              } else {
                excluded.removeAll(ready.keys);
              }
            }),
            child: Text(
              chosen.length == ready.length
                  ? tr('Desmarcar todas', 'Unselect all')
                  : tr('Marcar todas', 'Select all'),
            ),
          ),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.add_comment_outlined),
            label: Text(
              tr(
                'Falta algo o hay que cambiarlo',
                'Something is missing or needs changing',
              ),
            ),
            onPressed: () {
              focus.requestFocus();
            },
          ),
        ),
      ],
    );
  }

  Future<void> delete() async {
    if (busy || data == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Borrar conversación', 'Delete conversation')),
        content: Text(
          tr(
            'Se borrarán los mensajes y borradores. Tus tareas y las entradas de Mis expresiones se conservarán.',
            'Messages and drafts will be deleted. Your tasks and the entries in My expressions are kept.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('Cancelar', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Borrar', 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await run(() async {
      await request(
        '$prefix/$sid?revision=${data!['revision']}',
        method: 'DELETE',
      );
      await widget.prefs.remove(prefKey);
      if (mounted)
        setState(() {
          data = null;
          retry = null;
          messages.clear();
        });
    });
  }

  late bool quick = widget.local && !kIsWeb && !device;
  String? quickError;
  final scroll = ScrollController();
  final focus = FocusNode();
  String id() => List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
  }) async {
    if (device) {
      final uri = Uri.parse(path);
      final post = method == 'POST';
      final op = post
          ? (path == prefix ? 'new' : 'turn')
          : (method == 'DELETE' ? 'delete' : 'get');
      final reply = await engine.invokeMethod<String>(
        'local',
        jsonEncode({
          'op': op,
          if (classic) 'classic': true,
          'uid': widget.uid,
          'day': dayKey(DateTime.now()),
          if ((op == 'new' || op == 'get') && legacyExpressions != null)
            'legacy': legacyExpressions,
          if (op == 'turn' && expressionsTag != null)
            'expressions_tag': expressionsTag,
          if (op == 'turn' && data?['expressions'] is! Map) 'aliases': aliases,
          if (op != 'new')
            'sid':
                uri.pathSegments[op == 'turn'
                    ? uri.pathSegments.length - 2
                    : uri.pathSegments.length - 1],
          if (op == 'delete')
            'revision': int.parse(uri.queryParameters['revision']!),
          if (body is Map) ...body,
        }),
      );
      final response = jsonDecode(reply!) as Map;
      if (response.containsKey('error'))
        throw StateError('Local ${response["status"]}');
      if (op == 'turn' &&
          expressionsTag != null &&
          response['expressions_tag'] == expressionsTag) {
        response['expressions'] ??= aliases;
      }
      return response;
    }
    if (!widget.local)
      return api(path, method: method, body: body, expectedUser: widget.uid);
    final origin = kIsWeb ? Uri.base : Uri.parse('http://127.0.0.1:8765');
    if (origin.host != '127.0.0.1' || origin.scheme != 'http')
      throw StateError(tr('Usa el inicio local.', 'Use the local start.'));
    const key = 'lifequest-v7-ai-key';
    final stored = widget.prefs.getString(key), client = stored ?? id();
    if (stored == null && !await widget.prefs.setString(key, client))
      throw StateError('Storage');
    final req = http.Request(method, origin.resolve(path))
      ..followRedirects = false
      ..headers.addAll({
        'X-LifeQuest-Client': client,
        'Content-Type': 'application/json',
      });
    if (body != null) req.bodyBytes = utf8.encode(jsonEncode(body));
    final res = await http.Response.fromStream(
      await req.send().timeout(const Duration(seconds: 60)),
    ).timeout(const Duration(seconds: 30));
    if (res.statusCode >= 300) throw Exception('Servidor ${res.statusCode}');
    return jsonDecode(utf8.decode(res.bodyBytes));
  }

  String? resolved(Map row) {
    for (final v
        in (data?['resolved_dates'] as List? ?? const []).whereType<Map>()) {
      if (v['id'] == row['id']) return v['resolved_date'] as String?;
    }
    return null;
  }

  Widget example(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: OutlinedButton(
      onPressed: busy
          ? null
          : () {
              input.text = text;
              input.selection = TextSelection.collapsed(offset: text.length);
              focus.requestFocus();
              if (quickError != null) setState(() => quickError = null);
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(text),
      ),
    ),
  );
  Widget offlinePage() => Scaffold(
    appBar: AppBar(title: Text(tr('Asistente', 'Assistant'))),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
            children: [
              Row(
                children: [
                  Icon(Icons.bolt_rounded, color: context.lq.mint),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('En este dispositivo', 'On this device'),
                      style: TextStyle(
                        color: context.lq.mint,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                device
                    ? tr(
                        'Modo básico · Una tarea por frase',
                        'Basic mode · One task per sentence',
                      )
                    : tr(
                        'Crea una tarea con una frase',
                        'Create a task with a sentence',
                      ),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  'Escribe una acción, un día o una repetición y, si quieres, una hora en formato de 24 horas. Podrás revisarla antes de guardar.',
                  'Write, in Spanish, an action, a day or a repetition and, if you like, a time in 24-hour format. You can review it before saving.',
                ),
                style: TextStyle(height: 1.45, color: context.lq.subtle),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: input,
                focusNode: focus,
                minLines: 2,
                maxLines: 4,
                maxLength: limit,
                maxLengthEnforcement: MaxLengthEnforcement.none,
                decoration: InputDecoration(
                  hintText: tr(
                    'Ej. Llamar a Ana mañana a las 17:00',
                    'E.g. Llamar a Ana mañana a las 17:00',
                  ),
                ),
                onChanged: (_) {
                  if (quickError != null) setState(() => quickError = null);
                },
              ),
              if (quickError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    quickError!,
                    style: TextStyle(color: context.lq.gold),
                  ),
                ),
              FilledButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: Text(tr('Revisar en el editor', 'Review in the editor')),
                onPressed: () {
                  final q = quickPhrase(input.text, DateTime.now());
                  if (q != null) {
                    Navigator.pop(context, q);
                    return;
                  }
                  setState(
                    () => quickError = tr(
                      'Prueba con un solo verbo en infinitivo y una hora como 18:30.',
                      'Try a single verb in the infinitive and a time such as 18:30.',
                    ),
                  );
                },
              ),
              const SizedBox(height: 22),
              example('Regar las plantas de lunes a viernes a las 08:30'),
              example(
                'Ir al gimnasio los lunes, miércoles y viernes a las 18:00',
              ),
              if (!device) const Divider(height: 32),
              if (!device)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  leading: Icon(Icons.auto_awesome, color: context.lq.lilac),
                  title: Text(
                    tr('Asistente de escritorio', 'Desktop assistant'),
                  ),
                  subtitle: Text(
                    tr(
                      'Conversación completa con tu PC',
                      'Full conversation with your PC',
                    ),
                  ),
                  children: [
                    Text(
                      tr(
                        '1. En un PC de confianza, instala la IA y abre Iniciar.cmd.\n2. Conecta el móvil por USB y ejecuta Conectar-movil.cmd con ADB.\n3. Pulsa Conectar. Solo se enviará al PC lo que escribas en el chat. La agenda se queda en el móvil.',
                        '1. On a PC you trust, install the AI and open Iniciar.cmd.\n2. Connect the phone by USB and run Conectar-movil.cmd with ADB.\n3. Tap Connect. Only what you write in the chat is sent to the PC. Your schedule stays on the phone.',
                      ),
                      style: TextStyle(height: 1.55),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.usb_rounded),
                      label: Text(
                        tr('Conectar con el PC', 'Connect to the PC'),
                      ),
                      onPressed: () {
                        input.clear();
                        setState(() {
                          quick = false;
                          quickError = null;
                        });
                        load();
                      },
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget draftCard(Map d) {
    final status = d['status'];
    final color = status == 'pending'
        ? context.lq.gold
        : status == 'habit'
        ? context.lq.lilac
        : context.lq.mint;
    final caption =
        {
          'pending': tr('Por decidir', 'To be decided'),
          'draft': tr('Propuesta', 'Proposal'),
          'habit': tr('Hábito', 'Habit'),
          'confirmed': tr('Aceptada en borrador', 'Accepted in draft'),
        }[status] ??
        tr('Borrador', 'Draft');
    final f = d['fields'] as Map? ?? {};
    final extras = d['details'] as Map? ?? {};
    final cond = extras['condition'];
    final alt = extras['alternatives'];
    final subtitle = [
      if (alt is List)
        for (final x in alt)
          if (x is Map && x['title'] != null && x['title'] != d['title'])
            'o ${x["title"]}',
      if (cond != null) (cond is Map ? cond['text'] ?? '' : cond).toString(),
      for (final k in [
        'date',
        'days',
        'repeat',
        'period',
        'time_window',
        'time',
        'end_time',
        'duration',
      ])
        if (f[k] is List)
          '${k == "end_time" ? "hasta " : ""}${(f[k] as List).join(k == "time_window" ? " – " : ", ")}${k == "duration" ? " min" : ""}',
      if (extras['suggested_time'] != null)
        tr('Hora por confirmar', 'Time to be confirmed'),
      if (extras['schedule_unresolved'] == true)
        tr('Horario por decidir', 'Schedule to be decided'),
    ].join(' · ');
    final suggestion = suggestionFor(d);
    final id = '${d["id"]}';
    final done = added.contains(id);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '$caption · #${d["id"]}',
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              capitalize(d['title'].toString()),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
            if (subtitle.isNotEmpty)
              Text(subtitle, style: TextStyle(color: context.lq.subtle)),
            if (done)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  tr('Ya añadida a tus tareas', 'Already added to your tasks'),
                  style: TextStyle(color: context.lq.mint),
                ),
              )
            else if (suggestion != null) ...[
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                title: Text(tr('Incluir', 'Include')),
                value: !excluded.contains(id),
                onChanged: busy
                    ? null
                    : (v) => setState(
                        () =>
                            v == true ? excluded.remove(id) : excluded.add(id),
                      ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => Navigator.pop(context, suggestion),
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: Text(
                    tr('Revisar en el editor', 'Review in the editor'),
                  ),
                ),
              ),
            ] else if (widget.local)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  tr(
                    'Falta algún dato o no se puede crear sola. Acláralo en el chat.',
                    'Some detail is missing or it cannot be created on its own. Clarify it in the chat.',
                  ),
                  style: TextStyle(color: context.lq.subtle, fontSize: 13),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (quick) return offlinePage();
    final screen = MediaQuery.of(context);
    final available =
        screen.size.height - screen.viewInsets.bottom - screen.padding.vertical;
    final compact = available < 300;
    final tiny = available < 175;
    final only = data?['result']?['tasks_only'] == true;
    final rows = drafts
        .whereType<Map>()
        .where(
          (d) =>
              !['context', 'cancelled'].contains(d['status']) &&
              (!only || ['draft', 'confirmed'].contains(d['status'])),
        )
        .toList();
    return Scaffold(
      appBar: tiny
          ? null
          : AppBar(
              title: device
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Heading(
                          Text(
                            assistantTitle,
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          localDetail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.lq.mint,
                          ),
                        ),
                      ],
                    )
                  : Text(tr('Asistente IA', 'AI assistant')),
              leading: widget.local && !kIsWeb && !device
                  ? IconButton(
                      tooltip: tr('Modo sin conexión', 'Offline mode'),
                      icon: const Icon(Icons.arrow_back),
                      onPressed: busy
                          ? null
                          : () {
                              input.clear();
                              setState(() {
                                quick = true;
                                error = null;
                              });
                            },
                    )
                  : null,
              actions: [
                IconButton(
                  onPressed: busy ? null : () => load(),
                  icon: const Icon(Icons.refresh),
                  tooltip: tr('Actualizar', 'Refresh'),
                ),
                PopupMenuButton<String>(
                  enabled: !busy,
                  onSelected: (v) {
                    if (v == 'install') {
                      widget.manageModel?.call();
                    } else if (v == 'engine') {
                      chooseEngine();
                    } else if (v == 'expressions') {
                      showDialog<void>(
                        context: context,
                        builder: (_) => Expressions40(
                          initial: aliases,
                          save: saveExpressions,
                          engine: engine,
                        ),
                      );
                    } else if (v == 'about') {
                      about40(context);
                    } else if (v == 'history') {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => AiHistoryPage(history),
                        ),
                      );
                    } else if (v == 'new') {
                      reset();
                    } else {
                      delete();
                    }
                  },
                  itemBuilder: (_) => [
                    if (widget.manageModel != null)
                      PopupMenuItem(
                        value: 'install',
                        child: Text(tr('Gestionar modelo', 'Manage model')),
                      ),
                    if (device && data?['inference_backend'] != null)
                      PopupMenuItem(
                        value: 'engine',
                        child: Text(tr('Motor de la IA', 'AI engine')),
                      ),
                    if (device)
                      PopupMenuItem(
                        value: 'expressions',
                        child: Text(tr('Mis expresiones', 'My expressions')),
                      ),
                    if (device)
                      PopupMenuItem(
                        value: 'about',
                        child: Text(tr('Cómo funciona', 'How it works')),
                      ),
                    PopupMenuItem(
                      value: 'new',
                      child: Text(tr('Nueva conversación', 'New conversation')),
                    ),
                    PopupMenuItem(
                      value: 'history',
                      child: Text(tr('Historial', 'History')),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      enabled: data != null,
                      child: Text(
                        tr('Borrar conversación', 'Delete conversation'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              children: [
                if (busy) const LoadingBar(),
                Expanded(
                  child: ListView(
                    controller: scroll,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                    children: [
                      Text(
                        device
                            ? tr(
                                'Todo se procesa aquí, sin conexión. Revisa cada propuesta antes de crear la tarea.',
                                'Everything is processed here, offline. Review each proposal before creating the task.',
                              )
                            : widget.local
                            ? tr(
                                'El PC procesa la conversación. Solo se crea una tarea si la revisas y pulsas Crear tarea.',
                                'The PC processes the conversation. A task is only created if you review it and tap Create task.',
                              )
                            : tr(
                                'Vista previa de tus tareas sincronizadas. Los cambios se quedan en el borrador.',
                                'Preview of your synced tasks. Changes stay in the draft.',
                              ),
                        style: TextStyle(
                          color: context.lq.subtle,
                          fontSize: 14,
                        ),
                      ),
                      if (device &&
                          (widget.updateRevision != null ||
                              widget.nextLanguage != null))
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: FilledButton.tonalIcon(
                            icon: const Icon(Icons.system_update_alt),
                            onPressed: busy ? null : widget.manageModel,
                            label: Text(
                              widget.nextLanguage != null
                                  ? tr(
                                      'Actualizar IA · v${widget.nextLanguage}',
                                      'Update AI · v${widget.nextLanguage}',
                                    )
                                  : tr(
                                      'Actualizar IA · Datos v${widget.updateRevision}',
                                      'Update AI · Data v${widget.updateRevision}',
                                    ),
                            ),
                          ),
                        ),
                      if (data != null &&
                          messages.isEmpty &&
                          rows.isEmpty &&
                          pending == null &&
                          error == null) ...[
                        const SizedBox(height: 35),
                        Icon(
                          Icons.auto_awesome,
                          color: context.lq.lilac,
                          size: 43,
                        ),
                        const SizedBox(height: 20),
                        Text(
                          tr(
                            '¿Qué quieres organizar?',
                            'What do you want to organise?',
                          ),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          tr(
                            'Puedes dictar varias tareas, corregir una hora o pegar un texto largo.',
                            'You can dictate several tasks, correct a time or paste a long text. The assistant works in Spanish.',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: context.lq.subtle),
                        ),
                        const SizedBox(height: 24),
                        if (device)
                          example(
                            'Mañana tengo que regar las macetas a las seis y cuarto de la tarde.',
                          ),
                        if (!device)
                          example('Tengo que comprar pan mañana a las 18:00.'),
                        example(
                          'Si mañana no llueve, tengo que salir a correr a las 18:00.',
                        ),
                        example(
                          'Tengo que estudiar de 9:00 a 12:30 y llamar a Ana a las 17:00.',
                        ),
                        if (device && data?['expressions'] is Map)
                          example(
                            'Cuando digo modo cueva quiero decir estudiar matemáticas.',
                          ),
                      ],
                      if (device && messages.length > 2)
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: Text(
                            tr('Mensajes anteriores', 'Previous messages'),
                          ),
                          children: [
                            for (final m in messages.take(messages.length - 2))
                              ListTile(
                                title: Text(trData(m['role']!)),
                                subtitle: SelectableText(m['text']!),
                              ),
                          ],
                        ),
                      for (final m
                          in device && messages.length > 2
                              ? messages.skip(messages.length - 2)
                              : messages)
                        Align(
                          alignment: m['role'] == 'Tú'
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 640),
                            margin: const EdgeInsets.only(top: 16),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              color: m['role'] == 'Tú'
                                  ? context.lq.selected
                                  : context.lq.panelColor,
                            ),
                            child:
                                device &&
                                    m['role'] == 'Tú' &&
                                    m['text']!.length > 380
                                ? Material(
                                    type: MaterialType.transparency,
                                    child: ExpansionTile(
                                      tilePadding: EdgeInsets.zero,
                                      title: Text(
                                        m['text']!,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        tr(
                                          'Ver mensaje · ${m["text"]!.runes.length} caracteres',
                                          'See message · ${m["text"]!.runes.length} characters',
                                        ),
                                        style: TextStyle(
                                          color: context.lq.lilac,
                                          fontSize: 12,
                                        ),
                                      ),
                                      children: [SelectableText(m['text']!)],
                                    ),
                                  )
                                : Semantics(
                                    // Dice quién habla y lee la respuesta
                                    // nueva en cuanto llega.
                                    container: true,
                                    liveRegion:
                                        m['role'] != 'Tú' &&
                                        identical(m, messages.last),
                                    label:
                                        '${m['role'] == 'Tú' ? tr('Tú', 'You') : 'LifeQuest'}: ${m['text']}',
                                    child: ExcludeSemantics(
                                      child: SelectableText(
                                        m['text']!,
                                        style: const TextStyle(height: 1.45),
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      if (expressionPrompt != null)
                        expressionActions(expressionPrompt!),
                      if (pending != null)
                        Panel(
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                tr(
                                  'Propuesta para ${pending!["before"]?["title"] ?? pending!["id"]}',
                                  'Proposal for ${pending!["before"]?["title"] ?? pending!["id"]}',
                                ),
                              ),
                              Text(
                                '${pending!["effective"]} · ${pending!["patch"]}',
                              ),
                              Wrap(
                                spacing: 8,
                                children: [
                                  FilledButton(
                                    onPressed: busy
                                        ? null
                                        : () => send('confirma'),
                                    child: Text(
                                      tr(
                                        'Aceptar en borrador',
                                        'Accept in draft',
                                      ),
                                    ),
                                  ),
                                  OutlinedButton(
                                    onPressed: busy
                                        ? null
                                        : () => send('descarta'),
                                    child: Text(tr('Descartar', 'Discard')),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      if (rows.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        Text(
                          tr(
                            'Borradores · ${rows.length}',
                            'Drafts · ${rows.length}',
                          ),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        ...rows.map(draftCard),
                        const SizedBox(height: 14),
                        if (widget.local) selection(rows),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final s in [
                              '¿Qué me queda por decidir?',
                              '¿Hay algún solapamiento?',
                              'Hazme un resumen',
                            ])
                              ActionChip(
                                label: Text(s),
                                onPressed: busy ? null : () => send(s),
                              ),
                          ],
                        ),
                      ],
                      if (!device && data != null)
                        ExpansionTile(
                          title: Text(
                            tr('Detalles técnicos', 'Technical details'),
                            style: TextStyle(
                              fontSize: 13,
                              color: context.lq.subtle,
                            ),
                          ),
                          children: [
                            SelectableText(
                              const JsonEncoder.withIndent('  ').convert(data),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      if (data == null && !busy && error == null)
                        FilledButton(
                          onPressed: () => load(fresh: true),
                          child: Text(
                            tr('Iniciar conversación', 'Start conversation'),
                          ),
                        ),
                    ],
                  ),
                ),
                if (error != null)
                  Announce(
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: compact
                            ? max(0.0, min(40.0, available - (tiny ? 72 : 136)))
                            : available * .21,
                      ),
                      child: SingleChildScrollView(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  error!,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: busy ? null : () => load(),
                                child: Text(tr('Actualizar', 'Refresh')),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: compact
                      ? const EdgeInsets.symmetric(horizontal: 12, vertical: 3)
                      : const EdgeInsets.fromLTRB(16, 8, 12, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          focusNode: focus,
                          controller: input,
                          minLines: 1,
                          maxLines: compact ? 2 : 5,
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.newline,
                          maxLength: limit,
                          maxLengthEnforcement: MaxLengthEnforcement.none,
                          buildCounter:
                              (
                                context, {
                                required currentLength,
                                required isFocused,
                                required maxLength,
                              }) {
                                final n = input.text.runes.length;
                                if (compact) return null;
                                return Text(
                                  '$n / 16.000',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: n > limit
                                        ? Theme.of(context).colorScheme.error
                                        : context.lq.subtle,
                                  ),
                                );
                              },
                          decoration: InputDecoration(
                            isDense: compact,
                            constraints: compact
                                ? const BoxConstraints(maxHeight: 58)
                                : null,
                            contentPadding: compact
                                ? const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  )
                                : null,
                            hintText: expressionPrompt?['phase'] == 'ask'
                                ? tr(
                                    '¿Qué significa para ti?',
                                    'What does it mean to you?',
                                  )
                                : tr(
                                    'Dime qué tienes en mente…',
                                    'Tell me what you have in mind (in Spanish)…',
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: busy || data == null ? null : () => send(),
                        icon: const Icon(Icons.arrow_upward_rounded),
                        tooltip: tr('Enviar', 'Send'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
