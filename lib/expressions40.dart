import 'a11y.dart';
import 'dart:convert';

import 'package:flutter/services.dart' show MethodChannel;
import 'package:material_ui/material_ui.dart';

import 'style.dart';
import 'i18n.dart';

class Expressions40 extends StatefulWidget {
  final Map<String, String> initial;
  final Future<bool> Function(Map<String, String>) save;
  final MethodChannel engine;
  const Expressions40({
    super.key,
    required this.initial,
    required this.save,
    required this.engine,
  });
  @override
  State<Expressions40> createState() => _Expressions40State();
}

String _clean(String text) =>
    text.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');

String _fold(String text) {
  const accented = 'áéíóúü';
  return _clean(text)
      .replaceAllMapped(
        RegExp('[áéíóúü]'),
        (m) => 'aeiouu'[accented.indexOf(m[0]!)],
      )
      .replaceAll(RegExp('[\u0301\u0308]'), '');
}

class _Entry {
  final String name, meaning, group;
  late final String search = _fold('$name $meaning $group');
  _Entry(this.name, this.meaning, [this.group = '']);
}

class _Expressions40State extends State<Expressions40> {
  final phrase = TextEditingController(), action = TextEditingController();
  late Map<String, String> words = Map.of(widget.initial);
  final query = TextEditingController();
  late List<_Entry> mine = _personal();
  List<_Entry>? included;
  bool saving = false, builtIn = false, loading = false;
  late bool form = words.isEmpty;
  static const pageSize = 12;
  int page = 0;
  final listKey = GlobalKey();

  List<_Entry> _personal() =>
      [for (final item in words.entries) _Entry(item.key, item.value)]
        ..sort((a, b) => a.name.compareTo(b.name));

