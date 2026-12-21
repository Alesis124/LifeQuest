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
  static const repository = String.fromEnvironment(
    'MODEL_REPO',
    defaultValue: 'Alesis124/LifeQuest',
  );
  Map? data;
  bool busy = false, chat = false, waiting = false;
  String? error;
  String stage = 'Preparando…';
  double? value;
  String mb(num n) => (n / 1000000).toStringAsFixed(2).replaceAll('.', ',');
  @override
  void initState() {
    super.initState();
    phone.setMethodCallHandler((c) async {
      if (!mounted || c.method != 'progress' || !busy) return;
      final a = c.arguments as Map;
      setState(() {
        stage =
            const {
              'download': 'Descargando',
              'import': 'Leyendo archivo',
              'verify': 'Verificando',
              'install': 'Instalando',
            }[a['stage']] ??
            'Preparando';
        value = a['stage'] == 'verify'
            ? null
            : (a['done'] as num) / (a['total'] as num);
      });
    });
    read(auto: true);
  }

  Future<void> read({bool auto = false}) async {
    try {
      final r = await phone.invokeMapMethod('model');
      if (!mounted) return;
      setState(() {
        data = r;
        chat = auto && r?['installed'] == true;
      });
    } catch (_) {
      if (mounted)
        setState(
          () => error =
              'No se pudo consultar la instalación en este dispositivo.',
        );
    }
  }

  @override
  void dispose() {
    phone.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> run(String op, {String? key}) async {
    if (busy) return;
    setState(() {
      stage = op == 'remove'
          ? 'Liberando espacio…'
          : op == 'import'
          ? 'Selecciona el ZIP…'
          : 'Conectando con GitHub…';
      busy = true;
      value = null;
      error = null;
      waiting = false;
    });
    try {
      final result = await phone.invokeMapMethod(op, {
        'repo': repository,
        if (key != null) 'token': key,
      });
      if (!mounted) return;
      if (result != null)
        setState(() {
          data = result;
          chat = op != 'remove' && result['installed'] == true;
        });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(
        () => error = switch (e.code) {
          'storage' =>
            'Falta espacio para instalar el paquete. Libera espacio y vuelve a intentarlo.',
          'access' =>
            'GitHub no da acceso a esta versión. Comprueba que se haya publicado. Si tienes el ZIP, puedes importarlo desde el móvil.',
          'integrity' =>
            'El archivo es incorrecto o está dañado. Descarga el ZIP original de esta versión.',
          'cancel' =>
            op == 'import'
                ? 'Importación cancelada.'
                : 'Descarga interrumpida. Puedes volver a intentarlo.',
          _ =>
            op == 'import'
                ? 'No se pudo leer el paquete. Selecciona el ZIP original sin extraerlo.'
                : 'No se pudo completar la operación. Comprueba la conexión y vuelve a intentarlo.',
        },
      );
      await read();
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudo completar la operación.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> download() async {
    if (repository != 'Alesis124/LifeQuest') return run('download');
    final option = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => ListView(
        shrinkWrap: true,
        children: [
          const ListTile(
            title: Text(
              'Descargar desde GitHub',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              'La publicación debe estar disponible en Alesis124/LifeQuest. Si el repositorio sigue siendo privado, necesitas acceso. Si ya tienes el ZIP, puedes instalarlo sin iniciar sesión.',
            ),
          ),
          ListTile(
            leading: Icon(Icons.folder_open_outlined, color: context.lq.mint),
            title: const Text('Elegir el ZIP del teléfono'),
            onTap: () => Navigator.pop(c, 'import'),
          ),
          ListTile(
            leading: Icon(Icons.lock_outline, color: context.lq.lilac),
            title: const Text('Tengo acceso privado'),
            subtitle: const Text('Usar un token temporal de solo lectura'),
            onTap: () => Navigator.pop(c, 'private'),
          ),
          ListTile(
            leading: Icon(Icons.public, color: context.lq.subtle),
            title: const Text('Descargar de la publicación pública'),
            subtitle: const Text(
              'Disponible cuando el repositorio sea público',
            ),
            onTap: () => Navigator.pop(c, 'download'),
          ),
        ],
      ),
    );
    if (option == null || !mounted) return;
    if (option == 'private') return privateDownload();
    return run(option);
  }

  Future<void> privateDownload() async {
    String token = '';
    final allow = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Acceso privado'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Solo para colaboradores de Alesis124/LifeQuest. Usa un token temporal de GitHub con lectura de contenido de este repositorio. Se usa una vez y no se guarda. También puedes importar el ZIP sin introducir credenciales.',
              ),
              const SizedBox(height: 12),
              TextField(
                autocorrect: false,
                enableSuggestions: false,
                obscureText: true,
                onChanged: (v) => token = v.trim(),
                decoration: const InputDecoration(
                  labelText: 'Token de solo lectura',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (token.isNotEmpty) Navigator.pop(c, true);
            },
            child: const Text('Descargar'),
          ),
        ],
      ),
    );
    if (allow == true && mounted) await run('download', key: token);
    token = '';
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
    if (chat)
      return LifeQuestAiPage(
        uid: widget.uid,
        prefs: widget.prefs,
        local: true,
        manageModel: () => setState(() => chat = false),
      );
    final ready = data?['installed'] == true;
    final partial = (data?['partial'] ?? 0) as num;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Asistente IA')),
        body: SafeArea(
          child: SingleChildScrollView(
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
                        backgroundColor: context.lq.selected,
                        child: Icon(
                          Icons.auto_awesome_rounded,
                          color: context.lq.lilac,
                          size: 31,
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      ready ? 'IA instalada' : 'Instala la IA en tu móvil',
                      style: const TextStyle(
                        fontSize: 28,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      ready
                          ? 'El modelo está en este teléfono. Puedes usarlo en modo avión.'
                          : 'Escribe tus planes y recibe propuestas de tareas. La IA es opcional y, una vez instalada, funciona sin conexión.',
                      style: TextStyle(
                        color: context.lq.subtle,
                        fontSize: 16,
                        height: 1.42,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (data != null)
                      Panel(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  ready
                                      ? Icons.check_circle_outline
                                      : Icons.download_rounded,
                                  color: context.lq.mint,
                                ),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Text(
                                    'LifeQuest IA 41',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 28),
                            if (!ready)
                              Text('Descarga  ·  ${mb(data!['size'])} MB'),
                            Text('En el teléfono  ·  ${mb(data!['disk'])} MB'),
                            if (!ready)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Text(
                                  'Reserva ${((data!['disk'] + data!['size'] + 8000000) / 1000000).ceil()} MB libres durante la instalación. Después se borra la copia temporal.',
                                  style: TextStyle(
                                    color: context.lq.subtle,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            if (!busy && !ready && partial > 0)
                              Text(
                                'Descargados ${mb(partial)} MB',
                                style: TextStyle(color: context.lq.gold),
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 18),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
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
                      ),
                      const SizedBox(height: 10),
                      if (!stage.startsWith('Liberando'))
                        TextButton(
                          onPressed: waiting
                              ? null
                              : () {
                                  setState(() => waiting = true);
                                  phone.invokeMethod('cancelDownload');
                                },
                          child: Text(waiting ? 'Cancelando…' : 'Cancelar'),
                        ),
                    ] else if (data == null) ...[
                      if (error == null)
                        const Center(child: CircularProgressIndicator())
                      else
                        OutlinedButton(
                          onPressed: () {
                            setState(() => error = null);
                            read();
                          },
                          child: const Text('Reintentar'),
                        ),
                    ] else if (ready) ...[
                      FilledButton(
                        onPressed: () => setState(() => chat = true),
                        child: const Text('Abrir asistente'),
                      ),
                      TextButton(
                        onPressed: remove,
                        child: const Text('Quitar modelo'),
                      ),
                    ] else ...[
                      FilledButton.icon(
                        onPressed: download,
                        icon: const Icon(Icons.download),
                        label: Text(
                          partial > 0 ? 'Reanudar descarga' : 'Descargar IA',
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => run('import'),
                        icon: const Icon(Icons.folder_open_outlined),
                        label: const Text('Instalar desde un ZIP'),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Origen · GitHub / $repository',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: context.lq.subtle,
                          fontSize: 13,
                        ),
                      ),
                      if (repository == 'Alesis124/LifeQuest')
                        TextButton(
                          onPressed: () async {
                            try {
                              await phone.invokeMethod('openRelease');
                            } catch (_) {
                              if (mounted)
                                setState(
                                  () => error = 'No se pudo abrir GitHub.',
                                );
                            }
                          },
                          child: const Text('Ver publicación en GitHub'),
                        ),
                      if (partial > 0)
                        TextButton(
                          onPressed: () => run('remove'),
                          child: const Text('Borrar descarga parcial'),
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
