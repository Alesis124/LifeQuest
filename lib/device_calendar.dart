import 'a11y.dart';
import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'model.dart';
import 'style.dart';
import 'phone.dart';
import 'calendar_link.dart';
import 'event_editor.dart';
import 'calendar_memory.dart';
import 'identity.dart' show localGoogleKey;
import 'i18n.dart';

class DeviceCalendar extends StatefulWidget {
  final DateTime day;
  final Game game;
  final SharedPreferences prefs;
  final String scope;
  final int revision;
  final ValueChanged<VoidCallback> changed;
  final ValueChanged<Set<String>>? onDays;
  final ValueChanged<DateTime>? onSelectDay;
  const DeviceCalendar({
    this.onDays,
    this.onSelectDay,
    super.key,
    required this.day,
    required this.game,
    required this.prefs,
    required this.scope,
    required this.revision,
    required this.changed,
  });
  @override
  State<DeviceCalendar> createState() => DeviceCalendarState();
}

class DeviceCalendarState extends State<DeviceCalendar>
    with WidgetsBindingObserver {
  bool busy = false, again = false;
  String? warning;

  final sources = <_Calendar>[];
  static const watcher = MethodChannel('es.alesis.lifequest/phone/calendar');
  bool watching = false, foreground = true, reopenSelector = false;
  String get key => 'google-device-v1-' + widget.scope;
  String get eventsKey => 'lifequest-events-v1-${widget.scope}';
  final personal = <Map>[];
  bool localError = false;
  void publishDays([Iterable<String> google = const []]) {
    final d = widget.day;
    final days = <String>{...google};
    for (final e in personal) {
      final dt = eventDate(e);
      if (dt.year == d.year && dt.month == d.month) days.add(dayKey(dt));
    }
    widget.onDays?.call(days);
  }

  Future<void> newEvent() => editEvent(
    sources.where((c) => c.data['write'] == true && !c.invalid).toList(),
  );
  Future<void> editEvent(List<_Calendar> calendars, [Map? existing]) async {
    final prefs = widget.prefs, storeKey = eventsKey;
    // Freeze the calendar identity and label for the whole editor session.
    final destinations = [for (final c in calendars) (c.label, c.base)];
    Future<void> replaceLocal(EventData? payload) async {
      if (localError) throw StateError('storage');
      final next = [
        for (final e in personal)
          if (e['id'] != existing?['id']) e,
        if (payload != null)
          {
            ...payload,
            'id': existing?['id'] ?? DateTime.now().microsecondsSinceEpoch,
          },
      ];
      if (!await prefs.setString(storeKey, jsonEncode(next)))
        throw StateError('storage');
      personal
        ..clear()
        ..addAll(next);
    }

    final result = await Navigator.push<(DateTime, String)>(
      context,
      MaterialPageRoute(
        builder: (ctx) => EventEditor(
          day: widget.day,
          existing: existing,
          destinations: [for (final d in destinations) d.$1],
          remove: existing == null ? null : () => replaceLocal(null),
          save: (index, event) async {
            if (index < 0) {
              if (localError)
                return tr(
                  'No se pudo leer la agenda local. Se conservan tus datos.',
                  'Could not read the local calendar. Your data is kept.',
                );
              await replaceLocal(event);
            } else {
              if (!await permit(ctx, 'write'))
                return tr(
                  'Sin permiso de escritura. Puedes guardarlo en el dispositivo.',
                  'No write permission. You can save it on the device.',
                );
              if (!ctx.mounted)
                return tr(
                  'La pantalla ya está cerrada.',
                  'The screen is already closed.',
                );
              final id = await phone.invokeMethod<int>('writeEvent', {
                ...destinations[index].$2,
                ...event,
              });
              if (id == null) throw StateError('provider');
            }
            return null;
          },
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {});
    if (dayKey(widget.day) != dayKey(result.$1))
      widget.onSelectDay?.call(result.$1);
    message(result.$2);
    await refresh();
  }

  bool bound(String id) => sources.any((c) => c.links.containsKey(id));

  Future<void> watch(bool enable) async {
    if (watching == enable) return;
    watching = enable;
    try {
      await watcher.invokeMethod('watch', enable);
    } on PlatformException {
      watching = false;
    } on MissingPluginException {
      watching = false;
    }
  }

  void readSelection(List<Map> options) {
    final calendars = <String, _Calendar>{};
    for (final c in options) {
      final item = _Calendar(c, key);
      item.links = Map<String, dynamic>.from(
        jsonDecode(widget.prefs.getString(item.linkKey) ?? '{}'),
      );
      calendars[item.id] = item;
    }
    sources
      ..clear()
      ..addAll(calendars.values);
  }

  Future<void> persist(_Calendar source) async {
    if (!await widget.prefs.setString(source.linkKey, jsonEncode(source.links)))
      throw StateError('storage');
    remember();
  }

  void remember() => unawaited(rememberCalendars(widget.prefs, widget.scope));

  Quest? quest(String id) =>
      widget.game.quests.where((q) => q.id == id).firstOrNull;
  bool eligible(Quest q) =>
      q.frequency == 'once' &&
      !q.medication &&
      !widget.game.moved.containsKey('${q.id}@${q.start}');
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
      final data = List<Map>.from(
        jsonDecode(widget.prefs.getString(eventsKey) ?? '[]'),
      );
      for (final e in data) {
        if (e['id'] is! int ||
            e['start'] is! int ||
            e['end'] is! int ||
            e['title'] is! String ||
            e['all'] is! bool)
          throw const FormatException();
        eventDate(e);
      }
      personal.addAll(data);
    } catch (_) {
      localError = true;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) publishDays();
    });
    watcher.setMethodCallHandler((call) async {
      if (call.method == 'changed' && mounted && foreground) await refresh();
    });
    try {
      final raw = widget.prefs.getString(key);
      if (raw != null) {
        final saved = jsonDecode(raw);
        // Keep links created by the original single-calendar format.
        readSelection(saved is List ? List<Map>.from(saved) : [saved as Map]);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) refresh();
        });
      }
    } catch (_) {
      warning = tr(
        'Vuelve a elegir tus calendarios.',
        'Choose your calendars again.',
      );
    }
  }

  @override
  void didUpdateWidget(DeviceCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // La selección puede recuperarse del servidor después de abrir Agenda.
    var restored = false;
    if (sources.isEmpty && widget.prefs.getString(key) != null) {
      try {
        readSelection(selectedCalendars(widget.prefs, widget.scope));
        restored = sources.isNotEmpty;
      } catch (_) {}
    }
    if (restored ||
        widget.day.month != oldWidget.day.month ||
        widget.day.year != oldWidget.day.year ||
        widget.revision != oldWidget.revision) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) refresh();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground || busy) return;
    if (reopenSelector) {
      reopenSelector = false;
      unawaited(connect());
    } else {
      unawaited(refresh());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    watcher.setMethodCallHandler(null);
    unawaited(watch(false));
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
          ? tr(
              'Comprueba el permiso y que el calendario siga visible y sincronizado.',
              'Check the permission and that the calendar is still visible and synced.',
            )
          : tr(
              'No se pudo completar la sincronización. Actualiza la agenda para comprobar los cambios.',
              'Could not finish syncing. Refresh the calendar to check the changes.',
            );
    } on FormatException {
      warning = tr(
        'Esa fecha, hora o título no se puede representar como tarea.',
        'That date, time or title cannot be represented as a task.',
      );
    } catch (_) {
      warning = tr(
        'No se pudo guardar el vínculo. Comprueba el calendario y el espacio disponible.',
        'Could not save the link. Check the calendar and the available space.',
      );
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

  Future<void> settings(String method) async {
    try {
      await phone.invokeMethod(method);
    } catch (_) {
      reopenSelector = false;
      message(
        tr(
          'Abre Ajustes → Cuentas en Android para gestionar Google Calendar.',
          'Open Settings → Accounts on Android to manage Google Calendar.',
        ),
      );
    }
  }

  Future<void> choose(List<Map> choice) async {
    final ok = choice.isEmpty
        ? await widget.prefs.remove(key)
        : await widget.prefs.setString(key, jsonEncode(choice));
    if (!ok) throw StateError('storage');
    if (!mounted) return;
    readSelection(choice);
    publishDays();
    remember();
    if (choice.isEmpty) {
      await watch(false);
      message(
        tr(
          'Se conservan las tareas y los eventos originales.',
          'The original tasks and events are kept.',
        ),
      );
    } else {
      again = true;
    }
  }

  Future<void> connect() => run(() async {
    if (!await permit(context, 'calendar') || !mounted) return;
    final options = List<Map>.from(
      await phone.invokeListMethod('calendars') ?? [],
    );
    if (!mounted) return;
    final picked = {for (final c in sources) c.id};
    for (final c in sources) {
      if (!options.any((o) => _id(o) == c.id))
        options.add({...c.data, 'available': false});
    }
    final preferred = widget.scope.startsWith('offline:')
        ? widget.prefs.getString(localGoogleKey)
        : null;
    final accounts = {for (final c in options) c['account'] as String}.toList();
    if (preferred != null && accounts.remove(preferred))
      accounts.insert(0, preferred);
    final choice = await showModalBottomSheet<List<Map>>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          void apply() => Navigator.pop(
            ctx,
            options.where((c) => picked.contains(_id(c))).toList(),
          );
          void open(String method) {
            reopenSelector = true;
            Navigator.pop(ctx);
            unawaited(settings(method));
          }

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * .74,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        ListTile(
                          title: Text(
                            tr('Calendarios de Google', 'Google calendars'),
                            style: Theme.of(ctx).textTheme.titleLarge,
                          ),
                          subtitle: Text(
                            options.isEmpty
                                ? tr(
                                    'No hay cuentas de Google con calendarios disponibles en el dispositivo.',
                                    'There are no Google accounts with calendars on this device.',
                                  )
                                : tr(
                                    'Elige los calendarios que quieres ver juntos en Agenda.',
                                    'Choose the calendars you want to see together in Calendar.',
                                  ),
                          ),
                        ),
                        for (final account in accounts) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 12, 16, 2),
                            child: Text(
                              account == preferred
                                  ? tr(
                                      '$account · Preferida',
                                      '$account · Preferred',
                                    )
                                  : account,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: ctx.lq.lilac,
                              ),
                            ),
                          ),
                          for (final c in options.where(
                            (o) => o['account'] == account,
                          ))
                            CheckboxListTile(
                              key: ValueKey('calendar-' + _id(c)),
                              value: picked.contains(_id(c)),
                              title: Text(c['label']),
                              subtitle: _availability(c).isEmpty
                                  ? null
                                  : Text(_availability(c)),
                              onChanged:
                                  c['available'] == false &&
                                      !picked.contains(_id(c))
                                  ? null
                                  : (on) => update(() {
                                      if (on == true) {
                                        picked.add(_id(c));
                                      } else {
                                        picked.remove(_id(c));
                                      }
                                    }),
                            ),
                        ],
                        ListTile(
                          leading: const Icon(Icons.person_add_alt_1_outlined),
                          title: Text(
                            tr('Añadir cuenta de Google', 'Add Google account'),
                          ),
                          onTap: () => open('addGoogleAccount'),
                        ),
                        ListTile(
                          leading: const Icon(Icons.sync),
                          title: Text(
                            tr('Sincronización de Android', 'Android sync'),
                          ),
                          onTap: () => open('syncSettings'),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: picked.isEmpty && sources.isEmpty
                            ? null
                            : apply,
                        child: Text(
                          picked.isEmpty && sources.isNotEmpty
                              ? tr('Desconectar', 'Disconnect')
                              : tr('Aplicar selección', 'Apply selection'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (mounted && choice != null) await choose(choice);
  });

  Future<void> write(_Calendar c, Quest q, {int? id, Map? previous}) async {
    final payload = asEvent(q, previous: previous);
    // Keep the sent snapshot even if a task is edited while the provider writes.
    final stamp = questStamp(q);
    final prefs = widget.prefs;
    final recordKey = c.linkKey;
    final assigned = await phone.invokeMethod<int>('writeEvent', {
      ...c.base,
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
    c.links[q.id] = {
      'event': assigned,
      'task': stamp,
      'remote': eventStamp(payload),
      'out': true,
    };
    if (!await prefs.setString(recordKey, jsonEncode(c.links)))
      throw StateError('storage');
    remember();
  }

  Future<void> syncLinks(_Calendar c) async {
    final links = c.links, issues = c.issues;
    for (final id in links.keys.toList()) {
      if (!mounted) return;
      final link = links[id] as Map;
      if (link['copy'] == true) {
        if (quest(id) == null) {
          links.remove(id);
          await persist(c);
        }
        continue;
      }
      final remote = await phone.invokeMapMethod('event', {
        ...c.base,
        'id': link['event'],
      });
      if (!mounted) return;
      final q = quest(id);
      if (q == null || !eligible(q)) {
        issues[id] = tr(
          'La tarea se eliminó, se aplazó o cambió de tipo. Se conserva el evento.',
          'The task was deleted, postponed or changed type. The event is kept.',
        );
        continue;
      }
      final way = direction(link, q, remote);
      if (way == Direction.none) continue;
      if (way == Direction.unavailable) {
        issues[id] = tr(
          'Evento eliminado, recurrente o de otro organizador. Se conserva la tarea.',
          'Event deleted, recurring or owned by another organizer. The task is kept.',
        );
      } else if (way == Direction.conflict) {
        issues[id] = tr(
          'Hay cambios en los dos sitios. Se conservan las dos versiones.',
          'There are changes in both places. Both versions are kept.',
        );
      } else if (way == Direction.fromGoogle) {
        try {
          widget.changed(() => applyRemote(widget.game, q, remote!));
          final next = quest(id);
          if (next != q && next != null) {
            link['task'] = questStamp(next);
            link['remote'] = eventStamp(remote!);
            await persist(c);
          }
        } on FormatException {
          issues[id] = tr(
            'Revisa la fecha y el progreso antes de cambiar esta tarea.',
            'Check the date and progress before changing this task.',
          );
        }
      } else if (link['out'] == true && c.data['write'] == true) {
        if (!await phone
            .invokeMethod<bool>('canWrite')
            .then((v) => v == true)) {
          issues[id] = tr(
            'Falta el permiso de escritura. Pulsa Actualizar para reactivarlo.',
            'Write permission is missing. Tap Refresh to turn it on again.',
          );
        } else if (mounted && quest(id) == q) {
          await write(c, q, id: link['event'], previous: remote);
        }
      } else {
        issues[id] = tr(
          'El calendario está en modo de solo lectura.',
          'The calendar is read-only.',
        );
      }
    }
  }

  Future<void> refresh() async {
    if (!mounted) return;
    if (sources.isEmpty) {
      publishDays();
      return;
    }
    if (busy) {
      again = true;
      return;
    }
    await run(() async {
      final d = widget.day;
      final from = DateTime(d.year, d.month),
          until = DateTime(d.year, d.month + 1, 31);
      for (final c in sources) {
        c.events.clear();
        c.issues.clear();
        c.invalid = false;
      }
      publishDays();
      final rows = List<Map>.from(
        await phone.invokeListMethod('calendars') ?? [],
      );
      if (!mounted) return;
      await watch(true);
      for (final c in sources) {
        if (!mounted) return;
        final row = rows.where((v) => _id(v) == c.id).firstOrNull;
        if (row == null || row['available'] == false) {
          c.invalid = true;
          continue;
        }
        c.data = row;
        // A broken link must not hide readable events from another account.
        try {
          await syncLinks(c);
        } catch (_) {
          warning = tr(
            'Hay vínculos que no se han podido actualizar. Se conservan los datos.',
            'Some links could not be updated. The data is kept.',
          );
        }
        if (!mounted) return;
        try {
          final result = await phone.invokeListMethod('day', {
            ...c.base,
            'start': from.millisecondsSinceEpoch,
            'end': until.millisecondsSinceEpoch,
            'utc': DateTime.utc(d.year, d.month).millisecondsSinceEpoch,
            'utcEnd': DateTime.utc(
              d.year,
              d.month + 1,
              31,
            ).millisecondsSinceEpoch,
          });
          if (result == null) throw StateError('provider');
          c.events.addAll(result.cast<Map>());
        } catch (_) {
          c.invalid = true;
        }
      }
      if (!mounted) return;
      if (d.month != widget.day.month || d.year != widget.day.year) {
        again = true;
        return;
      }
      final days = <String>{};
      for (int i = 1; i <= DateTime(d.year, d.month + 1, 0).day; i++) {
        final date = DateTime(d.year, d.month, i);
        if (sources.any((c) => c.events.any((e) => eventOn(e, date))))
          days.add(dayKey(date));
      }
      publishDays(days);
    });
  }

  Future<void> importEvent(_Calendar c, Map e) => run(() async {
    if (c.linked(e) != null) return;
    final q = asTask(e, id: 'gc-${DateTime.now().microsecondsSinceEpoch}');
    widget.changed(() => widget.game.quests.add(q));
    if (!widget.game.quests.contains(q)) return;
    c.links[q.id] = {
      'event': e['id'],
      'copy': true,
      if (e['series'] == true) 'occurrence': e['start'],
    };
    await persist(c);
    message(
      tr(
        'Se ha creado una copia independiente en LifeQuest.',
        'An independent copy was created in LifeQuest.',
      ),
    );
  });
  Future<void> exportTask(
    List<Quest> choices,
    List<_Calendar> targets,
  ) => run(() async {
    final q = await showModalBottomSheet<Quest>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (c) => ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: Heading(
              Text(
                tr('Vincular una tarea', 'Link a task'),
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
            ),
            subtitle: Text(
              tr(
                'Se creará un evento en Google. El título, la fecha y el horario se actualizarán en ambos sentidos al abrir o actualizar Agenda. Si falta la hora final se reservan 30 minutos.',
                'An event will be created in Google. Title, date and time are updated both ways when you open or refresh Calendar. Without an end time, 30 minutes are reserved.',
              ),
            ),
          ),
          for (final item in choices)
            ListTile(
              leading: Icon(Icons.add_link, color: context.lq.mint),
              title: Text(item.title),
              subtitle: Text(
                item.time.isEmpty ? tr('Todo el día', 'All day') : item.time,
              ),
              onTap: () => Navigator.pop(c, item),
            ),
        ],
      ),
    );

    if (!mounted || q == null) return;
    final dest = targets.length == 1
        ? targets.single
        : await showModalBottomSheet<_Calendar>(
            context: context,
            useSafeArea: true,
            showDragHandle: true,
            builder: (ctx) => ListView(
              shrinkWrap: true,
              children: [
                ListTile(
                  title: Text(tr('¿En qué calendario?', 'In which calendar?')),
                ),
                for (final c in targets)
                  ListTile(
                    title: Text(c.data['label']),
                    subtitle: Text(c.data['account']),
                    onTap: () => Navigator.pop(ctx, c),
                  ),
              ],
            ),
          );
    if (!mounted || dest == null || !await permit(context, 'write') || !mounted)
      return;
    if (quest(q.id) != q || bound(q.id)) return;
    await write(dest, q);
    message(
      tr('Tarea vinculada a ', 'Task linked to ') + dest.data['label'] + '.',
    );
    again = true;
  });
  Future<void> unlink(_Calendar source, String id) => run(() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('¿Desvincular?', 'Unlink?')),
        content: Text(
          tr(
            'Se conservarán la tarea y el evento por separado.',
            'The task and the event will be kept separately.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('Cancelar', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Desvincular', 'Unlink')),
          ),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    source.links.remove(id);
    source.issues.remove(id);
    await persist(source);
  });

  @override
  Widget build(BuildContext context) {
    final mine = personal.where((e) => eventOn(e, widget.day)).toList()
      ..sort(
        (a, b) => a['all'] == b['all']
            ? (a['start'] as int).compareTo(b['start'] as int)
            : a['all'] == true
            ? -1
            : 1,
      );
    final targets = sources
        .where((c) => c.data['write'] == true && !c.invalid)
        .toList();
    final choices = widget.game
        .due(widget.day)
        .where((q) => eligible(q) && !bound(q.id))
        .toList();
    final today = <(_Calendar, Map)>[];
    Map? next;
    for (final c in sources) {
      for (final e in c.events) {
        if (eventOn(e, widget.day)) {
          today.add((c, e));
        } else if (eventDate(e).year <= 2200 &&
            dayKey(eventDate(e)).compareTo(dayKey(widget.day)) > 0 &&
            (next == null || eventDate(e).isBefore(eventDate(next)))) {
          next = e;
        }
      }
    }
    today.sort((a, b) {
      final order = (a.$2['all'] == true ? 0 : 1).compareTo(
        b.$2['all'] == true ? 0 : 1,
      );
      return order != 0
          ? order
          : (a.$2['start'] as int).compareTo(b.$2['start'] as int);
    });
    final upcoming = next;
    final accounts = sources.map((c) => c.data['account']).toSet().length;
    final showOptions =
        warning != null ||
        sources.any((c) => c.invalid) ||
        (!busy && today.isEmpty && sources.isNotEmpty);
    final count = sources.length;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.tonalIcon(
              onPressed: busy ? null : () => editEvent(targets),
              icon: const Icon(Icons.event_available_outlined),
              label: Text(tr('Nuevo evento', 'New event')),
            ),
            if (localError)
              Text(
                tr(
                  'No se pudo leer la agenda local. Se conserva la copia guardada.',
                  'Could not read the local calendar. The saved copy is kept.',
                ),
              ),
            for (final e in mine)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(eventTitle(e)),
                subtitle: Text(
                  [
                    if (e['all'] == true)
                      tr('Todo el día', 'All day')
                    else
                      '${clockText(eventDate(e))} – ${clockText(DateTime.fromMillisecondsSinceEpoch(e['end']))}',
                    tr('Este dispositivo', 'This device'),
                    if (e['location'] != null) e['location'],
                  ].join(' · '),
                ),
                onTap: () => editEvent([], e),
                trailing: const Icon(Icons.edit_outlined),
              ),
            const Divider(height: 24),
            Row(
              children: [
                Icon(Icons.calendar_month_rounded, color: context.lq.mint),
                const SizedBox(width: 10),
                const Expanded(
                  child: Heading(
                    Text(
                      'Google Calendar',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ),
                if (sources.isNotEmpty)
                  IconButton(
                    tooltip: tr('Actualizar', 'Refresh'),
                    onPressed: busy
                        ? null
                        : () async {
                            final write = sources.any(
                              (c) =>
                                  c.links.values.any((v) => v['out'] == true),
                            );
                            if (await permit(
                                  context,
                                  write ? 'write' : 'calendar',
                                ) &&
                                mounted)
                              await refresh();
                          },
                    icon: const Icon(Icons.sync),
                  ),
              ],
            ),
            if (busy) const LoadingBar(),
            if (warning != null)
              Announce(
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    warning!,
                    style: TextStyle(color: context.lq.gold),
                  ),
                ),
              ),
            if (sources.isEmpty) ...[
              Text(
                tr(
                  'Muestra juntos los eventos de las cuentas de Google sincronizadas en Android. Tú eliges qué tareas compartir.',
                  'Shows together the events of the Google accounts synced on Android. You choose which tasks to share.',
                ),
                style: TextStyle(color: context.lq.subtle),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: busy ? null : connect,
                child: Text(tr('Conectar calendario', 'Connect calendar')),
              ),
            ] else ...[
              Text(
                (count == 1
                        ? tr('1 calendario', '1 calendar')
                        : tr('$count calendarios', '$count calendars')) +
                    ' · ' +
                    (accounts == 1
                        ? tr('1 cuenta', '1 account')
                        : tr('$accounts cuentas', '$accounts accounts')),
                style: TextStyle(color: context.lq.subtle, fontSize: 13),
              ),
              for (final c in sources)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    [
                      c.label,
                      if (c.invalid)
                        tr(
                          'No disponible. Revisa permisos y sincronización',
                          'Not available. Check permissions and sync',
                        )
                      else if (c.data['write'] != true)
                        tr('Solo lectura', 'Read-only'),
                    ].join(' · '),
                    style: TextStyle(
                      fontSize: 13,
                      color: c.invalid ? context.lq.gold : context.lq.subtle,
                    ),
                  ),
                ),
              const Divider(height: 22),
              if (!busy &&
                  today.isEmpty &&
                  warning == null &&
                  sources.any((c) => !c.invalid)) ...[
                Text(
                  mine.isEmpty
                      ? tr(
                          'Sin eventos para este día.',
                          'No events for this day.',
                        )
                      : tr(
                          'Sin eventos de Google para este día.',
                          'No Google events for this day.',
                        ),
                ),
                if (upcoming != null && widget.onSelectDay != null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(eventTitle(upcoming)),
                    subtitle: Text(
                      tr('Próximo evento · ', 'Next event · ') +
                          pretty(eventDate(upcoming)),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () =>
                        widget.onSelectDay!(dateOnly(eventDate(upcoming))),
                  ),
              ],
              for (final item in today) eventTile(item.$1, item.$2),
              for (final c in sources)
                for (final issue in c.issues.entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      quest(issue.key)?.title ??
                          tr('Vínculo pendiente', 'Link pending'),
                    ),
                    subtitle: Text(
                      issue.value,
                      style: TextStyle(color: context.lq.gold),
                    ),
                    trailing: IconButton(
                      tooltip: tr('Desvincular', 'Unlink'),
                      onPressed: busy ? null : () => unlink(c, issue.key),
                      icon: const Icon(Icons.link_off),
                    ),
                  ),
              if (targets.isNotEmpty && choices.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: busy ? null : () => exportTask(choices, targets),
                  icon: const Icon(Icons.add_link),
                  label: Text(tr('Vincular una tarea', 'Link a task')),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  tr('Felicitar en los cumpleaños', 'Greet on birthdays'),
                ),
                value: widget.prefs.getBool(birthdaysKey(widget.scope)) ?? true,
                onChanged: (v) async {
                  await widget.prefs.setBool(birthdaysKey(widget.scope), v);
                  remember();
                  if (mounted) setState(() {});
                },
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: busy ? null : connect,
                    child: Text(tr('Gestionar cuentas', 'Manage accounts')),
                  ),
                  TextButton(
                    onPressed: busy ? null : () => run(() => choose([])),
                    child: Text(tr('Desconectar', 'Disconnect')),
                  ),
                ],
              ),
            ],
            if (showOptions)
              TextButton.icon(
                onPressed: () => settings('syncSettings'),
                icon: const Icon(Icons.settings_outlined),
                label: Text(tr('Sincronización de Android', 'Android sync')),
              ),
          ],
        ),
        inset: 15,
      ),
    );
  }

  Widget eventTile(_Calendar c, Map e) {
    final id = c.linked(e);
    final copy = id != null && c.links[id]['copy'] == true;
    final time = e['all'] == true
        ? tr('Todo el día', 'All day')
        : clockText(eventDate(e));
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(eventTitle(e)),
      onTap: busy
          ? null
          : () async {
              try {
                await phone.invokeMethod<void>('openEvent', {
                  'id': e['id'],
                  'start': e['start'],
                  'end': e['end'],
                });
              } catch (_) {
                message(
                  tr(
                    'No se pudo abrir la cita. Comprueba tu aplicación de calendario.',
                    'Could not open the appointment. Check your calendar app.',
                  ),
                );
              }
            },
      subtitle: Text(
        [
          time,
          if (e['series'] == true) tr('Recurrente', 'Recurring'),
          if (sources.length > 1) c.label,
          if (e['location'] is String && (e['location'] as String).isNotEmpty)
            e['location'],
          if (id != null)
            copy
                ? tr('Copia creada', 'Copy created')
                : tr('Vinculada', 'Linked'),
        ].join(' · '),
      ),
      trailing: id == null
          ? IconButton(
              tooltip: tr('Copiar como tarea', 'Copy as task'),
              onPressed: busy ? null : () => importEvent(c, e),
              icon: Icon(Icons.playlist_add, color: context.lq.lilac),
            )
          : IconButton(
              tooltip: tr('Desvincular', 'Unlink'),
              onPressed: busy ? null : () => unlink(c, id),
              icon: Icon(
                copy ? Icons.done : Icons.link,
                color: context.lq.mint,
              ),
            ),
    );
  }
}

