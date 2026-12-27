import 'motion.dart';

import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import 'note_data.dart';
import 'note_share.dart';
import 'package:share_plus/share_plus.dart';
import 'note_draw.dart';
import 'style.dart';
import 'phone.dart';
import 'i18n.dart';

const _icons = [
  Icons.text_fields_rounded,
  Icons.checklist_rounded,
  Icons.mic_none_rounded,
  Icons.gesture_rounded,
  Icons.image_outlined,
];
List<Color> _noteColors(BuildContext context) => [
  context.lq.lilac,
  context.lq.mint,
  context.lq.gold,
  context.lq.light ? const Color(0xffa6316a) : const Color(0xfffba6d0),
  context.lq.light ? const Color(0xff235ca4) : const Color(0xff9ec7ff),
];
String _duration(int s) =>
    '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
String _count(int n) => n == 1
    ? tr('1 elemento marcado', '1 ticked item')
    : tr('$n elementos marcados', '$n ticked items');
Future<void> discardMedia(String path) async {
  if (androidPhone) {
    try {
      await phone.invokeMethod('dropMedia', path);
    } catch (_) {}
  }
}

class NoteImage extends StatefulWidget {
  final String id;
  final bool full;
  const NoteImage(this.id, {super.key, this.full = false});
  @override
  State<NoteImage> createState() => _ImageState();
}

class _ImageState extends State<NoteImage> {
  late final bytes = phone.invokeMethod<Uint8List>('image', widget.id);
  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: bytes,
    builder: (c, s) {
      final missing = Text(
        tr(
          'Imagen no disponible en este dispositivo.',
          'Image not available on this device.',
        ),
        style: TextStyle(color: context.lq.subtle),
      );
      if (s.hasError) return missing;
      if (s.connectionState == ConnectionState.done && !s.hasData)
        return missing;
      if (!s.hasData)
        return const SizedBox(
          height: 80,
          child: Center(child: Icon(Icons.image_outlined)),
        );
      return ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Image.memory(
          s.data!,
          semanticLabel: tr(
            'Imagen adjunta a la nota',
            'Image attached to the note',
          ),
          width: double.infinity,
          height: widget.full ? null : 135,
          fit: widget.full ? BoxFit.contain : BoxFit.cover,
          cacheWidth: widget.full ? null : 480,
          errorBuilder: (_, _, _) => missing,
        ),
      );
    },
  );
}

class NotesBoard extends StatelessWidget {
  final List<String> notes;
  final TextEditingController search;
  final ValueChanged<String> filter;
  final void Function(int?, NoteKind) open;
  final void Function(int, Memo) update;
  final ValueChanged<int> remove;
  final ValueChanged<Memo>? template;
  const NotesBoard({
    super.key,
    required this.notes,
    required this.search,
    required this.filter,
    required this.open,
    required this.update,
    required this.remove,
    this.template,
  });

