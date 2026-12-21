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

class _Expressions40State extends State<Expressions40> {
  final phrase = TextEditingController(), action = TextEditingController();
  late Map<String, String> words = Map.of(widget.initial);
  bool saving = false;
  String? error;
  @override
  void dispose() {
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
        final a = phrase.text.toLowerCase().trim(),
            b = action.text.toLowerCase().trim();
        if (updated.containsKey(a))
          throw const FormatException(
            'Esta expresión ya existe. Elimínala primero para cambiarla.',
          );
        final raw = await widget.engine.invokeMethod<String>(
          'local',
          jsonEncode({'op': 'validate', 'alias': a, 'meaning': b}),
        );
        if (jsonDecode(raw!)['valid'] != true)
          throw const FormatException(
            'Usa palabras sin horas ni condiciones. La tarea debe empezar por un infinitivo, como «estudiar».',
          );
        updated[a] = b;
      }
      if (!await widget.save(updated)) throw StateError('Storage');
      if (!mounted) return;
      setState(() {
        words = updated;
        if (remove == null) {
          phrase.clear();
          action.clear();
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

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Mis expresiones'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Elige cómo interpretar tus frases en este móvil. Solo se usarán en los próximos mensajes.',
          style: TextStyle(color: context.lq.subtle, fontSize: 14),
        ),
        const SizedBox(height: 18),
        if (words.length < 32) ...[
          TextField(
            controller: phrase,
            enabled: !saving,
            maxLength: 62,
            decoration: const InputDecoration(
              labelText: 'Cuando digo',
              hintText: 'ponerme las pilas',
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
          if (error != null)
            Text(error!, style: TextStyle(color: context.lq.gold)),
          FilledButton.icon(
            onPressed: saving ? null : () => change(),
            icon: const Icon(Icons.add),
            label: const Text('Guardar expresión'),
          ),
        ],
        if (words.length == 32)
          const Text(
            'Has guardado 32 expresiones. Elimina una para añadir otra.',
          ),
        for (final e in words.entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(e.key),
            subtitle: Text(e.value),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Eliminar ${e.key}',
              onPressed: saving ? null : () => change(e.key),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: saving ? null : () => Navigator.pop(context),
        child: const Text('Cerrar'),
      ),
    ],
  );
}

Future<void> about40(BuildContext context) => showDialog<void>(
  context: context,
  builder: (c) => AlertDialog(
    title: const Text('LifeQuest IA 41'),
    scrollable: true,
    content: const SelectableText(
      'Pega o dicta hasta 16.000 caracteres. La conversación se procesa en el dispositivo. Para dictar sin red, tu teclado también debe admitir dictado sin conexión.\n\nPrueba «¿Qué significa escampar?» o «Busca en mi borrador algo sobre ejercicio». En Mis expresiones puedes enseñar al asistente cómo hablas. Para mover el horario de una propuesta, prueba «Mejor media hora después». Si hay dos actividades, puedes decir «La segunda media hora más tarde».\n\nLas condiciones quedan pendientes. Una tarea solo se guarda al confirmar en el editor. Los intervalos y las duraciones se conservan en el título.\n\nEl diccionario es una selección de Wikcionario en español, de sus colaboradores. Extracción de Kaikki mediante Wiktextract, con selección, normalización e índice local bajo CC BY-SA 4.0.\nhttps://es.wiktionary.org\nhttps://kaikki.org\nhttps://creativecommons.org/licenses/by-sa/4.0/\n\nModelo semántico de sentence-transformers, paraphrase-multilingual-MiniLM-L12-v2, Apache 2.0.',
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