  void reveal(GlobalKey at) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && at.currentContext != null) {
        Scrollable.ensureVisible(at.currentContext!);
      }
    });
  }

  Future<void> switchList(bool catalog) async {
    if (saving || loading || catalog == builtIn) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      query.clear();
      page = 0;
      builtIn = catalog;
      error = null;
      loading = catalog && included == null;
    });
    if (!loading) return;
    try {
      final raw = await widget.engine.invokeMethod<String>(
        'local',
        jsonEncode({'op': 'catalog'}),
      );
      final groups = jsonDecode(raw!)['groups'] as Map;
      final rows = [
        for (final section in groups.entries)
          for (final e in (section.value as Map).entries)
            _Entry(e.key as String, e.value as String, section.key as String),
      ]..sort((a, b) => a.name.compareTo(b.name));
      if (mounted) setState(() => included = rows);
    } catch (_) {
      if (mounted)
        setState(() {
          builtIn = false;
          error = tr(
            'No se pudo consultar el vocabulario. Vuelve a pulsar Incluidas.',
            'Could not read the vocabulary. Tap Included again.',
          );
        });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void edit([_Entry? entry]) {
    setState(() {
      form = true;
      editing = entry?.name;
      phrase.text = entry?.name ?? '';
      action.text = entry?.meaning ?? '';
      error = null;
    });
    reveal(fieldKey);
  }

  void stopEditing() {
    editing = null;
    form = words.isEmpty;
    phrase.clear();
    action.clear();
    error = null;
  }

  final fieldKey = GlobalKey();
  String? error, editing;
  @override
  void dispose() {
    query.dispose();
    phrase.dispose();
    action.dispose();
    super.dispose();
  }

  Future<void> change([String? remove]) async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    final updated = Map.of(words);
    try {
      if (remove != null) {
        updated.remove(remove);
      } else {
        final a = _clean(phrase.text), b = _clean(action.text);
        if (editing != null) updated.remove(editing);
        final cleanKey = _fold(a);
        if (updated.keys.any((word) => _fold(word) == cleanKey))
          throw FormatException(
            tr(
              'Esta expresión ya existe. Toca la entrada para cambiarla.',
              'This expression already exists. Tap the entry to change it.',
            ),
          );
        final raw = await widget.engine.invokeMethod<String>(
          'local',
          jsonEncode({'op': 'validate', 'alias': a, 'meaning': b}),
        );
        if (jsonDecode(raw!)['valid'] != true)
          throw FormatException(
            tr(
              'Usa una acción como «estudiar matemáticas» o un objeto como «mi bici». Evita fechas, condiciones y medicación.',
              'Use an action such as «estudiar matemáticas» or an object such as «mi bici», in Spanish. Avoid dates, conditions and medication.',
            ),
          );
        updated[a] = b;
      }
      if (!await widget.save(updated)) throw StateError('Storage');
      if (!mounted) return;
      setState(() {
        words = updated;
        mine = _personal();
        stopEditing();
        if (remove == null) {
          page = 0;
          query.clear();
        }
      });
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted)
        setState(
          () => error = tr(
            'No se pudo guardar el cambio. Vuelve a intentarlo.',
            'Could not save the change. Try again.',
          ),
        );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget pager(int current, int last) {
    void go(int index) {
      setState(() => page = index);
      reveal(listKey);
    }

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        IconButton(
          tooltip: tr('Página anterior', 'Previous page'),
          icon: const Icon(Icons.chevron_left),
          onPressed: current == 0 ? null : () => go(current - 1),
        ),
        Text(
          tr('${current + 1} de ${last + 1}', '${current + 1} of ${last + 1}'),
        ),
        IconButton(
          tooltip: tr('Página siguiente', 'Next page'),
          icon: const Icon(Icons.chevron_right),
          onPressed: current == last ? null : () => go(current + 1),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = builtIn ? (included ?? const <_Entry>[]) : mine;
    final search = _fold(query.text);
    final rows = search.isEmpty
        ? catalog
        : catalog.where((e) => e.search.contains(search)).toList();
    final last = rows.isEmpty ? 0 : (rows.length - 1) ~/ pageSize;
    final current = page.clamp(0, last);
    final canEdit = !saving && !loading;
    final subtle = TextStyle(color: context.lq.subtle, fontSize: 14);
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      title: Text(tr('Mis expresiones', 'My expressions')),
      scrollable: true,
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final value in [false, true])
                  ChoiceChip(
                    label: Text(
                      value
                          ? tr('Incluidas', 'Included')
                          : tr('Personales', 'Personal'),
                    ),
                    selected: builtIn == value,
                    showCheckmark: false,
                    onSelected: canEdit ? (_) => switchList(value) : null,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              builtIn
                  ? tr(
                      'Busca por expresión, significado o tema. Las que guardes en Personales tienen prioridad.',
                      'Search by expression, meaning or topic. The ones you save in Personal take priority.',
                    )
                  : tr(
                      'Solo en este perfil y móvil. Puedes enseñarme tus expresiones también desde el chat.',
                      'Only on this profile and phone. You can also teach me your expressions from the chat.',
                    ),
              style: subtle,
            ),
            const SizedBox(height: 14),
            if (loading) const LoadingBar(),
            if (!builtIn && !form)
              OutlinedButton.icon(
                onPressed: canEdit ? () => edit() : null,
                icon: const Icon(Icons.add),
                label: Text(tr('Añadir expresión', 'Add expression')),
              ),
            if (!builtIn && form) ...[
              TextField(
                key: fieldKey,
                controller: phrase,
                enabled: !saving,
                maxLength: 62,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: tr('Cuando digo', 'When I say'),
                  hintText: 'modo cueva',
                ),
              ),
              TextField(
                controller: action,
                enabled: !saving,
                maxLength: 62,
                decoration: InputDecoration(
                  labelText: tr('Quiero decir', 'I mean'),
                  hintText: 'estudiar matemáticas',
                ),
              ),
              FilledButton.icon(
                onPressed: saving ? null : () => change(),
                icon: Icon(editing == null ? Icons.add : Icons.check),
                label: Text(
                  editing == null
                      ? tr('Guardar expresión', 'Save expression')
                      : tr('Guardar cambios', 'Save changes'),
                ),
              ),
              if (words.isNotEmpty)
                TextButton(
                  onPressed: saving ? null : () => setState(stopEditing),
                  child: Text(
                    editing == null
                        ? tr('Cancelar', 'Cancel')
                        : tr('Cancelar edición', 'Cancel editing'),
                  ),
                ),
            ],
            if (error != null)
              Semantics(
                liveRegion: true,
                child: Text(error!, style: TextStyle(color: context.lq.gold)),
              ),
            if (builtIn && !loading && included != null && catalog.isEmpty)
              Text(
                tr(
                  'En Gestionar modelo puedes descargar el paquete de lenguaje. Tus expresiones personales se conservan.',
                  'In Manage model you can download the language pack. Your personal expressions are kept.',
                ),
              ),
            if (catalog.isNotEmpty && (builtIn || !form || error != null)) ...[
              const SizedBox(height: 12),
              TextField(
                key: listKey,
                controller: query,
                enabled: canEdit,
                onChanged: (_) => setState(() => page = 0),
                decoration: InputDecoration(
                  labelText: tr('Buscar expresión', 'Search expression'),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: query.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: tr('Limpiar búsqueda', 'Clear search'),
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() {
                            query.clear();
                            page = 0;
                          }),
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                rows.isEmpty
                    ? tr('Sin coincidencias', 'No matches')
                    : search.isEmpty
                    ? '${rows.length} ${rows.length == 1 ? tr("expresión", "expression") : tr("expresiones", "expressions")}'
                    : tr(
                        '${rows.length} de ${catalog.length} expresiones',
                        '${rows.length} of ${catalog.length} expressions',
                      ),
                style: subtle,
              ),
              if (last > 0) pager(current, last),
              for (final entry in rows.skip(current * pageSize).take(pageSize))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.name),
                  subtitle: Text(
                    builtIn
                        ? '${entry.meaning}\n${entry.group}'
                        : entry.meaning,
                  ),
                  onTap: builtIn || !canEdit ? null : () => edit(entry),
                  trailing: builtIn
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: tr(
                            'Eliminar ${entry.name}',
                            'Delete ${entry.name}',
                          ),
                          onPressed: canEdit ? () => change(entry.name) : null,
                        ),
                ),
              if (last > 0) pager(current, last),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: Text(tr('Cerrar', 'Close')),
        ),
      ],
    );
  }
}

