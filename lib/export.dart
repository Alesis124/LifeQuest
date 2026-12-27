import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'export_data.dart';
import 'look.dart';
import 'model.dart';
import 'phone.dart';
import 'style.dart';
import 'i18n.dart';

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
                title: Text(tr('Guardar en el móvil', 'Save on the phone')),
                subtitle: Text(
                  tr(
                    'Eliges la carpeta, por ejemplo Descargas',
                    'You choose the folder, for example Downloads',
                  ),
                ),
                onTap: () => Navigator.pop(c, true),
              ),
              ListTile(
                leading: const Icon(Icons.share_outlined),
                title: Text(tr('Enviar a otra app', 'Send to another app')),
                subtitle: Text(
                  tr('Drive, correo, mensajería…', 'Drive, email, messaging…'),
                ),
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
        if (done == true) message(tr('Guardado: $name', 'Saved: $name'));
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
          tr(
            'No se pudo crear el archivo. El contenido está en el portapapeles.',
            'Could not create the file. The content is in the clipboard.',
          ),
        );
      } catch (_) {
        message(
          tr(
            'No se pudo exportar. Inténtalo otra vez.',
            'Could not export. Try again.',
          ),
        );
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
  Widget build(BuildContext context) => SettingsBody(
    tr('Exportar datos', 'Export data'),
    [
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(
                'Los CSV se abren con Excel, Google Sheets o LibreOffice.',
                'CSV files open with Excel, Google Sheets or LibreOffice.',
              ),
            ),
            const SizedBox(height: 8),
            option(
              Icons.task_alt,
              tr('Tareas y horarios (CSV)', 'Tasks and schedules (CSV)'),
              tr(
                'Fechas, repeticiones, horas y subtareas',
                'Dates, repetitions, times and subtasks',
              ),
              tr('LifeQuest tareas.csv', 'LifeQuest tasks.csv'),
              'text/csv',
              tasksCsv,
            ),
            option(
              Icons.history,
              tr('Historial de completadas (CSV)', 'Completion history (CSV)'),
              tr(
                'Qué hiciste cada día y con cuánta XP',
                'What you did each day and for how much XP',
              ),
              tr('LifeQuest historial.csv', 'LifeQuest history.csv'),
              'text/csv',
              historyCsv,
            ),
            option(
              Icons.sticky_note_2_outlined,
              tr('Notas (CSV)', 'Notes (CSV)'),
              tr(
                'Textos y listas. Las fotos y audios no se incluyen',
                'Text and lists. Photos and audio are not included',
              ),
              tr('LifeQuest notas.csv', 'LifeQuest notes.csv'),
              'text/csv',
              notesCsv,
            ),
            option(
              Icons.data_object,
              tr('Todo (JSON)', 'Everything (JSON)'),
              tr(
                'Tareas, progreso, logros y notas',
                'Tasks, progress, achievements and notes',
              ),
              tr('LifeQuest completo.json', 'LifeQuest full.json'),
              'application/json',
              (g) => fullJson(g, DateTime.now()),
            ),
          ],
        ),
      ),
    ],
  );
}
