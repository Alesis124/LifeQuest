import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'lifequest_ai_page.dart';
import 'phone.dart';
import 'style.dart';

class ModelInstall extends StatefulWidget {
  final String uid;
  final SharedPreferences prefs;
  const ModelInstall({super.key, required this.uid, required this.prefs});

  @override
  State<ModelInstall> createState() => _InstallState();
}

class _InstallState extends State<ModelInstall> {
  static const runtimeHint =
      'Android no pudo cargar el instalador de la IA. Actualiza LifeQuest sin borrar los datos de la aplicación.';
  static const repository = String.fromEnvironment(
    'MODEL_REPO',
    defaultValue: 'Alesis124/LifeQuest',
  );
  Map<String, dynamic>? local, remote;
  String? localIssue, catalogIssue, error, token;
  bool chat = false, reading = true, checking = false, needsAccess = false;
  int requiresEngine = 0;
  bool busy = false, waiting = false, cancellable = false;
  double? value;
  String stage = '';
  String mb(num n) => (n / 1000000).toStringAsFixed(2).replaceAll('.', ',');
  bool get installed => local?['installed'] == true;
  int get current => installed ? (local?['installedRevision'] as int? ?? 1) : 0;
  int get latest => remote?['revision'] as int? ?? 0;
  bool get newer => latest > current;
  num get partial => local?['partialHash'] == remote?['hash']
      ? (local?['partial'] as num? ?? 0)
      : 0;

  @override
  void initState() {
    super.initState();
    phone.setMethodCallHandler((c) async {
      if (!mounted || c.method != 'progress' || !busy) return;
      final a = c.arguments as Map;
      final total = a['total'] as num;
      setState(() {
        stage =
            const {
              'download': 'Descargando',
              'import': 'Leyendo archivo',
              'verify': 'Verificando',
              'install': 'Instalando',
            }[a['stage']] ??
            'Preparando';
        value = a['stage'] == 'verify' || total <= 0
            ? null
            : ((a['done'] as num) / total).clamp(0.0, 1.0);
      });
    });
    // The local assistant opens without waiting for GitHub. Either operation
    // can fail without blocking the other, including on the very first visit.
    unawaited(read(auto: true));
    unawaited(check());
  }