  Future<void> chooseTemplate(BuildContext context) async {
    final memo = await showModalBottomSheet<Memo>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final (name, make) in noteTemplates)
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(name),
                onTap: () => Navigator.pop(c, make()),
              ),
          ],
        ),
      ),
    );
    if (memo != null) template?.call(memo);
  }

  Widget card(BuildContext context, int index, Memo m) {
    final pending = m.lines.where((l) => !l.done).toList();
    final count = m.checked;
    final type = m.photo != null
        ? 4
        : m.ink.isNotEmpty
        ? 3
        : m.voice != null
        ? 2
        : m.checklist
        ? 1
        : 0;
    final color = _noteColors(context)[type];
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Color.alphaBlend(
          color.withValues(alpha: .055),
          context.lq.panelColor,
        ),
        border: Border.all(color: m.pinned ? color : context.lq.line),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Semantics(
          container: true,
          button: true,
          label: tr(
            'Abrir nota de ${noteLabels[type].toLowerCase()}${m.pinned ? ", fijada" : ""}',
            'Open ${noteLabels[type].toLowerCase()} note${m.pinned ? ", pinned" : ""}',
          ),
          child: InkWell(
            onTap: () => open(index, NoteKind.text),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(13, 5, 8, 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(_icons[type], size: 18, color: color),
                      const Spacer(),
                      IconButton(
                        tooltip: m.pinned
                            ? tr('Desfijar', 'Unpin')
                            : tr('Fijar', 'Pin'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          m.pinned = !m.pinned;
                          update(index, m);
                        },
                        icon: Pulse(
                          value: m.pinned,
                          highlight: m.pinned,
                          burst: true,
                          child: Icon(
                            m.pinned ? Icons.push_pin : Icons.push_pin_outlined,
                            color: m.pinned
                                ? context.lq.gold
                                : context.lq.subtle,
                            size: 18,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: tr('Eliminar nota', 'Delete note'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => remove(index),
                        icon: Icon(
                          Icons.delete_outline,
                          size: 19,
                          color: context.lq.subtle,
                        ),
                      ),
                    ],
                  ),
                  if (m.photo != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10, right: 5),
                      child: NoteImage(m.photo!, key: ValueKey(m.photo)),
                    ),
                  if (m.ink.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10, right: 5),
                      child: Sketch(m.ink),
                    ),
                  if (m.empty) Text(tr('Nota vacía', 'Empty note')),
                  if (m.title.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Text(
                        m.title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  if (m.body.isNotEmpty)
                    Text(
                      m.body,
                      maxLines: 7,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(height: 1.45),
                    ),
                  if (m.voice != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Icon(
                            Icons.play_circle_outline,
                            color: context.lq.gold,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text('Audio · ${_duration(m.duration)}'),
                          ),
                        ],
                      ),
                    ),
                  // Solo la casilla marca. Tocar el texto abre la nota.
                  for (final row in pending.take(5))
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 36,
                          height: 40,
                          child: Checkbox(
                            semanticLabel: row.text,
                            value: row.done,
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            onChanged: (_) {
                              row.done = true;
                              update(index, m);
                            },
                          ),
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 10, bottom: 6),
                            child: Text(
                              row.text,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (pending.length > 5)
                    Text(
                      tr(
                        'Y ${pending.length - 5} más',
                        'And ${pending.length - 5} more',
                      ),
                      style: TextStyle(color: context.lq.subtle),
                    ),
                  if (count > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 9),
                      child: Text(
                        _count(count),
                        style: TextStyle(color: context.lq.mint, fontSize: 13),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = search.text;
    final entries = notes.asMap().map((i, n) => MapEntry(i, Memo.read(n)));
    final ids = entries.keys.where((i) => entries[i]!.matches(query)).toList()
      ..sort(
        (i, j) => entries[i]!.pinned == entries[j]!.pinned
            ? j.compareTo(i)
            : entries[i]!.pinned
            ? -1
            : 1,
      );
    final tags = {for (final m in entries.values) ...tagsOf(m)}.toList()
      ..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: search,
          onChanged: filter,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: tr('Buscar en las notas', 'Search notes'),
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    tooltip: tr('Limpiar búsqueda', 'Clear search'),
                    onPressed: () {
                      search.clear();
                      filter('');
                    },
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
        if (tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final tag in tags.take(12))
                  FilterChip(
                    label: Text('#$tag'),
                    selected: noteKey(query) == noteKey('#$tag'),
                    onSelected: (on) {
                      search.text = on ? '#$tag' : '';
                      filter(search.text);
                    },
                  ),
              ],
            ),
          ),
        const SizedBox(height: 17),
        LayoutBuilder(
          builder: (c, b) {
            final w =
                b.maxWidth /
                (MediaQuery.textScalerOf(context).scale(13) > 16 ? 3 : 5);
            return Wrap(
              alignment: WrapAlignment.spaceAround,
              runSpacing: 10,
              children: [
                for (final k in NoteKind.values)
                  if (androidPhone ||
                      (k != NoteKind.audio && k != NoteKind.image))
                    SizedBox(
                      width: w.clamp(52, 104),
                      child: MergeSemantics(
                        child: Semantics(
                          button: true,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => open(null, k),
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(11),
                                  decoration: BoxDecoration(
                                    color: _noteColors(
                                      context,
                                    )[k.index].withValues(alpha: .13),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Icon(
                                    _icons[k.index],
                                    size: 24,
                                    color: _noteColors(context)[k.index],
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  noteLabels[k.index],
                                  semanticsLabel: tr(
                                    'Crear nota de ${noteLabels[k.index].toLowerCase()}',
                                    'Create ${noteLabels[k.index].toLowerCase()} note',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
              ],
            );
          },
        ),
        if (template != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Center(
              child: TextButton.icon(
                onPressed: () => chooseTemplate(context),
                icon: const Icon(Icons.dashboard_customize_outlined),
                label: Text(tr('Plantillas', 'Templates')),
              ),
            ),
          ),
        const SizedBox(height: 24),
        if (ids.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 30),
            child: Column(
              children: [
                Icon(
                  notes.isEmpty
                      ? Icons.sticky_note_2_outlined
                      : Icons.search_off_rounded,
                  size: 44,
                  color: context.lq.lilac,
                ),
                const SizedBox(height: 14),
                Text(
                  notes.isEmpty
                      ? tr(
                          'Tu primera nota empieza aquí',
                          'Your first note starts here',
                        )
                      : tr('Sin coincidencias.', 'No matches.'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  notes.isEmpty
                      ? tr(
                          'Elige un formato o pulsa + para escribir.',
                          'Choose a format or tap + to write.',
                        )
                      : tr(
                          'Prueba otra palabra del título, texto o lista.',
                          'Try another word from the title, text or list.',
                        ),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.lq.subtle),
                ),
              ],
            ),
          ),
        LayoutBuilder(
          builder: (context, b) {
            final cols =
                b.maxWidth >= 330 &&
                    MediaQuery.textScalerOf(context).scale(14) <= 17
                ? 2
                : 1;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int k = 0; k < cols; k++) ...[
                  if (k != 0) const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      children: [
                        for (int j = k; j < ids.length; j += cols)
                          card(context, ids[j], entries[ids[j]]!),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class MemoPage extends StatefulWidget {
  final String? original;
  final NoteKind kind;
  final Future<void> Function(String?) onSave;
  const MemoPage({
    super.key,
    this.original,
    required this.kind,
    required this.onSave,
  });
  @override
  State<MemoPage> createState() => _EditorState();
}

class _EditorState extends State<MemoPage> with WidgetsBindingObserver {
  late final note = Memo.read(widget.original ?? '');
  String? _stored;
  Future<bool>? _writing;
  Timer? _delay, _deadline;
  int _revision = 0;
  bool _failed = false, _leaving = false;

  void changed({bool now = false}) {
    _revision++;
    _delay?.cancel();
    if (now) {
      unawaited(flush());
    } else {
      _delay = Timer(const Duration(milliseconds: 260), flush);
      // Continuous typing still reaches storage at least once per burst.
      _deadline ??= Timer(const Duration(seconds: 1), flush);
    }
  }

  void edit(VoidCallback action) {
    if (_leaving) return;
    setState(action);
    changed(now: true);
  }

  Future<bool> flush() {
    _delay?.cancel();
    _deadline?.cancel();
    _deadline = null;
    return _writing ??= _saveLatest().whenComplete(() => _writing = null);
  }

  Future<bool> _saveLatest() async {
    while (mounted) {
      final revision = _revision;
      final text = note.empty && widget.original == null ? null : note.encode();
      if (!_failed && text == _stored) return true;
      try {
        await widget.onSave(text);
        _stored = text;
        if (_failed && mounted) setState(() => _failed = false);
      } catch (_) {
        if (mounted) setState(() => _failed = true);
        return false;
      }
      if (revision == _revision) return true;
    }
    return false;
  }

  bool expanded = false, recording = false, playing = false, waiting = false;
  int seconds = 0;

  Timer? timer, playTimer;
  NoteLine? focused;
  final _fields = <NoteLine, (TextEditingController, FocusNode)>{};
  (TextEditingController, FocusNode) _field(NoteLine line) =>
      _fields.putIfAbsent(
        line,
        () => (TextEditingController(text: line.text), FocusNode()),
      );
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.kind == NoteKind.list) {
      note.checklist = true;
      addRow();
    }
    _stored = widget.original == null ? null : note.encode();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.kind == NoteKind.drawing) draw();
      if (widget.kind == NoteKind.image) picture();
      if (widget.kind == NoteKind.audio) record();
    });
  }

  void addRow() {
    focused = NoteLine('');
    note.lines.add(focused!);
  }

  /// Parte una fila en varias (Enter en mitad del texto o pegar varias
  /// líneas) sin cerrar el teclado, como en Keep.
  void _split(NoteLine line, List<String> parts) {
    final index = note.lines.indexOf(line);
    if (index < 0 || _leaving) return;
    line.text = parts.first;
    _field(line).$1.text = parts.first;
    final added = [for (final p in parts.skip(1)) NoteLine(p, line.done)];
    edit(() {
      note.lines.insertAll(index + 1, added);
      focused = added.last;
    });
    final (controller, node) = _field(added.last);
    controller.selection = const TextSelection.collapsed(offset: 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) node.requestFocus();
    });
  }

  void _enter(NoteLine line) {
    final value = _field(line).$1.value;
    final text = value.text;
    final selection = value.selection;
    final from = selection.isValid ? selection.start : text.length;
    final to = selection.isValid ? selection.end : text.length;
    _split(line, [text.substring(0, from), text.substring(to)]);
  }

  void _typed(NoteLine line, String value) {
    // Algunos teclados insertan el salto de línea en vez de enviar la acción.
    if (value.contains('\n')) {
      _split(line, value.split('\n'));
      return;
    }
    line.text = value;
    changed();
  }

  void _appendRow() {
    setState(addRow);
    final node = _field(focused!).$2;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) node.requestFocus();
    });
  }

  /// Mueve una fila pendiente. Las marcadas conservan su sitio.
  void _move(int from, int to) {
    final pending = note.lines.where((x) => !x.done).toList();
    if (from < 0 || from >= pending.length) return;
    pending.insert(to.clamp(0, pending.length - 1), pending.removeAt(from));
    edit(() {
      var next = 0;
      note.lines = [
        for (final line in note.lines) line.done ? line : pending[next++],
      ];
    });
  }

  /// Filas quitadas mientras la nota está abierta, para poder recuperarlas.
  final _removed = <(NoteLine, int)>[];

  void _remove(NoteLine line) {
    final index = note.lines.indexOf(line);
    if (index < 0 || _leaving) return;
    final written = line.text.trim().isNotEmpty;
    edit(() {
      note.lines.removeAt(index);
      if (focused == line) focused = null;
      if (written) _removed.add((line, index));
    });
    if (!written) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(tr('Elemento eliminado', 'Item deleted')),
          persist: false,
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: tr('Deshacer', 'Undo'),
            onPressed: _restore,
          ),
        ),
      );
  }

  void _restore() {
    if (!mounted || _leaving || _removed.isEmpty) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final (line, index) = _removed.removeLast();
    edit(() {
      note.lines.insert(index.clamp(0, note.lines.length), line);
      if (line.done) expanded = true;
    });
  }

  void message(String s) {
    if (mounted)
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(flush());
      if (recording && !waiting) record();
      if (playing) stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final (controller, node) in _fields.values) {
      controller.dispose();
      node.dispose();
    }
    _delay?.cancel();
    _deadline?.cancel();
    timer?.cancel();
    playTimer?.cancel();
    if (playing) phone.invokeMethod('stopPlay');
    if (recording)
      phone.invokeMethod<String>('endRecord').then((id) {
        if (id != null) discardMedia(id);
      });
    super.dispose();
  }

  Future<void> draw() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DrawScreen(
          note.ink,
          onChange: (strokes) {
            if (!mounted) return;
            setState(() => note.ink = List.of(strokes));
            changed();
          },
        ),
      ),
    );
    if (mounted) await flush();
  }

  Future<void> picture() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: Text(tr('Hacer una foto', 'Take a photo')),
              onTap: () => Navigator.pop(c, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(tr('Elegir de la galería', 'Choose from gallery')),
              onTap: () => Navigator.pop(c, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    if (!await authorizePhoto(context, source, avatar: false) || !mounted)
      return;
    setState(() => waiting = true);
    try {
      final pic = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 86,
        requestFullMetadata: false,
      );
      if (pic == null || !mounted) return;
      final data = await pic.readAsBytes();
      final id = await phone.invokeMethod<String>('storeImage', data);
      if (id == null) return;
      if (!mounted) {
        discardMedia(id);
        return;
      }
      note.photo = id;
      changed(now: true);
    } catch (_) {
      message(
        tr(
          'No se pudo guardar la imagen. Prueba otra foto.',
          'Could not save the image. Try another photo.',
        ),
      );
    } finally {
      if (mounted) setState(() => waiting = false);
    }
  }

  Future<void> record() async {
    if (waiting) return;
    setState(() => waiting = true);
    try {
      if (recording) {
        timer?.cancel();
        recording = false;
        final id = await phone.invokeMethod<String>('endRecord');
        if (id == null) {
          message(
            tr(
              'Grabación demasiado corta. Vuelve a intentarlo.',
              'Recording too short. Try again.',
            ),
          );
          return;
        }
        if (!mounted) {
          discardMedia(id);
          return;
        }
        note.voice = id;
        note.duration = seconds.clamp(1, 3600);
        changed(now: true);
      } else {
        if (!await permit(context, 'mic') || !mounted) return;
        await phone.invokeMethod('record');
        if (!mounted) {
          await phone.invokeMethod('endRecord');
          return;
        }
        recording = true;
        seconds = 0;
        timer = Timer.periodic(const Duration(seconds: 1), (t) {
          if (mounted) setState(() => seconds = t.tick);
          if (seconds >= 3600) record();
        });
      }
    } catch (_) {
      message(
        tr(
          'No se pudo grabar el audio. Comprueba el micrófono.',
          'Could not record the audio. Check the microphone.',
        ),
      );
    } finally {
      if (mounted) setState(() => waiting = false);
    }
  }

  void stop() {
    playTimer?.cancel();
    phone.invokeMethod('stopPlay');
    if (mounted) setState(() => playing = false);
  }

  Future<void> play() async {
    if (playing) {
      stop();
      return;
    }
    try {
      final ms = await phone.invokeMethod<int>('play', note.voice);
      if (!mounted) {
        phone.invokeMethod('stopPlay');
        return;
      }
      setState(() => playing = true);
      playTimer = Timer(Duration(milliseconds: ms ?? 0), () {
        if (mounted) setState(() => playing = false);
      });
    } catch (_) {
      message(
        tr(
          'El audio no está disponible en este dispositivo.',
          'Audio is not available on this device.',
        ),
      );
    }
  }

  Future<void> leave() async {
    if (waiting || _leaving) return;
    _leaving = true;
    if (_removed.isNotEmpty)
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
    FocusScope.of(context).unfocus();
    if (recording) await record();
    if (!mounted) return;
    final ok = await flush();
    if (mounted && ok) {
      Navigator.pop(context);
    } else {
      _leaving = false;
    }
  }

  Widget row(NoteLine line, [int? position]) {
    final (controller, node) = _field(line);
    return Row(
      key: ObjectKey(line),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (position != null)
          ReorderableDragStartListener(
            index: position,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
              child: Icon(
                Icons.drag_indicator,
                size: 20,
                color: context.lq.subtle,
                semanticLabel: tr('Arrastrar para ordenar', 'Drag to reorder'),
              ),
            ),
          )
        else
          const SizedBox(width: 24),
        Pulse(
          value: line.done,
          burst: line.done,
          highlight: line.done,
          child: Checkbox(
            semanticLabel: line.text.trim().isEmpty
                ? tr('Elemento sin texto', 'Item without text')
                : line.text,
            value: line.done,
            onChanged: (_) {
              if (line.text.trim().isEmpty) return;
              FocusScope.of(context).unfocus();
              edit(() {
                line.done = !line.done;
                focused = null;
              });
            },
          ),
        ),
        Expanded(
          child: TextFormField(
            controller: controller,
            focusNode: node,
            autofocus: focused == line,
            style: TextStyle(
              decoration: line.done ? TextDecoration.lineThrough : null,
              color: line.done ? context.lq.subtle : null,
            ),
            textInputAction: TextInputAction.next,
            maxLines: null,
            decoration: InputDecoration(
              hintText: tr('Elemento', 'Item'),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              filled: false,
              isDense: true,
            ),
            onChanged: (v) => _typed(line, v),
            // Sustituye el salto de foco por defecto, que cerraba el teclado.
            onEditingComplete: () {},
            onFieldSubmitted: (_) => _enter(line),
          ),
        ),
        IconButton(
          tooltip: tr('Quitar elemento', 'Remove item'),
          icon: const Icon(Icons.close, size: 18),
          onPressed: () => _remove(line),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) leave();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: leave,
            tooltip: tr('Volver', 'Back'),
            icon: const Icon(Icons.arrow_back),
          ),
          title: Text(
            widget.original == null
                ? tr('Nueva nota', 'New note')
                : tr('Editar nota', 'Edit note'),
            style: const TextStyle(fontSize: 19),
          ),
          actions: [
            // Sigue disponible cuando el aviso de abajo ya se ha ido.
            if (_removed.isNotEmpty)
              IconButton(
                tooltip: tr(
                  'Recuperar elemento eliminado',
                  'Recover deleted item',
                ),
                onPressed: _restore,
                icon: const Icon(Icons.undo_rounded),
              ),
            IconButton(
              tooltip: note.pinned
                  ? tr('Desfijar', 'Unpin')
                  : tr('Fijar', 'Pin'),
              onPressed: () => edit(() => note.pinned = !note.pinned),
              icon: Pulse(
                value: note.pinned,
                burst: note.pinned,
                child: Icon(
                  note.pinned ? Icons.push_pin : Icons.push_pin_outlined,
                  color: note.pinned ? context.lq.gold : null,
                ),
              ),
            ),
            IconButton(
              tooltip: tr(
                'Enviar a Google Keep u otra app',
                'Send to Google Keep or another app',
              ),
              onPressed: () async {
                final text = shareTextOf(note);
                if (text.isEmpty) return;
                try {
                  await Share.share(
                    text,
                    subject: note.title.trim().isEmpty
                        ? null
                        : note.title.trim(),
                  );
                } catch (_) {}
              },
              icon: const Icon(Icons.share_outlined),
            ),
            if (_failed)
              IconButton(
                tooltip: tr(
                  'Error al guardar. Reintentar',
                  'Error saving. Retry',
                ),
                onPressed: flush,
                icon: Icon(
                  Icons.cloud_off_outlined,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(17, 12, 17, 26),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_failed)
                      ListTile(
                        leading: const Icon(Icons.error_outline),
                        title: Text(
                          tr(
                            'No se pudo guardar. Comprueba el espacio disponible.',
                            'Could not save. Check the available space.',
                          ),
                        ),
                        subtitle: Text(
                          tr('Toca para reintentar', 'Tap to retry'),
                        ),
                        onTap: flush,
                      ),
                    TextFormField(
                      key: const ValueKey('note-title'),
                      initialValue: note.title,
                      onChanged: (s) {
                        note.title = s;
                        changed();
                      },
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: InputDecoration(
                        hintText: tr('Título opcional', 'Optional title'),
                        filled: false,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                    if (note.photo != null) ...[
                      MergeSemantics(
                        child: Semantics(
                          button: true,
                          hint: tr('Ampliar imagen', 'Enlarge image'),
                          child: GestureDetector(
                            onTap: () => showDialog<void>(
                              context: context,
                              builder: (c) => Dialog.fullscreen(
                                child: Scaffold(
                                  appBar: AppBar(),
                                  body: Center(
                                    child: InteractiveViewer(
                                      maxScale: 5,
                                      child: NoteImage(note.photo!, full: true),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            child: NoteImage(
                              note.photo!,
                              key: ValueKey(note.photo),
                              full: true,
                            ),
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => edit(() => note.photo = null),
                        child: Text(tr('Quitar imagen', 'Remove image')),
                      ),
                    ],
                    if (note.ink.isNotEmpty) ...[
                      MergeSemantics(
                        child: Semantics(
                          button: true,
                          hint: tr('Editar dibujo', 'Edit drawing'),
                          child: InkWell(onTap: draw, child: Sketch(note.ink)),
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: draw,
                            child: Text(tr('Editar dibujo', 'Edit drawing')),
                          ),
                          IconButton(
                            tooltip: tr('Quitar dibujo', 'Remove drawing'),
                            onPressed: () => edit(() => note.ink = []),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ],
                      ),
                    ],
                    if (note.voice != null && !recording)
                      Card(
                        child: ListTile(
                          leading: IconButton(
                            tooltip: playing
                                ? tr('Detener audio', 'Stop audio')
                                : tr('Reproducir audio', 'Play audio'),
                            onPressed: play,
                            icon: Icon(
                              playing
                                  ? Icons.stop_circle_outlined
                                  : Icons.play_circle_outline,
                              color: context.lq.gold,
                            ),
                          ),
                          title: Text('Audio · ${_duration(note.duration)}'),
                          trailing: IconButton(
                            tooltip: tr('Quitar audio', 'Remove audio'),
                            onPressed: () {
                              if (playing) stop();
                              edit(() => note.voice = null);
                            },
                            icon: const Icon(Icons.close),
                          ),
                        ),
                      ),
                    if (note.checklist) ...[
                      ReorderableListView(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        buildDefaultDragHandles: false,
                        onReorderItem: _move,
                        children: [
                          for (final (i, line)
                              in note.lines.where((x) => !x.done).indexed)
                            row(line, i),
                        ],
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _appendRow,
                          icon: const Icon(Icons.add),
                          label: Text(tr('Añadir elemento', 'Add item')),
                        ),
                      ),
                      if (note.lines.any((x) => x.done)) ...[
                        const Divider(),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(_count(note.checked)),
                          leading: Icon(
                            expanded ? Icons.expand_less : Icons.expand_more,
                            color: context.lq.mint,
                          ),
                          onTap: () => setState(() => expanded = !expanded),
                        ),
                        if (expanded)
                          for (final line in note.lines.where((x) => x.done))
                            row(line),
                      ],
                    ],
                    TextFormField(
                      key: const ValueKey('note-body'),
                      initialValue: note.body,
                      autofocus:
                          widget.original == null &&
                          widget.kind == NoteKind.text,
                      onChanged: (s) {
                        note.body = s;
                        changed();
                      },
                      minLines: 4,
                      maxLines: null,
                      keyboardType: TextInputType.multiline,
                      decoration: InputDecoration(
                        hintText: note.checklist
                            ? tr('Añade una descripción…', 'Add a description…')
                            : tr('Escribe aquí…', 'Write here…'),
                        filled: false,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Material(
            color: context.lq.panelColor,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 12),
              child: recording
                  ? Row(
                      children: [
                        const Icon(
                          Icons.fiber_manual_record,
                          color: Colors.redAccent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            tr(
                              'Grabando · ${_duration(seconds)}',
                              'Recording · ${_duration(seconds)}',
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: waiting ? null : record,
                          child: Text(tr('Detener', 'Stop')),
                        ),
                      ],
                    )
                  : Wrap(
                      alignment: WrapAlignment.spaceAround,
                      children: [
                        IconButton(
                          tooltip: tr('Añadir lista', 'Add list'),
                          onPressed: waiting
                              ? null
                              : () => edit(() {
                                  note.checklist = true;
                                  addRow();
                                }),
                          icon: Icon(Icons.checklist, color: context.lq.mint),
                        ),
                        if (androidPhone)
                          IconButton(
                            tooltip: tr('Grabar audio', 'Record audio'),
                            onPressed: waiting || playing || note.voice != null
                                ? null
                                : record,
                            icon: Icon(
                              Icons.mic_none_rounded,
                              color: context.lq.gold,
                            ),
                          ),
                        IconButton(
                          tooltip: tr('Dibujar', 'Draw'),
                          onPressed: waiting ? null : draw,
                          icon: Icon(
                            Icons.gesture,
                            color: _noteColors(context)[3],
                          ),
                        ),
                        if (androidPhone)
                          IconButton(
                            tooltip: tr('Añadir imagen', 'Add image'),
                            onPressed: waiting || note.photo != null
                                ? null
                                : picture,
                            icon: Icon(
                              Icons.image_outlined,
                              color: _noteColors(context)[4],
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
