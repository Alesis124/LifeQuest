import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'phone.dart';
import 'update_data.dart';

const _releases =
    'https://api.github.com/repos/Alesis124/LifeQuest/releases?per_page=20';

bool _working = false;
DateTime? _checked;

/// Al entrar en la app pregunta, como mucho una vez por hora. Con [manual] también avisa si no hay
/// nada nuevo o si la consulta falla.
Future<void> checkForUpdate(BuildContext context, {bool manual = false}) async {
  if (!androidPhone || _working) return;
  final now = DateTime.now();
  if (!manual &&
      _checked != null &&
      now.difference(_checked!) < const Duration(hours: 1)) {
    return;
  }
  _checked = now;
  _working = true;
  void message(String text) {
    if (manual && context.mounted)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(text)));
  }

  try {
    final app = await appChannel.invokeMapMethod<String, Object?>(
      'appVersion',
    );
    final name = app?['name'], code = app?['code'];
    if (name is! String || code is! int) return;
    final reply = await http
        .get(
          Uri.parse(_releases),
          headers: {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 15));
    if (reply.statusCode != 200) throw const HttpException('releases');
    final release = Release.latest(jsonDecode(utf8.decode(reply.bodyBytes)));
    if (release == null || !release.newerThan(name, code)) {
      message('Ya tienes la última versión ($name).');
      return;
    }
    // No interrumpir si al llegar la respuesta ya estás en otra pantalla.
    if (!context.mounted ||
        (!manual && ModalRoute.of(context)?.isCurrent == false))
      return;
    final notes = release.notes.length > 700
        ? '${release.notes.substring(0, 700)}…'
        : release.notes;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        icon: const Icon(Icons.system_update_alt),
        title: Text('LifeQuest ${release.version} disponible'),
        content: Text(
          'Tienes la $name. ¿Quieres actualizar ahora? Tus datos se conservan.'
          '${notes.isEmpty ? '' : '\n\n$notes'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Ahora no'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Actualizar'),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _Download(release),
    );
  } catch (_) {
    message('No se pudo buscar actualizaciones. Comprueba la conexión.');
  } finally {
    _working = false;
  }
}

class _Download extends StatefulWidget {
  final Release release;
  const _Download(this.release);
  @override
  State<_Download> createState() => _DownloadState();
}

class _DownloadState extends State<_Download> {
  final client = http.Client();
  double? progress;
  String? error;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    download();
  }

  @override
  void dispose() {
    client.close();
    super.dispose();
  }

  Future<void> download() async {
    setState(() {
      error = null;
      progress = null;
    });
    IOSink? sink;
    try {
      final folder = Directory(
        '${(await getTemporaryDirectory()).path}/updates',
      );
      await folder.create(recursive: true);
      final file = File('${folder.path}/lifequest.apk');
      final reply = await client
          .send(http.Request('GET', Uri.parse(widget.release.url)))
          .timeout(const Duration(seconds: 30));
      if (reply.statusCode != 200) throw const HttpException('apk');
      final total = reply.contentLength ?? widget.release.size;
      var done = 0, shown = 0;
      sink = file.openWrite();
      await for (final chunk in reply.stream.timeout(
        const Duration(seconds: 60),
      )) {
        sink.add(chunk);
        done += chunk.length;
        if (total > 0 && mounted && done * 100 ~/ total != shown) {
          shown = done * 100 ~/ total;
          setState(() => progress = done / total);
        }
      }
      await sink.close();
      sink = null;
      if (widget.release.size > 0 && done != widget.release.size)
        throw const HttpException('size');
      final expected = widget.release.sha256;
      if (expected != null &&
          (await sha256.bind(file.openRead()).first).toString() != expected)
        throw const HttpException('hash');
      if (!mounted) return;
      setState(() => ready = true);
      await install();
    } catch (_) {
      try {
        await sink?.close();
      } catch (_) {}
      if (mounted)
        setState(() => error = 'La descarga no se ha completado.');
    }
  }

  Future<void> install() async {
    try {
      final state = await appChannel.invokeMethod<String>('installUpdate');
      if (!mounted || state == 'ok') return;
      setState(
        () => error = state == 'signature'
            ? 'Esta versión está firmada con otra clave y Android no permite instalarla encima. No desinstales sin exportar antes tus datos.'
            : 'El archivo descargado no es una versión válida de LifeQuest.',
      );
    } catch (_) {
      if (mounted)
        setState(() => error = 'No se pudo abrir el instalador de Android.');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(ready ? 'Lista para instalar' : 'Descargando actualización'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null)
          Text(error!)
        else if (ready)
          const Text(
            'Confirma la instalación en la pantalla de Android. La primera vez te pedirá permitir apps de esta fuente.',
          )
        else ...[
          LinearProgressIndicator(value: progress),
          const SizedBox(height: 10),
          Text(progress == null ? 'Conectando…' : '${(progress! * 100).round()} %'),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(ready || error != null ? 'Cerrar' : 'Cancelar'),
      ),
      if (ready && error == null)
        FilledButton(onPressed: install, child: const Text('Instalar'))
      else if (!ready && error != null)
        FilledButton(onPressed: download, child: const Text('Reintentar')),
    ],
  );
}
