import 'a11y.dart';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'background.dart';
import 'lifequest_ai_page.dart';
import 'phone.dart';
import 'style.dart';
import 'i18n.dart';

/// La descarga o instalación de la IA. Vive fuera de su pantalla: puedes salir
/// mientras sigue y volver a ver cómo va.
class ModelTask extends ChangeNotifier {
  static final current = ModelTask();
  bool busy = false, waiting = false, cancellable = false;
  String stage = '';
  double? value;

  /// El fallo de la última tarea, por si nadie estaba mirando.
  String? error;

  /// Pantallas de la IA abiertas ahora mismo.
  int viewers = 0;

  void listen() => phone.setMethodCallHandler((c) async {
    if (c.method == 'progress' && busy) progress(c.arguments as Map);
  });

  void progress(Map a) {
    final total = a['total'] as num;
    stage =
        {
          'download': tr('Descargando', 'Downloading'),
          'language': tr('Descargando lenguaje', 'Downloading language'),
          'import': tr('Leyendo archivo', 'Reading file'),
          'verify': tr('Verificando', 'Verifying'),
          'install': tr('Instalando', 'Installing'),
        }[a['stage']] ??
        tr('Preparando', 'Preparing');
    value = a['stage'] == 'verify' || total <= 0
        ? null
        : ((a['done'] as num) / total).clamp(0.0, 1.0);
    notifyListeners();
  }

  void begin(String first, {required bool canCancel}) {
    busy = true;
    waiting = false;
    cancellable = canCancel;
    stage = first;
    value = null;
    error = null;
    notifyListeners();
  }

  void end([String? failure]) {
    busy = false;
    waiting = false;
    error = failure;
    notifyListeners();
  }

  void stopping(bool value) {
    waiting = value;
    notifyListeners();
  }

  /// Si Android recreó la app a media instalación, la sigue hasta que acabe.
  Future<void> recover() async {
    Future<Map?> ask() async {
      try {
        final now = await phone.invokeMethod<Object?>('working');
        return now is Map && now['stage'] is String ? now : null;
      } catch (_) {
        return null;
      }
    }

    var now = await ask();
    if (now == null || busy) return;
    begin(tr('Preparando', 'Preparing'), canCancel: true);
    progress(now);
    unawaited(() async {
      while (busy) {
        await Future<void>.delayed(const Duration(seconds: 1));
        now = await ask();
        if (now == null) {
          end();
        } else {
          progress(now!);
        }
      }
    }());
  }
}

class ModelInstall extends StatefulWidget {
  final String uid;
  final SharedPreferences prefs;
  const ModelInstall({super.key, required this.uid, required this.prefs});

  @override
  State<ModelInstall> createState() => _InstallState();
}

class _InstallState extends State<ModelInstall> {
  static String get runtimeHint => tr(
    'Android no pudo cargar el instalador de la IA. Actualiza LifeQuest sin borrar los datos de la aplicación.',
    'Android could not load the AI installer. Update LifeQuest without erasing the app data.',
  );
  static const repository = String.fromEnvironment(
    'MODEL_REPO',
    defaultValue: 'Alesis124/LifeQuest-IA',
  );
  Map<String, dynamic>? local, remote;
  String? localIssue, catalogIssue, error, token;
  bool chat = false, reading = true, checking = false, needsAccess = false;
  int requiresEngine = 0;
  final task = ModelTask.current;
  bool get busy => task.busy;
  bool get waiting => task.waiting;
  bool get cancellable => task.cancellable;
  double? get value => task.value;
  String get stage => task.stage;

  /// La tarea en marcha la empezó esta pantalla y ella recoge el resultado.
  bool _mine = false, _wasBusy = false;
  String mb(num n) => decimal((n / 1000000).toStringAsFixed(2));
  bool get installed => local?['installed'] == true;
  int get current => installed ? (local?['installedRevision'] as int? ?? 1) : 0;
  int get latest => remote?['revision'] as int? ?? 0;
  int get language => installed ? (local?['languageRevision'] as int? ?? 0) : 0;
  int get offeredLanguage => remote?['languageRevision'] as int? ?? 0;
  bool get newModel => latest > current;
  bool get newLanguage => (installed || newModel) && offeredLanguage > language;
  bool get newer => newModel || newLanguage;
  int get languageBytes => newLanguage ? remote!['languageSize'] as int : 0;
  String weight(int n) => n < 1000000
      ? '${decimal((n / 1000).toStringAsFixed(1))} kB'
      : '${mb(n)} MB';
  num get partial => local?['partialHash'] == remote?['hash']
      ? (local?['partial'] as num? ?? 0)
      : 0;