String _id(Map c) => jsonEncode([c['id'], c['account']]);
String _availability(Map c) => c['sync'] == false
    ? tr('Sin sincronizar en Android', 'Not synced on Android')
    : c['visible'] == false
    ? tr('Oculto en Android', 'Hidden on Android')
    : c['available'] == false
    ? tr('Sin acceso a los eventos', 'No access to events')
    : c['write'] == true
    ? ''
    : tr('Solo lectura', 'Read-only');

class _Calendar {
  Map data;
  final String key;
  bool invalid = false;
  final events = <Map>[];
  final issues = <String, String>{};
  Map<String, dynamic> links = {};
  _Calendar(this.data, this.key);
  String get id => _id(data);
  String get label => data['label'] == data['account']
      ? data['account']
      : [data['label'], data['account']].join(' · ');
  String get linkKey => jsonEncode([key, data['id'], data['account']]);
  EventData get base => {'calendar': data['id'], 'account': data['account']};
  String? linked(Map event) => links.entries
      .where(
        (l) =>
            l.value['event'] == event['id'] &&
            (l.value['occurrence'] == null ||
                l.value['occurrence'] == event['start']),
      )
      .firstOrNull
      ?.key;
}

/// Local timed events and UTC all-day events both have exclusive end points.
bool eventOn(Map e, DateTime d) {
  final make = e['all'] == true ? DateTime.utc : DateTime.new;
  final a = make(d.year, d.month, d.day).millisecondsSinceEpoch;
  final b = make(d.year, d.month, d.day + 1).millisecondsSinceEpoch;
  final start = e['start'] as int, end = e['end'] as int;
  return start < b && (end > start ? end : start + 1) > a;
}
