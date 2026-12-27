import 'a11y.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'background.dart';
import 'phone.dart';
import 'update_data.dart';
import 'i18n.dart';

const _releases =
    'https://api.github.com/repos/Alesis124/LifeQuest/releases?per_page=20';

bool _working = false;
DateTime? _checked;

/// La descarga de la actualización. Sigue aunque cierres su ventana, cambies
/// de pantalla o minimices la app.
class UpdateTask extends ChangeNotifier {
  Release release;
  UpdateTask(this.release);

  /// La que está en marcha o lista para instalar.
  static UpdateTask? current;

  http.Client? _client;
  double? progress;
  String? error;
  bool ready = false, cancelled = false;

  /// Si la ventana está abierta, no hace falta avisar.
  bool watched = false;

  /// Se descargó con la app en segundo plano y falta abrir el instalador.
  bool pendingInstall = false;

  bool get running => _client != null;

  Future<void> download() async {
    if (running) return;
    final client = _client = http.Client();
    error = null;
    progress = null;
    cancelled = false;
    notifyListeners();
    final title = 'LifeQuest ${release.version}';
    unawaited(work('update', title, text: tr('Conectando…', 'Connecting…')));
    IOSink? sink;
    try {
      final folder = Directory(
        '${(await getTemporaryDirectory()).path}/updates',
      );
      await folder.create(recursive: true);
      final file = File('${folder.path}/lifequest.apk');
      final reply = await client
          .send(http.Request('GET', Uri.parse(release.url)))
          .timeout(const Duration(seconds: 30));
      if (reply.statusCode != 200) throw const HttpException('apk');
      final total = reply.contentLength ?? release.size;
      var done = 0, shown = 0;
      sink = file.openWrite();
      await for (final chunk in reply.stream.timeout(
        const Duration(seconds: 60),
      )) {
        if (cancelled) throw const HttpException('cancel');
        sink.add(chunk);
        done += chunk.length;
        if (total > 0 && done * 100 ~/ total != shown) {
          shown = done * 100 ~/ total;
          progress = done / total;
          notifyListeners();
          unawaited(
            work(
              'update',
              title,
              text: tr('Descargando · $shown %', 'Downloading · $shown %'),
              percent: shown,
            ),
          );
        }
      }
      await sink.close();
      sink = null;
      if (release.size > 0 && done != release.size) {
        throw const HttpException('size');
      }
      final expected = release.sha256;
      if (expected != null &&
          (await sha256.bind(file.openRead()).first).toString() != expected) {
        throw const HttpException('hash');
      }
      ready = true;
      _client = null;
      notifyListeners();
      await _finished();
    } catch (_) {
      try {
        await sink?.close();
      } catch (_) {}
      if (!cancelled) {
        error = tr(
          'La descarga no se ha completado.',
          'The download was not completed.',
        );
        final away = !appVisible;
        await workDone(
          'update',
          title: away
              ? tr(
                  'La actualización no se ha descargado',
                  'The update was not downloaded',
                )
              : null,
          text: away ? tr('Toca para reintentar.', 'Tap to retry.') : null,
        );
        if (!away && !watched) say(error!);
      }
    } finally {
      client.close();
      if (identical(_client, client)) _client = null;
      notifyListeners();
    }
  }

  Future<void> _finished() async {
    if (appVisible) {
      await workDone('update');
      if (watched) {
        await install();
      } else {
        say(
          tr(
            'La versión ${release.version} está lista.',
            'Version ${release.version} is ready.',
          ),
          action: SnackBarAction(
            label: tr('Instalar', 'Install'),
            onPressed: install,
          ),
        );
      }
    } else {
      // Android no deja abrir el instalador desde segundo plano.
      pendingInstall = true;
      await workDone(
        'update',
        title: tr(
          'LifeQuest ${release.version} descargada',
          'LifeQuest ${release.version} downloaded',
        ),
        text: tr('Toca para instalarla.', 'Tap to install it.'),
      );
    }
  }

  /// Al volver a la app, abre lo que quedó descargado.
  Future<void> resume() async {
    if (!pendingInstall) return;
    pendingInstall = false;
    await install();
  }