  @override
  void initState() {
    super.initState();
    task.viewers++;
    task.listen();
    _wasBusy = task.busy;
    task.addListener(_changed);
    unawaited(_open());
  }

  Future<void> _open() async {
    if (!task.busy) await task.recover();
    if (!mounted) return;
    if (task.busy) {
      setState(() => reading = false);
      return;
    }
    error = task.error;
    // The local assistant opens without waiting for GitHub. Either operation
    // can fail without blocking the other, including on the very first visit.
    unawaited(read(auto: true));
    unawaited(check());
  }

  void _changed() {
    if (!mounted) return;
    final finished = _wasBusy && !task.busy;
    _wasBusy = task.busy;
    setState(() {});
    // Terminó algo que empezó otra pantalla: ponerse al día.
    if (finished && !_mine) {
      error = task.error;
      unawaited(read(auto: true));
      unawaited(check());
    }
  }

  @override
  void dispose() {
    token = null;
    task.viewers--;
    task.removeListener(_changed);
    super.dispose();
  }

  Future<void> read({bool auto = false}) async {
    if (!mounted) return;
    setState(() {
      reading = true;
      localIssue = null;
    });
    try {
      final status = await phone
          .invokeMapMethod<String, dynamic>('model')
          .timeout(const Duration(seconds: 10));
      if (status == null || status['installed'] is! bool)
        throw const FormatException();
      if (!mounted) return;
      setState(() {
        local = status;
        if (auto && installed) chat = true;
      });
    } catch (e) {
      if (mounted)
        setState(
          () => localIssue =
              e is MissingPluginException ||
                  (e is PlatformException && e.code == 'runtime')
              ? runtimeHint
              : e is PlatformException && e.code == 'recover'
              ? tr(
                  'No se pudo restaurar la instalación anterior. Revisa el espacio libre y reintenta.',
                  'Could not restore the previous installation. Check the free space and try again.',
                )
              : tr(
                  'No se pudo leer el estado local (${e is PlatformException ? e.code : e.runtimeType}). Puedes volver a consultarlo o instalar desde un ZIP.',
                  'Could not read the local state (${e is PlatformException ? e.code : e.runtimeType}). You can check it again or install from a ZIP.',
                ),
        );
    } finally {
      if (mounted) setState(() => reading = false);
    }
  }