  @override
  void dispose() {
    token = null;
    phone.setMethodCallHandler(null);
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
              ? 'No se pudo restaurar la instalación anterior. Revisa el espacio libre y reintenta.'
              : 'No se pudo leer el estado local (${e is PlatformException ? e.code : e.runtimeType}). Puedes volver a consultarlo o instalar desde un ZIP.',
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
      if (result?['available'] == false) {
        setState(
          () => catalogIssue =
              'Aún no hay un paquete compatible publicado en GitHub.',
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
            PlatformException(code: 'access') =>
              'GitHub no da acceso a las publicaciones del repositorio.',
            PlatformException(code: 'rate') => 'GitHub ha limitado las consultas. Vuelve a buscar en unos minutos.',
            PlatformException(code: 'integrity') || FormatException() => 'La publicación no contiene un paquete válido para esta versión de LifeQuest.',
            _ => 'No se pudo consultar GitHub. Comprueba la conexión o inténtalo más tarde.',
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
    setState(() {
      stage = switch (op) {
        'remove' || 'discardDownload' => 'Liberando espacio…',
        'import' => 'Selecciona el ZIP…',
        _ => 'Conectando con GitHub…',
      };
      busy = true;
      value = null;
      error = null;
      waiting = false;
      cancellable = op == 'download' || op == 'import';
    });
    try {
      final result = await phone.invokeMapMethod<String, dynamic>(op, {
        'repo': repository,
        if (hash != null) 'hash': hash,
        if (op == 'download' && secret != null) 'token': secret,
      });
      if (!mounted || result == null) return;
      setState(() {
        local = result;
        localIssue = null;
        chat = installed && cancellable;
        if (chat || op == 'remove') token = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(
        () => error = switch (e) {
          PlatformException(code: 'storage') => 'Falta espacio para instalar el paquete. Libera espacio y vuelve a intentarlo.',
          PlatformException(code: 'access') =>
            'GitHub no da acceso al archivo. Comprueba la publicación.',
          PlatformException(code: 'rate') =>
            'GitHub ha limitado las descargas. Inténtalo más tarde.',
          PlatformException(code: 'integrity') => 'El archivo es incorrecto o está dañado. Usa el ZIP original de esta versión.',
          PlatformException(code: 'cancel') =>
            op == 'import'
                ? 'Importación cancelada.'
                : 'Descarga interrumpida.',
          PlatformException(code: 'older') =>
            'Ya tienes una versión más reciente. Se conserva la instalada.',
          PlatformException(code: 'unpublished') ||
          PlatformException(
            code: 'changed',
          ) => 'La publicación ha cambiado. Vuelve a buscar actualizaciones.',
          MissingPluginException() ||
          PlatformException(code: 'runtime') => runtimeHint,
          _ => switch (op) {
            'import' => 'No se pudo leer el paquete. Selecciona el ZIP original sin extraerlo.',
            'download' => 'No se pudo descargar el paquete. Comprueba la conexión y vuelve a intentarlo.',
            _ => 'No se pudieron eliminar los archivos. Vuelve a intentarlo.',
          },
        },
      );
      await read();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> cancel() async {
    if (waiting || !busy) return;
    setState(() => waiting = true);
    try {
      await phone.invokeMethod('cancelDownload');
    } catch (_) {
      if (mounted) setState(() => waiting = false);
    }
  }

  Future<void> privateAccess() async {
    String key = '';
    final allow = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Acceso privado'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Solo para colaboradores de Alesis124/LifeQuest. El token de lectura se usa para consultar y descargar el paquete y no se guarda en el teléfono.',
            ),
            TextField(
              autocorrect: false,
              enableSuggestions: false,
              obscureText: true,
              onChanged: (v) => key = v.trim(),
              decoration: const InputDecoration(
                labelText: 'Token de solo lectura',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (key.isNotEmpty) Navigator.pop(c, true);
            },
            child: const Text('Consultar'),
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
        title: const Text('¿Quitar el modelo?'),
        content: const Text(
          'Se conservan tus tareas, notas y conversación. Para usar de nuevo la IA tendrás que instalar sus datos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Quitar modelo'),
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
          updateRevision: newer ? latest : null,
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
    final spec = newer ? remote : local;
    final size = spec?['size'] as num?;
    final disk = spec?['disk'] as num?;
    final danger = Theme.of(context).colorScheme.error;
    // Both calls use the same Android installer. A missing class cannot
    // be repaired by importing a model or providing a GitHub token.
    if (localIssue == runtimeHint ||
        error == runtimeHint ||
        (catalogIssue == runtimeHint && !installed)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Asistente IA')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Icon(Icons.info_outline, color: colors.lilac, size: 44),
              const SizedBox(height: 16),
              const Text(runtimeHint, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: busy || reading || checking
                    ? null
                    : () {
                        unawaited(read(auto: true));
                        unawaited(check());
                      },
                child: const Text('Reintentar'),
              ),
              if (installed)
                TextButton(
                  onPressed: () => setState(() => chat = true),
                  child: const Text('Abrir asistente'),
                ),
            ],
          ),
        ),
      );
    }
    final start = installed ? 'Actualizar IA' : 'Descargar IA';
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Asistente IA')),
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
                                ? 'Actualización disponible'
                                : 'IA instalada')
                          : reading
                          ? 'Asistente local'
                          : 'Instala la IA en tu móvil',
                      style: const TextStyle(
                        fontSize: 26,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      installed
                          ? 'Puedes seguir usando la IA sin conexión. Tus conversaciones se conservan al actualizar.'
                          : 'Escribe tus planes y recibe propuestas de tareas. Una vez instalada, la IA funciona sin conexión.',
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
                            Text(
                              'Datos de IA · motor ${spec['engine'] ?? 41}',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (installed) Text('Datos instalados · v$current'),
                            if (newer)
                              Text(
                                'Datos disponibles · v$latest',
                                style: TextStyle(color: colors.mint),
                              ),
                            if (remote != null &&
                                !newer &&
                                remote?['skipped'] != true)
                              Text(
                                current > latest
                                    ? 'La versión instalada es más reciente'
                                    : 'Tienes la última versión compatible',
                                style: TextStyle(color: colors.mint),
                              ),
                            if (!installed && !newer)
                              const Text('Paquete inicial · Datos v1'),
                            if (size != null && disk != null) ...[
                              const Divider(height: 24),
                              if (newer || !installed)
                                Text('Descarga · ${mb(size)} MB'),
                              Text('En el teléfono · ${mb(disk)} MB'),
                              if (newer || !installed)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(
                                    'Reserva ${((disk + size + 8000000) / 1000000).ceil()} MB libres durante la instalación.',
                                    style: TextStyle(
                                      color: colors.subtle,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                            ],
                            if (!busy && partial > 0)
                              Text(
                                'Descargados ${mb(partial)} MB',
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
                        child: const Text('Reintentar'),
                      ),
                    ],
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(error!, style: TextStyle(color: danger)),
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
                      ),
                      if (cancellable)
                        TextButton(
                          onPressed: waiting ? null : cancel,
                          child: Text(waiting ? 'Cancelando…' : 'Cancelar'),
                        ),
                    ] else ...[
                      if (reading || checking) ...[
                        Text(
                          reading
                              ? 'Consultando el dispositivo…'
                              : 'Buscando actualizaciones…',
                        ),
                        const SizedBox(height: 10),
                        const LinearProgressIndicator(),
                        const SizedBox(height: 12),
                      ],
                      if (requiresEngine > 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            'Para usar la IA $requiresEngine necesitas actualizar LifeQuest. Puedes seguir utilizando la IA 41.',
                          ),
                        ),
                      if (catalogIssue != null || remote?['skipped'] == true)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            catalogIssue ??
                                'Se ha omitido una publicación incompleta.',
                            style: TextStyle(color: colors.subtle),
                          ),
                        ),
                      if (newer && !reading)
                        FilledButton.icon(
                          onPressed: () => run('download'),
                          icon: const Icon(Icons.download),
                          label: Text(
                            partial > 0 ? 'Reanudar descarga' : start,
                          ),
                        ),
                      if (installed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: FilledButton.tonal(
                            onPressed: () => setState(() => chat = true),
                            child: const Text('Abrir asistente'),
                          ),
                        ),
                      if (!reading && (!installed || newer)) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => run('import'),
                          icon: const Icon(Icons.folder_open_outlined),
                          label: const Text('Instalar desde un ZIP'),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          spec?['name'] as String? ??
                              'LifeQuest-IA40-datos.zip',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: colors.subtle),
                        ),
                        if (!installed && latest > 1)
                          TextButton(
                            onPressed: () => run('import', original: true),
                            child: const Text('Importar el paquete inicial v1'),
                          ),
                      ],
                      const SizedBox(height: 10),
                      TextButton.icon(
                        onPressed: checking ? null : () => check(),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Buscar actualizaciones'),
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
                                () => error = 'No se pudo abrir GitHub.',
                              );
                          }
                        },
                        child: const Text(
                          'GitHub · $repository',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      if (repository == 'Alesis124/LifeQuest' && needsAccess)
                        TextButton(
                          onPressed: checking ? null : privateAccess,
                          child: const Text('Acceso privado'),
                        ),
                      if ((local?['partial'] ?? 0) > 0)
                        TextButton(
                          onPressed: () => run('discardDownload'),
                          child: const Text('Borrar descarga parcial'),
                        ),
                      if (installed)
                        TextButton(
                          onPressed: remove,
                          child: const Text('Quitar modelo'),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