Future<void> about40(BuildContext context) => showDialog<void>(
  context: context,
  builder: (c) => AlertDialog(
    title: Text(tr('LifeQuest IA', 'LifeQuest AI')),
    scrollable: true,
    content: SelectableText(
      tr(
        'Pega o dicta hasta 16.000 caracteres. La conversación se procesa en el dispositivo. Para dictar sin red, tu teclado también debe admitir dictado sin conexión.\n\nPrueba «¿Qué significa escampar?» o «Busca en mi borrador algo sobre ejercicio». Para enseñarme tu vocabulario, escribe «Cuando digo modo cueva quiero decir estudiar matemáticas». Si te pregunto por una expresión de tu tarea, dime qué significa. Elige «Recordar» para guardarla, «Solo esta vez» para usarla en ese mensaje o «Cancelar» para dejarla fuera. Descarga el lenguaje en Gestionar modelo para consultar las expresiones incluidas y recibir nuevas versiones sin perder las tuyas. En Personales, toca una entrada para editarla o usa la papelera para borrarla. «Solo esta vez» no guarda el significado en el diccionario. La explicación queda en el historial hasta que borres la conversación. Borrar el chat conserva las entradas de Mis expresiones. Para mover el horario de una propuesta, prueba «Mejor media hora después». Si hay dos actividades, puedes decir «La segunda media hora más tarde».\n\nLas condiciones quedan pendientes. Una tarea solo se guarda al confirmar en el editor. Los intervalos y las duraciones se conservan en el título.\n\nEl diccionario es una selección de Wikcionario en español, de sus colaboradores. Extracción de Kaikki mediante Wiktextract, con selección, normalización e índice local bajo CC BY-SA 4.0.\nhttps://es.wiktionary.org\nhttps://kaikki.org\nhttps://creativecommons.org/licenses/by-sa/4.0/\n\nModelo semántico de sentence-transformers, paraphrase-multilingual-MiniLM-L12-v2, Apache 2.0.',
        'This assistant understands and answers in Spanish. For English, choose it in Language.\n\nPaste or dictate up to 16,000 characters. The conversation is processed on the device. To dictate without a network, your keyboard must also support offline dictation.\n\nTry «¿Qué significa escampar?» or «Busca en mi borrador algo sobre ejercicio». To teach me your vocabulary, write «Cuando digo modo cueva quiero decir estudiar matemáticas». If I ask you about an expression in your task, tell me what it means. Choose «Recordar» to save it, «Solo esta vez» to use it in that message or «Cancelar» to leave it out. Download the language pack in Manage model to look up the included expressions and receive new versions without losing yours. In Personal, tap an entry to edit it or use the bin to delete it. «Solo esta vez» does not save the meaning in the dictionary. The explanation stays in the history until you delete the conversation. Deleting the chat keeps the entries in My expressions. To move the time of a proposal, try «Mejor media hora después». If there are two activities, you can say «La segunda media hora más tarde».\n\nConditions remain pending. A task is only saved when you confirm it in the editor. Intervals and durations are kept in the title.\n\nThe dictionary is a selection from the Spanish Wiktionary, by its contributors. Extracted by Kaikki using Wiktextract, with selection, normalisation and local index under CC BY-SA 4.0.\nhttps://es.wiktionary.org\nhttps://kaikki.org\nhttps://creativecommons.org/licenses/by-sa/4.0/\n\nSemantic model from sentence-transformers, paraphrase-multilingual-MiniLM-L12-v2, Apache 2.0.',
      ),
      style: TextStyle(fontSize: 14, height: 1.45),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(c),
        child: Text(tr('Cerrar', 'Close')),
      ),
    ],
  ),
);