  Future<void> check({String? key}) async {
    if (!mounted || checking || busy) return;
    setState(() {
      checking = true;
      needsAccess = false;
      requiresEngine = 0;
      token = null;
      catalogIssue = null;
      error = null;
      remote = null;
    });
    try {
      final result = await phone
          .invokeMapMethod<String, dynamic>('checkModel', {
            'repo': repository,
            if (key != null) 'token': key,
          })
          .timeout(const Duration(seconds: 35));
      if (!mounted) return;
      requiresEngine = result?['requiresEngine'] as int? ?? 0;
      final languageVersion = result?['languageRevision'] as int? ?? 0;
      if (languageVersion != 0 &&
          (languageVersion < 44 ||
              languageVersion > 99999999 ||
              result?['languageSize'] is! int ||
              result!['languageSize'] <= 0 ||
              result['languageSize'] > 1500000 ||
              result['languageHash'] is! String ||
              !RegExp(r'^[a-f0-9]{64}$').hasMatch(result['languageHash']))) {
        throw const FormatException();
      }
      if (result?['available'] == false && languageVersion > 0) {
        setState(() {
          remote = result;
          token = key;
        });
        return;
      }
      if (result?['available'] == false) {
        setState(
          () => catalogIssue = tr(
            'Aún no hay un paquete compatible publicado en GitHub.',
            'There is no compatible package published on GitHub yet.',
          ),
        );
        return;
      }
      if (result == null ||
          result['available'] != true ||
          result['revision'] is! int ||
          result['revision'] < 1 ||
          result['hash'] is! String ||
          result['size'] is! int ||
          result['size'] <= 0 ||
          result['size'] >= 100000000 ||
          result['disk'] is! int ||
          result['disk'] <= 0) {
        throw const FormatException();
      }
      setState(() {
        remote = result;
        token = key;
      });
    } catch (e) {
      needsAccess = e is PlatformException && e.code == 'access';
      if (mounted)
        setState(
          () => catalogIssue = switch (e) {
            MissingPluginException() ||
            PlatformException(code: 'runtime') => runtimeHint,
            PlatformException(code: 'access') => tr(
              'GitHub no da acceso a las publicaciones del repositorio.',
              'GitHub does not give access to the repository releases.',
            ),
            PlatformException(code: 'rate') => tr(
              'GitHub ha limitado las consultas. Vuelve a buscar en unos minutos.',
              'GitHub has limited the requests. Search again in a few minutes.',
            ),
            PlatformException(code: 'integrity') || FormatException() => tr(
              'La publicación no contiene un paquete válido para esta versión de LifeQuest.',
              'The release does not contain a valid package for this version of LifeQuest.',
            ),
            _ => tr(
              'No se pudo consultar GitHub. Comprueba la conexión o inténtalo más tarde.',
              'Could not query GitHub. Check the connection or try again later.',
            ),
          },
        );
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  Future<void> run(String op, {bool original = false}) async {
    if (busy || reading || (op == 'download' && !newer)) return;
    final hash = original ? null : remote?['hash'];
    final secret = token;
    final needsBase = op == 'download' && newModel;
    final wantsLanguage = op == 'download' && newLanguage;
    final pickingLanguage = op == 'importLanguage';
    final selectedVersion = offeredLanguage;
    final selectedHash = remote?['languageHash'];
    var languageStep = pickingLanguage;
    final working = op == 'download' || op == 'import' || pickingLanguage;
    setState(() => error = null);
    _mine = true;
    task.begin(switch (op) {
      'remove' ||
      'discardDownload' => tr('Liberando espacio…', 'Freeing space…'),
      'import' => tr('Selecciona el ZIP…', 'Select the ZIP…'),
      'importLanguage' => tr(
        'Selecciona el archivo de lenguaje…',
        'Select the language file…',
      ),
      _ => tr('Conectando con GitHub…', 'Connecting to GitHub…'),
    }, canCancel: working);
    // Desde aquí la tarea sigue aunque se cierre la pantalla.
    Map<String, dynamic>? result;
    String? failure;
    try {
      if (!pickingLanguage && (op != 'download' || needsBase)) {
        result = await phone.invokeMapMethod<String, dynamic>(op, {
          'repo': repository,
          if (hash != null) 'hash': hash,
          if (op == 'download' && secret != null) 'token': secret,
        });
        if (result == null) return;
      }
      // Never fetch the weights again for a language-only release. The base
      // remains usable even if the second transfer is cancelled or interrupted.
      if ((wantsLanguage && !task.waiting) || pickingLanguage) {
        languageStep = true;
        result = await phone.invokeMapMethod<String, dynamic>(
          pickingLanguage ? 'importLanguage' : 'downloadLanguage',
          {
            'repo': repository,
            if (!original && selectedHash != null) 'languageHash': selectedHash,
            if (!original && selectedVersion > 0)
              'languageRevision': selectedVersion,
            if (!pickingLanguage && secret != null) 'token': secret,
          },
        );
        if (result == null) return;
        if (result['installed'] != true ||
            (result['languageRevision'] as int? ?? 0) <
                (original ? 44 : selectedVersion)) {
          throw PlatformException(code: 'integrity');
        }
      }
      if (result == null) return;
      if (mounted) {
        setState(() {
          local = result;
          localIssue = null;
          chat = result?['installed'] == true && working;
          if (op == 'remove') token = null;
        });
      }
    } catch (e) {
      failure = switch (e) {
        PlatformException(code: 'storage') => tr(
          'Falta espacio para instalar el paquete. Libera espacio y vuelve a intentarlo.',
          'There is not enough space to install the package. Free some space and try again.',
        ),
        PlatformException(code: 'access') => tr(
          'GitHub no da acceso al archivo. Comprueba la publicación.',
          'GitHub does not give access to the file. Check the release.',
        ),
        PlatformException(code: 'rate') => tr(
          'GitHub ha limitado las descargas. Inténtalo más tarde.',
          'GitHub has limited the downloads. Try again later.',
        ),
        PlatformException(code: 'integrity') =>
          languageStep
              ? tr(
                  'El lenguaje no es válido o está dañado. Se conserva la versión anterior.',
                  'The language pack is not valid or is damaged. The previous version is kept.',
                )
              : tr(
                  'El archivo es incorrecto o está dañado. Usa el ZIP original de esta versión.',
                  'The file is wrong or damaged. Use the original ZIP of this version.',
                ),
        PlatformException(code: 'cancel') =>
          op == 'import' || pickingLanguage
              ? tr('Importación cancelada.', 'Import cancelled.')
              : tr('Descarga interrumpida.', 'Download interrupted.'),
        PlatformException(code: 'older') => tr(
          'Ya tienes una versión más reciente. Se conserva la instalada.',
          'You already have a newer version. The installed one is kept.',
        ),
        PlatformException(code: 'unpublished') ||
        PlatformException(code: 'changed') => tr(
          'La publicación ha cambiado. Vuelve a buscar actualizaciones.',
          'The release has changed. Check for updates again.',
        ),
        MissingPluginException() ||
        PlatformException(code: 'runtime') => runtimeHint,
        _ =>
          languageStep
              ? tr(
                  'No se pudo instalar el lenguaje. Conservas los datos del modelo y tus expresiones.',
                  'Could not install the language pack. You keep the model data and your expressions.',
                )
              : switch (op) {
                  'import' => tr(
                    'No se pudo leer el paquete. Selecciona el ZIP original sin extraerlo.',
                    'Could not read the package. Select the original ZIP without extracting it.',
                  ),
                  'download' => tr(
                    'No se pudo descargar el paquete. Comprueba la conexión y vuelve a intentarlo.',
                    'Could not download the package. Check the connection and try again.',
                  ),
                  _ => tr(
                    'No se pudieron eliminar los archivos. Vuelve a intentarlo.',
                    'Could not delete the files. Try again.',
                  ),
                },
      };
      if (mounted) {
        setState(() => error = failure);
        await read();
      }
    } finally {
      task.end(failure);
      _mine = false;
      // Nadie mirando: avisa dentro de la app (Android ya avisa fuera).
      if (task.viewers == 0 && working) {
        if (failure != null) {
          say(failure);
        } else if (result != null) {
          say(tr('La IA ya está lista.', 'The AI is ready.'));
        }
      }
    }
  }

  Future<void> cancel() async {
    if (waiting || !busy) return;
    task.stopping(true);
    try {
      await phone.invokeMethod('cancelDownload');
    } catch (_) {
      task.stopping(false);
    }
  }

  Future<void> privateAccess() async {
    String key = '';
    final allow = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Acceso privado', 'Private access')),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(
                'Solo para colaboradores de Alesis124/LifeQuest-IA. El token de lectura se usa para consultar y descargar el paquete y no se guarda en el teléfono.',
                'Only for collaborators of Alesis124/LifeQuest-IA. The read token is used to query and download the package and is not saved on the phone.',
              ),
            ),
            TextField(
              autocorrect: false,
              enableSuggestions: false,
              obscureText: true,
              onChanged: (v) => key = v.trim(),
              decoration: InputDecoration(
                labelText: tr('Token de solo lectura', 'Read-only token'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(tr('Cancelar', 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              if (key.isNotEmpty) Navigator.pop(c, true);
            },
            child: Text(tr('Consultar', 'Check')),
          ),
        ],
      ),
    );
    if (allow == true && mounted) await check(key: key);
    key = '';
  }

