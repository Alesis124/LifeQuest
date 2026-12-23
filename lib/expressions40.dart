import 'dart:convert';

import 'package:flutter/services.dart' show MethodChannel;
import 'package:material_ui/material_ui.dart';

import 'style.dart';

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
          error =
              'No se pudo consultar el vocabulario. Vuelve a pulsar Incluidas.';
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
          throw const FormatException(
            'Esta expresión ya existe. Toca la entrada para cambiarla.',
          );
        final raw = await widget.engine.invokeMethod<String>(
          'local',
          jsonEncode({'op': 'validate', 'alias': a, 'meaning': b}),
        );
        if (jsonDecode(raw!)['valid'] != true)
          throw const FormatException(
            'Usa una acción como «estudiar matemáticas» o un objeto como «mi bici». Evita fechas, condiciones y medicación.',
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
          () => error = 'No se pudo guardar el cambio. Vuelve a intentarlo.',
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
          tooltip: 'Página anterior',
          icon: const Icon(Icons.chevron_left),
          onPressed: current == 0 ? null : () => go(current - 1),
        ),
        Text('${current + 1} de ${last + 1}'),
        IconButton(
          tooltip: 'Página siguiente',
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
      title: const Text('Mis expresiones'),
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
                    label: Text(value ? 'Incluidas' : 'Personales'),
                    selected: builtIn == value,
                    showCheckmark: false,
                    onSelected: canEdit ? (_) => switchList(value) : null,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              builtIn
                  ? 'Busca por expresión, significado o tema. Las que guardes en Personales tienen prioridad.'
                  : 'Solo en este perfil y móvil. Puedes enseñarme tus expresiones también desde el chat.',
              style: subtle,
            ),
            const SizedBox(height: 14),
            if (loading) const LinearProgressIndicator(),
            if (!builtIn && !form)
              OutlinedButton.icon(
                onPressed: canEdit ? () => edit() : null,
                icon: const Icon(Icons.add),
                label: const Text('Añadir expresión'),
              ),
            if (!builtIn && form) ...[
              TextField(
                key: fieldKey,
                controller: phrase,
                enabled: !saving,
                maxLength: 62,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Cuando digo',
                  hintText: 'modo cueva',
                ),
              ),
              TextField(
                controller: action,
                enabled: !saving,
                maxLength: 62,
                decoration: const InputDecoration(
                  labelText: 'Quiero decir',
                  hintText: 'estudiar matemáticas',
                ),
              ),
              FilledButton.icon(
                onPressed: saving ? null : () => change(),
                icon: Icon(editing == null ? Icons.add : Icons.check),
                label: Text(
                  editing == null ? 'Guardar expresión' : 'Guardar cambios',
                ),
              ),
              if (words.isNotEmpty)
                TextButton(
                  onPressed: saving ? null : () => setState(stopEditing),
                  child: Text(
                    editing == null ? 'Cancelar' : 'Cancelar edición',
                  ),
                ),
            ],
            if (error != null)
              Semantics(
                liveRegion: true,
                child: Text(error!, style: TextStyle(color: context.lq.gold)),
              ),
            if (builtIn && !loading && included != null && catalog.isEmpty)
              const Text(
                'En Gestionar modelo puedes descargar el paquete de lenguaje. Tus expresiones personales se conservan.',
              ),
            if (catalog.isNotEmpty && (builtIn || !form || error != null)) ...[
              const SizedBox(height: 12),
              TextField(
                key: listKey,
                controller: query,
                enabled: canEdit,
                onChanged: (_) => setState(() => page = 0),
                decoration: InputDecoration(
                  labelText: 'Buscar expresión',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: query.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Limpiar búsqueda',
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
                    ? 'Sin coincidencias'
                    : search.isEmpty
                    ? '${rows.length} ${rows.length == 1 ? "expresión" : "expresiones"}'
                    : '${rows.length} de ${catalog.length} expresiones',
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
                          tooltip: 'Eliminar ${entry.name}',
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
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}

Future<void> about40(BuildContext context) => showDialog<void>(
  context: context,
  builder: (c) => AlertDialog(
    title: const Text('LifeQuest IA'),
    scrollable: true,
    content: const SelectableText(
      'Pega o dicta hasta 16.000 caracteres. La conversación se procesa en el dispositivo. Para dictar sin red, tu teclado también debe admitir dictado sin conexión.\n\nPrueba «¿Qué significa escampar?» o «Busca en mi borrador algo sobre ejercicio». Para enseñarme tu vocabulario, escribe «Cuando digo modo cueva quiero decir estudiar matemáticas». Si te pregunto por una expresión de tu tarea, dime qué significa. Elige «Recordar» para guardarla, «Solo esta vez» para usarla en ese mensaje o «Cancelar» para dejarla fuera. Descarga el lenguaje en Gestionar modelo para consultar las expresiones incluidas y recibir nuevas versiones sin perder las tuyas. En Personales, toca una entrada para editarla o usa la papelera para borrarla. «Solo esta vez» no guarda el significado en el diccionario. La explicación queda en el historial hasta que borres la conversación. Borrar el chat conserva las entradas de Mis expresiones. Para mover el horario de una propuesta, prueba «Mejor media hora después». Si hay dos actividades, puedes decir «La segunda media hora más tarde».\n\nLas condiciones quedan pendientes. Una tarea solo se guarda al confirmar en el editor. Los intervalos y las duraciones se conservan en el título.\n\nEl diccionario es una selección de Wikcionario en español, de sus colaboradores. Extracción de Kaikki mediante Wiktextract, con selección, normalización e índice local bajo CC BY-SA 4.0.\nhttps://es.wiktionary.org\nhttps://kaikki.org\nhttps://creativecommons.org/licenses/by-sa/4.0/\n\nModelo semántico de sentence-transformers, paraphrase-multilingual-MiniLM-L12-v2, Apache 2.0.',
      style: TextStyle(fontSize: 14, height: 1.45),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(c),
        child: const Text('Cerrar'),
      ),
    ],
  ),
);