  Future<void> install() async {
    try {
      final state = await appChannel.invokeMethod<String>('installUpdate');
      if (state == null || state == 'ok') return;
      error = state == 'signature'
          ? tr(
              'Esta versión está firmada con otra clave y Android no permite instalarla encima. No desinstales sin exportar antes tus datos.',
              'This version is signed with another key and Android will not install it over this one. Do not uninstall without exporting your data first.',
            )
          : tr(
              'El archivo descargado no es una versión válida de LifeQuest.',
              'The downloaded file is not a valid version of LifeQuest.',
            );
    } catch (_) {
      error = tr(
        'No se pudo abrir el instalador de Android.',
        'Could not open the Android installer.',
      );
    }
    notifyListeners();
    if (!watched) say(error!);
  }

  void cancel() {
    cancelled = true;
    _client?.close();
    _client = null;
    if (identical(current, this)) current = null;
    unawaited(workDone('update'));
    notifyListeners();
  }
}

/// Al entrar en la app pregunta, como mucho una vez por hora. Con [manual] también avisa si no hay
/// nada nuevo o si la consulta falla.
Future<void> checkForUpdate(BuildContext context, {bool manual = false}) async {
  if (!androidPhone || _working) return;
  final running = UpdateTask.current;
  if (running != null && (running.running || running.ready)) {
    // Ya está en ello: enseña cómo va.
    if (manual) await _watch(context, running);
    return;
  }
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  try {
    final app = await appChannel.invokeMapMethod<String, Object?>('appVersion');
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
      message(
        tr(
          'Ya tienes la última versión ($name).',
          'You already have the latest version ($name).',
        ),
      );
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
        title: Text(
          tr(
            'LifeQuest ${release.version} disponible',
            'LifeQuest ${release.version} available',
          ),
        ),
        content: Text(
          tr(
            'Tienes la $name. ¿Quieres actualizar ahora? Tus datos se conservan.'
                '${notes.isEmpty ? '' : '\n\n$notes'}',
            'You have $name. Do you want to update now? Your data is kept.${notes.isEmpty ? '' : '\n\n$notes'}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('Ahora no', 'Not now')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Actualizar', 'Update')),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    final task = UpdateTask.current = UpdateTask(release);
    task.watched = true;
    unawaited(task.download());
    await _watch(context, task);
  } catch (_) {
    message(
      tr(
        'No se pudo buscar actualizaciones. Comprueba la conexión.',
        'Could not check for updates. Check the connection.',
      ),
    );
  } finally {
    _working = false;
  }
}

Future<void> _watch(BuildContext context, UpdateTask task) async {
  task.watched = true;
  await showDialog<void>(context: context, builder: (_) => _Download(task));
  task.watched = false;
}

class _Download extends StatelessWidget {
  final UpdateTask task;
  const _Download(this.task);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: task,
    builder: (context, _) {
      final ready = task.ready, error = task.error, progress = task.progress;
      return AlertDialog(
        scrollable: true,
        title: Text(
          ready
              ? tr('Lista para instalar', 'Ready to install')
              : tr('Descargando actualización', 'Downloading update'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error != null)
              Announce(Text(error))
            else if (ready)
              Text(
                tr(
                  'Confirma la instalación en la pantalla de Android. La primera vez te pedirá permitir apps de esta fuente.',
                  'Confirm the installation on the Android screen. The first time it will ask you to allow apps from this source.',
                ),
              )
            else ...[
              LinearProgressIndicator(
                value: progress,
                semanticsLabel: tr(
                  'Descargando actualización',
                  'Downloading update',
                ),
              ),
              const SizedBox(height: 10),
              Text(
                progress == null
                    ? tr('Conectando…', 'Connecting…')
                    : '${(progress * 100).round()} %',
              ),
              const SizedBox(height: 10),
              Text(
                tr(
                  'Puedes seguir usando la app o minimizarla: te avisará al terminar.',
                  'You can keep using the app or minimise it: it will let you know when it finishes.',
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (ready || error != null)
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('Cerrar', 'Close')),
            )
          else ...[
            TextButton(
              onPressed: () {
                task.cancel();
                Navigator.pop(context);
              },
              child: Text(tr('Cancelar descarga', 'Cancel download')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                tr('Seguir en segundo plano', 'Keep going in the background'),
              ),
            ),
          ],
          if (ready && error == null)
            FilledButton(
              onPressed: task.install,
              child: Text(tr('Instalar', 'Install')),
            )
          else if (!ready && error != null)
            FilledButton(
              onPressed: task.download,
              child: Text(tr('Reintentar', 'Retry')),
            ),
        ],
      );
    },
  );
}