  Future<void> remove() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('¿Quitar el modelo?', 'Remove the model?')),
        content: Text(
          tr(
            'Se quitarán el modelo y el paquete de lenguaje. Se conservan tus tareas, notas, conversación y expresiones personales.',
            'The model and the language pack will be removed. Your tasks, notes, conversation and personal expressions are kept.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(tr('Cancelar', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Quitar modelo', 'Remove model')),
          ),
        ],
      ),
    );
    if (yes == true && mounted) await run('remove');
  }

  @override
  Widget build(BuildContext context) {
    final manager = buildManager(context);
    if (!installed) return manager;
    // Keep unsent text and scroll position when the user reviews an update.
    return IndexedStack(
      index: chat ? 0 : 1,
      children: [
        LifeQuestAiPage(
          uid: widget.uid,
          prefs: widget.prefs,
          local: true,
          updateRevision: newModel ? latest : null,
          languageRevision: local?['languageRevision'] as int?,
          nextLanguage: newLanguage ? offeredLanguage : null,
          manageModel: () {
            FocusScope.of(context).unfocus();
            setState(() => chat = false);
          },
        ),
        if (chat) const SizedBox.shrink() else manager,
      ],
    );
  }

  Widget buildManager(BuildContext context) {
    final colors = context.lq;
    final spec = newModel ? remote : local;
    final size = spec?['size'] as num?;
    final disk = spec?['disk'] as num?;
    final danger = Theme.of(context).colorScheme.error;
    // Both calls use the same Android installer. A missing class cannot
    // be repaired by importing a model or providing a GitHub token.
    if (localIssue == runtimeHint ||
        error == runtimeHint ||
        (catalogIssue == runtimeHint && !installed)) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('Asistente IA', 'AI assistant'))),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Icon(Icons.info_outline, color: colors.lilac, size: 44),
              const SizedBox(height: 16),
              Text(runtimeHint, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: busy || reading || checking
                    ? null
                    : () {
                        unawaited(read(auto: true));
                        unawaited(check());
                      },
                child: Text(tr('Reintentar', 'Retry')),
              ),
              if (installed)
                TextButton(
                  onPressed: () => setState(() => chat = true),
                  child: Text(tr('Abrir asistente', 'Open assistant')),
                ),
            ],
          ),
        ),
      );
    }
    final start = installed
        ? tr('Actualizar IA', 'Update AI')
        : tr('Descargar IA', 'Download AI');
    return Scaffold(
      appBar: AppBar(title: Text(tr('Asistente IA', 'AI assistant'))),
      body: SafeArea(
        child: SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: CircleAvatar(
                      radius: 30,
                      backgroundColor: colors.selected,
                      child: Icon(
                        Icons.auto_awesome_rounded,
                        color: colors.lilac,
                        size: 31,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    installed
                        ? (newer
                              ? tr(
                                  'Actualización disponible',
                                  'Update available',
                                )
                              : tr('IA instalada', 'AI installed'))
                        : reading
                        ? tr('Asistente local', 'Local assistant')
                        : tr(
                            'Instala la IA en tu móvil',
                            'Install the AI on your phone',
                          ),
                    style: const TextStyle(
                      fontSize: 26,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    installed
                        ? tr(
                            'Puedes seguir usando la IA sin conexión. Tus conversaciones se conservan al actualizar.',
                            'You can keep using the AI offline. Your conversations are kept when updating.',
                          )
                        : tr(
                            'Escribe tus planes y recibe propuestas de tareas. Una vez instalada, la IA funciona sin conexión.',
                            'Write your plans, in Spanish, and get task proposals. Once installed, the AI works offline.',
                          ),
                    style: TextStyle(
                      color: colors.subtle,
                      fontSize: 16,
                      height: 1.42,
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (spec != null)
                    Panel(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Heading(
                            Text(
                              tr('Modelo local', 'Local model'),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (installed)
                            Text(
                              tr(
                                'Datos instalados · v$current',
                                'Installed data · v$current',
                              ),
                            ),
                          if (newModel)
                            Text(
                              tr(
                                'Datos disponibles · v$latest',
                                'Available data · v$latest',
                              ),
                              style: TextStyle(color: colors.mint),
                            ),
                          if (language > 0)
                            Text(
                              tr(
                                'Lenguaje instalado · IA $language',
                                'Installed language pack · AI $language',
                              ),
                            ),
                          if (newLanguage)
                            Text(
                              tr(
                                'Lenguaje disponible · IA $offeredLanguage',
                                'Available language pack · AI $offeredLanguage',
                              ),
                              style: TextStyle(color: colors.mint),
                            ),
                          if (installed &&
                              language == 0 &&
                              local?['languageRevision'] != null &&
                              !newLanguage)
                            Text(
                              tr(
                                'Modelo base activo. Puedes añadir el lenguaje cuando esté disponible.',
                                'Base model active. You can add the language pack when it is available.',
                              ),
                              style: TextStyle(color: colors.subtle),
                            ),
                          if (remote != null &&
                              remote?['legacy'] != true &&
                              remote?['languageSkipped'] != true &&
                              !newer &&
                              (language > 0 ||
                                  local?['languageRevision'] == null) &&
                              remote?['skipped'] != true)
                            Text(
                              current > latest
                                  ? tr(
                                      'La versión instalada es más reciente',
                                      'The installed version is newer',
                                    )
                                  : tr(
                                      'Tienes la última versión compatible',
                                      'You have the latest compatible version',
                                    ),
                              style: TextStyle(color: colors.mint),
                            ),
                          if (!installed && !newer)
                            Text(
                              tr(
                                'Paquete inicial · Datos v1',
                                'Initial package · Data v1',
                              ),
                            ),
                          if (size != null && disk != null) ...[
                            const Divider(height: 24),
                            if (newModel || !installed)
                              Text(
                                tr(
                                  'Descarga · ${mb(size + languageBytes)} MB',
                                  'Download · ${mb(size + languageBytes)} MB',
                                ),
                              ),
                            if (newLanguage)
                              Text(
                                newModel
                                    ? tr(
                                        'Incluye ${weight(languageBytes)} de lenguaje.',
                                        'Includes ${weight(languageBytes)} of language pack.',
                                      )
                                    : tr(
                                        'Solo lenguaje · ${weight(languageBytes)} de descarga',
                                        'Language pack only · ${weight(languageBytes)} download',
                                      ),
                              ),
                            if (newLanguage && !newModel)
                              Text(
                                tr(
                                  'Se reutiliza el modelo que ya está en tu teléfono.',
                                  'The model already on your phone is reused.',
                                ),
                              ),
                            Text(
                              tr(
                                'En el teléfono · ${mb(disk + (newLanguage ? languageBytes : (local?['languageSize'] as int? ?? 0)))} MB',
                                'On the phone · ${mb(disk + (newLanguage ? languageBytes : (local?['languageSize'] as int? ?? 0)))} MB',
                              ),
                            ),
                            if (newModel || !installed)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  tr(
                                    'Reserva ${((disk + size + languageBytes + 8000000) / 1000000).ceil()} MB libres durante la instalación.',
                                    'Keep ${((disk + size + languageBytes + 8000000) / 1000000).ceil()} MB free during installation.',
                                  ),
                                  style: TextStyle(
                                    color: colors.subtle,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                          ],
                          if (!busy && partial > 0)
                            Text(
                              tr(
                                'Descargados ${mb(partial)} MB',
                                '${mb(partial)} MB downloaded',
                              ),
                              style: TextStyle(color: colors.gold),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),
                  if (localIssue != null) ...[
                    Text(localIssue!, style: TextStyle(color: danger)),
                    TextButton(
                      onPressed: busy || reading
                          ? null
                          : () => read(auto: true),
                      child: Text(tr('Reintentar', 'Retry')),
                    ),
                  ],
                  if (error != null)
                    Announce(
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(error!, style: TextStyle(color: danger)),
                      ),
                    ),
                  if (busy) ...[
                    Text(
                      value == null
                          ? stage
                          : '$stage · ${(value! * 100).floor()} %',
                      key: const Key('stage'),
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: value,
                      minHeight: 7,
                      borderRadius: BorderRadius.circular(9),
                      semanticsLabel: stage,
                    ),
                    if (cancellable)
                      Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Text(
                          tr(
                            'Puedes salir de esta pantalla o minimizar la app: seguirá y te avisará.',
                            'You can leave this screen or minimise the app: it will carry on and let you know.',
                          ),
                        ),
                      ),
                    if (cancellable)
                      TextButton(
                        onPressed: waiting ? null : cancel,
                        child: Text(
                          waiting
                              ? tr('Cancelando…', 'Cancelling…')
                              : tr('Cancelar', 'Cancel'),
                        ),
                      ),
                  ] else ...[
                    if (reading || checking) ...[
                      Text(
                        reading
                            ? tr(
                                'Consultando el dispositivo…',
                                'Checking the device…',
                              )
                            : tr(
                                'Buscando actualizaciones…',
                                'Checking for updates…',
                              ),
                      ),
                      const SizedBox(height: 10),
                      const LoadingBar(),
                      const SizedBox(height: 12),
                    ],
                    if (requiresEngine > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          tr(
                            'Para usar la IA $requiresEngine necesitas actualizar LifeQuest. La versión compatible sigue disponible.',
                            'To use AI $requiresEngine you need to update LifeQuest. The compatible version is still available.',
                          ),
                        ),
                      ),
                    if (remote?['legacy'] == true && offeredLanguage == 0)
                      Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text(
                          tr(
                            'El repositorio de IA aún no ofrece el lenguaje. Puedes usar el modelo original e importar el archivo de la IA 44.',
                            'The AI repository does not offer the language pack yet. You can use the original model and import the AI 44 file.',
                          ),
                        ),
                      ),
                    if (remote?['available'] == false && !installed)
                      Text(
                        tr(
                          'Se ha publicado el lenguaje, pero falta el modelo base. Puedes importar el ZIP inicial.',
                          'The language pack has been published, but the base model is missing. You can import the initial ZIP.',
                        ),
                      ),
                    if (catalogIssue != null ||
                        remote?['skipped'] == true ||
                        remote?['languageSkipped'] == true)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          catalogIssue ??
                              tr(
                                'Se ha omitido una publicación incompleta.',
                                'An incomplete release has been skipped.',
                              ),
                          style: TextStyle(color: colors.subtle),
                        ),
                      ),
                    if (newer && !reading)
                      FilledButton.icon(
                        onPressed: () => run('download'),
                        icon: const Icon(Icons.download),
                        label: Text(
                          partial > 0
                              ? tr('Reanudar descarga', 'Resume download')
                              : start,
                        ),
                      ),
                    if (installed &&
                        language == 0 &&
                        !checking &&
                        local?['languageRevision'] != null)
                      TextButton.icon(
                        onPressed: () => run('importLanguage', original: true),
                        icon: const Icon(Icons.file_open_outlined),
                        label: Text(
                          tr(
                            'Importar IA 44 desde un JSON',
                            'Import AI 44 from a JSON',
                          ),
                        ),
                      ),
                    if (installed)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: FilledButton.tonal(
                          onPressed: () => setState(() => chat = true),
                          child: Text(tr('Abrir asistente', 'Open assistant')),
                        ),
                      ),
                    if (!reading && (!installed || newModel)) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => run('import'),
                        icon: const Icon(Icons.folder_open_outlined),
                        label: Text(
                          tr('Instalar desde un ZIP', 'Install from a ZIP'),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        spec?['name'] as String? ?? 'LifeQuest-IA40-datos.zip',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: colors.subtle),
                      ),
                      if (!installed && latest > 1)
                        TextButton(
                          onPressed: () => run('import', original: true),
                          child: Text(
                            tr(
                              'Importar el paquete inicial v1',
                              'Import the initial package v1',
                            ),
                          ),
                        ),
                    ],
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: checking ? null : () => check(),
                      icon: const Icon(Icons.refresh),
                      label: Text(
                        tr('Buscar actualizaciones', 'Check for updates'),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        try {
                          await phone.invokeMethod('openRelease', {
                            'repo': repository,
                          });
                        } catch (_) {
                          if (mounted)
                            setState(
                              () => error = tr(
                                'No se pudo abrir GitHub.',
                                'Could not open GitHub.',
                              ),
                            );
                        }
                      },
                      child: const Text(
                        'GitHub · $repository',
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (repository == 'Alesis124/LifeQuest-IA' && needsAccess)
                      TextButton(
                        onPressed: checking ? null : privateAccess,
                        child: Text(tr('Acceso privado', 'Private access')),
                      ),
                    if ((local?['partial'] ?? 0) > 0)
                      TextButton(
                        onPressed: () => run('discardDownload'),
                        child: Text(
                          tr(
                            'Borrar descarga parcial',
                            'Delete partial download',
                          ),
                        ),
                      ),
                    if (installed)
                      TextButton(
                        onPressed: remove,
                        child: Text(tr('Quitar modelo', 'Remove model')),
                      ),
                  ],
                  TextButton(
                    onPressed: () => Navigator.pop(context, 'en'),
                    child: Text(
                      tr(
                        'Usar el asistente en inglés',
                        'Use the English assistant',
                      ),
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
