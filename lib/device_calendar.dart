import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'model.dart';
import 'style.dart';
import 'phone.dart';
import 'calendar_link.dart';

class DeviceCalendar extends StatefulWidget {
  final DateTime day;
  final Game game;
  final SharedPreferences prefs;
  final String scope;
  final int revision;
  final ValueChanged<VoidCallback> changed;
  const DeviceCalendar({
    super.key,
    required this.day,
    required this.game,
    required this.prefs,
    required this.scope,
    required this.revision,
    required this.changed,
  });
  @override
  State<DeviceCalendar> createState() => _DeviceCalendarState();
}

class _DeviceCalendarState extends State<DeviceCalendar>
    with WidgetsBindingObserver {
  bool busy = false, again = false;
  String? warning;
  Map? calendar;
  List<Map> events = [];
  Map<String, dynamic> links = {};
  final issues = <String, String>{};
  String get key => 'google-device-v1-${widget.scope}';
  String get linkKey =>
      jsonEncode([key, calendar!['id'], calendar!['account']]);
  EventData get base => {
    'calendar': calendar!['id'],
    'account': calendar!['account'],
  };
  Quest? quest(String id) =>
      widget.game.quests.where((q) => q.id == id).firstOrNull;
  bool eligible(Quest q) =>
      q.frequency == 'once' &&
      !q.medication &&
      !widget.game.moved.containsKey('${q.id}@${q.start}');
  String? linked(Map event) => links.entries
      .where(
        (l) =>
            l.value['event'] == event['id'] &&
            (l.value['occurrence'] == null ||
                l.value['occurrence'] == event['start']),
      )
      .firstOrNull
      ?.key;
  void message(String text) {
    if (mounted)
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    try {
      final raw = widget.prefs.getString(key);
      if (raw != null) {
        calendar = jsonDecode(raw);
        readLinks();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) refresh();
        });
      }
    } catch (_) {
      calendar = null;
      warning = 'Vuelve a elegir tu calendario.';
    }
  }

  void readLinks() {
    links = Map<String, dynamic>.from(
      jsonDecode(widget.prefs.getString(linkKey) ?? '{}'),
    );
  }

  Future<void> persist() async {
    if (!await widget.prefs.setString(linkKey, jsonEncode(links)))
      throw StateError('storage');
  }

  @override
  void didUpdateWidget(DeviceCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (dayKey(widget.day) != dayKey(oldWidget.day) ||
        widget.revision != oldWidget.revision) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) refresh();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy || !mounted) return;
    setState(() {
      busy = true;
      warning = null;
    });
    try {
      await action();
    } on PlatformException catch (e) {
      warning = e.code == 'permission'
          ? 'Comprueba el permiso y que el calendario siga visible y sincronizado.'
          : 'No se pudo completar la sincronización. Actualiza la agenda para comprobar los cambios.';
    } on FormatException {
      warning = 'Esa fecha, hora o título no se puede representar como tarea.';
    } catch (_) {
      warning =
          'No se pudo guardar el vínculo. Comprueba el calendario y el espacio disponible.';
    } finally {
      if (mounted) {
        setState(() => busy = false);
        if (again) {
          again = false;
          refresh();
        }
      }
    }
  }

  Future<void> connect() => run(() async {
    if (!await permit(context, 'calendar') || !mounted) return;
    final options = await phone.invokeListMethod('calendars') ?? [];
    if (!mounted) return;
    if (options.isEmpty) {
      warning =
          'No hay calendarios de Google visibles. Activa la sincronización de Calendario en tu cuenta de Google y vuelve a intentarlo.';
      return;
    }
    final choice = await showModalBottomSheet<Map>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (c) => ListView(
        shrinkWrap: true,
        children: [
          const ListTile(
            title: Text(
              'Elige un calendario de Google',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
          ),
          for (final v in options)
            ListTile(
              leading: const Icon(Icons.calendar_today_outlined, color: mint),
              title: Text(v['label']),
              subtitle: Text(
                v['account'] + (v['write'] == true ? '' : ' · Solo lectura'),
              ),
              onTap: () => Navigator.pop(c, v as Map),
            ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    calendar = choice;
    events = [];
    issues.clear();
    links = {};
    readLinks();
    await widget.prefs.setString(key, jsonEncode(choice));
    again = true;
  });
  Future<void> disconnect() => run(() async {
    await widget.prefs.remove(key);
    calendar = null;
    links = {};
    events = [];
    issues.clear();
    message('Sincronización pausada. Tus tareas y eventos se conservan.');
  });
  Future<void> write(Quest q, {int? id, Map? previous}) async {
    final payload = asEvent(q, previous: previous);
    // Keep the sent snapshot even if a task is edited while the provider writes.
    final stamp = questStamp(q);
    final prefs = widget.prefs;
    final recordKey = linkKey;
    final assigned = await phone.invokeMethod<int>('writeEvent', {
      ...base,
      ...payload,
      if (id != null) 'id': id,
      if (previous != null) ...{
        'wasTitle': previous['title'],
        'wasStart': previous['start'],
        'wasEnd': previous['end'],
        'wasAll': previous['all'],
      },
    });
    if (assigned == null) throw StateError('provider');
    links[q.id] = {
      'event': assigned,
      'task': stamp,
      'remote': eventStamp(payload),
      'out': true,
    };
    if (!await prefs.setString(recordKey, jsonEncode(links)))
      throw StateError('storage');
  }

  Future<void> refresh() async {
    if (!mounted || calendar == null) return;
    if (busy) {
      again = true;
      return;
    }
    await run(() async {
      final day = widget.day;
      final rows = await phone.invokeListMethod('calendars') ?? [];
      if (!mounted) return;
      final current = rows
          .where(
            (c) =>
                c['id'] == calendar!['id'] &&
                c['account'] == calendar!['account'],
          )
          .firstOrNull;
      if (current == null) {
        events = [];
        warning =
            'Calendario no disponible. Elige otro o revisa la sincronización en Android.';
        return;
      }
      calendar = current;
      issues.clear();
      for (final id in links.keys.toList()) {
        if (!mounted) return;
        final link = links[id] as Map;
        if (link['copy'] == true) continue;
        final remote = await phone.invokeMapMethod('event', {
          ...base,
          'id': link['event'],
        });
        if (!mounted) return;
        final q = quest(id);
        if (q == null || !eligible(q)) {
          issues[id] =
              'La tarea se eliminó, se aplazó o cambió de tipo. Se conserva el evento.';
          continue;
        }
        final way = direction(link, q, remote);
        if (way == Direction.none) continue;
        if (way == Direction.unavailable) {
          issues[id] =
              'Evento eliminado, recurrente o de otro organizador. Se conserva la tarea.';
        } else if (way == Direction.conflict) {
          issues[id] =
              'Hay cambios en los dos sitios. Se conservan las dos versiones.';
        } else if (way == Direction.fromGoogle) {
          try {
            widget.changed(() => applyRemote(widget.game, q, remote!));
            final next = quest(id);
            if (next != q && next != null) {
              link['task'] = questStamp(next);
              link['remote'] = eventStamp(remote!);
              await persist();
            }
          } on FormatException {
            issues[id] =
                'Revisa la fecha y el progreso antes de cambiar esta tarea.';
          }
        } else if (link['out'] == true && calendar!['write'] == true) {
          if (!await phone
              .invokeMethod<bool>('canWrite')
              .then((v) => v == true)) {
            issues[id] =
                'Falta el permiso de escritura. Pulsa Actualizar para reactivarlo.';
          } else if (mounted && quest(id) == q) {
            await write(q, id: link['event'], previous: remote);
          }
        } else {
          issues[id] = 'El calendario está en modo de solo lectura.';
        }
      }
      if (!mounted) return;
      final result = await phone.invokeListMethod('day', {
        ...base,
        'start': dateOnly(day).millisecondsSinceEpoch,
        'end': DateTime(
          day.year,
          day.month,
          day.day + 1,
        ).millisecondsSinceEpoch,
        'utc': DateTime.utc(
          day.year,
          day.month,
          day.day,
        ).millisecondsSinceEpoch,
      });
      if (!mounted) return;
      if (dayKey(day) == dayKey(widget.day))
        events = List<Map>.from(result ?? []);
    });
  }

  Future<void> importEvent(Map e) => run(() async {
    if (linked(e) != null) return;
    final q = asTask(e, id: 'gc-${DateTime.now().microsecondsSinceEpoch}');
    widget.changed(() => widget.game.quests.add(q));
    if (!widget.game.quests.contains(q)) return;
    links[q.id] = {
      'event': e['id'],
      'copy': true,
      if (e['series'] == true) 'occurrence': e['start'],
    };
    await persist();
    message('Se ha creado una copia independiente en LifeQuest.');
  });
  Future<void> exportTask(List<Quest> choices) => run(() async {
    final q = await showModalBottomSheet<Quest>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (c) => ListView(
        shrinkWrap: true,
        children: [
          const ListTile(
            title: Text(
              'Vincular una tarea',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              'Se creará un evento en Google. El título, la fecha y el horario se actualizarán en ambos sentidos al abrir o actualizar Agenda. Si falta la hora final se reservan 30 minutos.',
            ),
          ),
          for (final item in choices)
            ListTile(
              leading: const Icon(Icons.add_link, color: mint),
              title: Text(item.title),
              subtitle: Text(item.time.isEmpty ? 'Todo el día' : item.time),
              onTap: () => Navigator.pop(c, item),
            ),
        ],
      ),
    );
    if (!mounted || q == null || !await permit(context, 'write') || !mounted)
      return;
    if (quest(q.id) != q || links.containsKey(q.id)) return;
    await write(q);
    message('Tarea vinculada al calendario del teléfono.');
    again = true;
  });
  Future<void> unlink(String id) => run(() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Desvincular?'),
        content: const Text(
          'Se conservarán la tarea y el evento por separado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Desvincular'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    links.remove(id);
    issues.remove(id);
    await persist();
  });

  @override
  Widget build(BuildContext context) {
    final choices = widget.game
        .due(widget.day)
        .where((q) => eligible(q) && !links.containsKey(q.id))
        .toList();
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 12),
      child: Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.calendar_month_rounded, color: mint),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Google Calendar',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                  ),
                ),
                if (calendar != null)
                  IconButton(
                    tooltip: 'Actualizar',
                    onPressed: busy
                        ? null
                        : () async {
                            if (links.values.any((v) => v['out'] == true) &&
                                calendar!['write'] == true) {
                              if (!await permit(context, 'write')) return;
                            } else if (!await permit(context, 'calendar'))
                              return;
                            await refresh();
                          },
                    icon: const Icon(Icons.sync),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (busy) const LinearProgressIndicator(),
            if (warning != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(warning!, style: const TextStyle(color: gold)),
              ),
            if (calendar == null) ...[
              const Text(
                'Consulta los eventos de una cuenta de Google sincronizada en Android. Tú eliges qué tareas compartir.',
                style: TextStyle(color: subtle),
              ),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: busy ? null : connect,
                child: const Text('Conectar calendario'),
              ),
            ] else ...[
              Text(
                calendar!['label'],
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (calendar!['label'] != calendar!['account'])
                Text(
                  calendar!['account'],
                  style: const TextStyle(color: subtle),
                ),
              const SizedBox(height: 10),
              if (events.isEmpty && !busy && warning == null)
                const Text(
                  'Sin eventos para este día.',
                  style: TextStyle(color: subtle),
                ),
              for (final e in events) eventTile(e),
              for (final id in issues.keys)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(quest(id)?.title ?? 'Vínculo pendiente'),
                  subtitle: Text(
                    issues[id]!,
                    style: const TextStyle(color: gold),
                  ),
                  trailing: IconButton(
                    tooltip: 'Desvincular',
                    onPressed: busy ? null : () => unlink(id),
                    icon: const Icon(Icons.link_off),
                  ),
                ),
              const Divider(height: 24),
              if (calendar!['write'] == true) ...[
                if (choices.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: busy ? null : () => exportTask(choices),
                    icon: const Icon(Icons.add_link),
                    label: const Text('Vincular una tarea'),
                  ),
                const Text(
                  'Puedes vincular tareas puntuales de este día, salvo medicación y aplazamientos. La agenda se actualiza al abrirla y al volver a la app.',
                  style: TextStyle(fontSize: 13, color: subtle),
                ),
              ] else
                const Text('Solo lectura', style: TextStyle(color: subtle)),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: busy ? null : connect,
                    child: const Text('Cambiar'),
                  ),
                  TextButton(
                    onPressed: busy ? null : disconnect,
                    child: const Text('Desconectar'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget eventTile(Map e) {
    final id = linked(e);
    final copy = id != null && links[id]['copy'] == true;
    final t = e['all'] == true ? 'Todo el día' : clockText(eventDate(e));
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(eventTitle(e)),
      subtitle: Text(
        [
          t,
          if (e['series'] == true) 'Recurrente',
          if (id != null) copy ? 'Copia creada' : 'Vinculada',
        ].join(' · '),
      ),
      trailing: id == null
          ? IconButton(
              tooltip: 'Copiar como tarea',
              onPressed: busy ? null : () => importEvent(e),
              icon: const Icon(Icons.playlist_add, color: lilac),
            )
          : IconButton(
              tooltip: 'Desvincular',
              onPressed: busy ? null : () => unlink(id),
              icon: Icon(copy ? Icons.done : Icons.link, color: mint),
            ),
    );
  }
}
