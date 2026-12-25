import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'export_data.dart';
import 'look.dart';
import 'model.dart';
import 'phone.dart';
import 'style.dart';

class ExportPage extends StatefulWidget {
  final Game Function() read;
  const ExportPage({super.key, required this.read});
  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  bool busy = false;

  void message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> export(String name, String type, String content) async {
    if (busy) return;
    var save = false;
    if (androidPhone) {
      final choice = await showModalBottomSheet<bool>(
        context: context,
        builder: (c) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.save_alt),
                title: const Text('Guardar en el móvil'),
                subtitle: const Text('Eliges la carpeta, por ejemplo Descargas'),
                onTap: () => Navigator.pop(c, true),
              ),
              ListTile(
                leading: const Icon(Icons.share_outlined),
                title: const Text('Enviar a otra app'),
                subtitle: const Text('Drive, correo, mensajería…'),
                onTap: () => Navigator.pop(c, false),
              ),
            ],
          ),
        ),
      );
      if (choice == null || !mounted) return;
      save = choice;
    }
    setState(() => busy = true);
    try {
      final bytes = Uint8List.fromList(utf8.encode(content));
      if (save) {
        final done = await appChannel.invokeMethod<bool>('saveFile', {
          'name': name,
          'type': type,
          'bytes': bytes,
        });
        if (done == true) message('Guardado: $name');
      } else {
        final box = context.findRenderObject() as RenderBox?;
        await Share.shareXFiles(
          [XFile.fromData(bytes, name: name, mimeType: type)],
          fileNameOverrides: [name],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        );
      }
    } catch (_) {
      try {
        await Clipboard.setData(ClipboardData(text: content));
        message(
          'No se pudo crear el archivo. El contenido está en el portapapeles.',
        );
      } catch (_) {
        message('No se pudo exportar. Inténtalo otra vez.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget option(
    IconData icon,
    String title,
    String subtitle,
    String file,
    String type,
    String Function(Game g) content,
  ) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(subtitle),
    enabled: !busy,
    onTap: () {
      final now = DateTime.now();
      final dot = file.lastIndexOf('.');
      export(
        '${file.substring(0, dot)} ${dayKey(now)}${file.substring(dot)}',
        type,
        content(widget.read()),
      );
    },
  );

  @override
  Widget build(BuildContext context) => SettingsBody('Exportar datos', [
    Panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Los CSV se abren con Excel, Google Sheets o LibreOffice.',
          ),
          const SizedBox(height: 8),
          option(
            Icons.task_alt,
            'Tareas y horarios (CSV)',
            'Fechas, repeticiones, horas y subtareas',
            'LifeQuest tareas.csv',
            'text/csv',
            tasksCsv,
          ),
          option(
            Icons.history,
            'Historial de completadas (CSV)',
            'Qué hiciste cada día y con cuánta XP',
            'LifeQuest historial.csv',
            'text/csv',
            historyCsv,
          ),
          option(
            Icons.sticky_note_2_outlined,
            'Notas (CSV)',
            'Textos y listas. Las fotos y audios no se incluyen',
            'LifeQuest notas.csv',
            'text/csv',
            notesCsv,
          ),
          option(
            Icons.data_object,
            'Todo (JSON)',
            'Tareas, progreso, logros y notas',
            'LifeQuest completo.json',
            'application/json',
            (g) => fullJson(g, DateTime.now()),
          ),
        ],
      ),
    ),
  ]);
}
