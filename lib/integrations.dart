import 'a11y.dart';
import 'spark.dart';
import 'progress.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:home_widget/home_widget.dart';
import 'account.dart';
import 'model.dart';
import 'note_data.dart';
import 'style.dart';
import 'phone.dart' show androidPhone;
import 'quick_done.dart' show Mark, spaceKey;
import 'package:shared_preferences/shared_preferences.dart';
import 'i18n.dart';

class QuestWidget {
  static const providers = [
    'QuestWidgetProvider',
    'PendingWidgetProvider',
    'NotesWidgetProvider',
    'PassWidgetProvider',
    'SummaryWidgetProvider',
  ];
  static String provider(int i) => 'es.alesis.lifequest.${providers[i]}';
  static String clean(String value) => String.fromCharCodes(
    value.replaceAll(RegExp(r'\s+'), ' ').trim().runes.take(60),
  );
  static Map<String, dynamic> snapshot(
    Game game,
    DateTime today, {
    bool titles = false,
    bool notes = false,
    int tone = 0,
    Iterable<Mark> marks = const [],
  }) {
    // Lo marcado fuera de la app se sigue enseñando para poder desmarcarlo.
    final queued = {for (final m in marks) '${m.id}@${m.day}'};
    final days = <String, dynamic>{};
    for (var i = 0; i < 8; i++) {
      final d = DateTime(today.year, today.month, today.day + i);
      final due = game.due(d);
      final open = due.where((q) => !game.done(q, d)).toList();
      final lines = titles
          ? [
              for (final q in open.take(12))
                q.medication
                    ? tr('Registro personal', 'Personal log')
                    : clean('${q.time} ${q.title}'),
            ]
          : <String>[];
      final season = Season.at(d);
      final progress = Progress(
        game.xpBetween(season.start, season.end),
        pass: true,
      );
      final level = progress.level;
      final weekStart = DateTime(d.year, d.month, d.day - 6);
      final week = [
        for (var n = 0; n < 7; n++)
          () {
            final x = DateTime(
              weekStart.year,
              weekStart.month,
              weekStart.day + n,
            );
            final mark = game.completeDay(x)
                ? '●'
                : game.rest(x)
                ? '·'
                : '○';
            return '${'LMXJVSD'[x.weekday - 1]}$mark';
          }(),
      ];
      final rank = rankIndex(level);
      final streak = game.streak(d);
      // Orden fijo: al marcar una fila, las demás no se mueven bajo el dedo.
      final rows = titles
          ? (due
                    .where(
                      (q) =>
                          !game.done(q, d) || queued.contains(game.key(q, d)),
                    )
                    .toList()
                  ..sort((a, b) {
                    final t = (a.time.isEmpty ? '99:99' : a.time).compareTo(
                      b.time.isEmpty ? '99:99' : b.time,
                    );
                    return t == 0 ? a.id.compareTo(b.id) : t;
                  }))
                .take(8)
                .toList()
          : <Quest>[];
      days[dayKey(d)] = {
        'items': [
          for (final q in rows)
            {
              'id': q.id,
              'title': q.medication
                  ? tr('Registro personal', 'Personal log')
                  : clean('${q.time} ${q.title}'),
              'done': game.done(q, d),
              // La medicación y las subtareas pendientes se abren en la app.
              'can': !q.medication && game.checked(q, d),
            },
        ],
        'streak': streak,
        'lit': game.completeDay(d),
        'rest': game.rest(d),
        'tier': flameTier(streak),
        'level': level,
        'rank': rank,
        'shield': ranks[rank],
        'total': due.length,
        'pending': open.length,
        'tasks': lines.join('\n'),
        'daysLeft': season.daysLeft(d),
        'remaining': season.remaining(d),
        'season': season.name,
        'toNext': tr(
          'Faltan ${progress.left} XP para el nivel ${level + 1}',
          '${progress.left} XP to level ${level + 1}',
        ),
        'career': tr(
          'Nivel total ${Progress(game.xp).level}',
          'Total level ${Progress(game.xp).level}',
        ),
        'week': week.join('  '),
        'weekXp': tr(
          '${game.xpBetween(weekStart, d)} XP en los últimos 7 días',
          '${game.xpBetween(weekStart, d)} XP in the last 7 days',
        ),
      };
    }
    final pins = <String>[], others = <String>[];
    if (notes) {
      for (final raw in game.notes.reversed) {
        final m = Memo.read(raw);
        final title = clean(m.title);
        final list = m.pinned ? pins : others;
        if (list.length < 10)
          list.add(title.isEmpty ? tr('Sin título', 'Untitled') : title);
        if (pins.length >= 10) break;
      }
    }
    return {
      'lang': appLanguage,
      'days': days,
      'count': game.notes.length,
      'notes': [...pins, ...others].take(10).join('\n'),
      'accent': accentChoices[tone.clamp(0, accentChoices.length - 1)].$3,
    };
  }

  static Future<void> publish(String? data) async {
    if (!androidPhone) return;
    await HomeWidget.saveWidgetData<String>('lq_dashboard', data);
    for (var i = 0; i < providers.length; i++) {
      await HomeWidget.updateWidget(qualifiedAndroidName: provider(i));
    }
  }

  static Future<void> update(
    Game g,
    SharedPreferences prefs,
    String space, {
    Iterable<Mark> marks = const [],
  }) async {
    if (!androidPhone) return;
    await HomeWidget.saveWidgetData<String>(spaceKey, space);
    await publish(
      jsonEncode(
        snapshot(
          g,
          DateTime.now(),
          titles: prefs.getBool('widget-titles-$space') ?? false,
          notes: prefs.getBool('widget-notes-$space') ?? false,
          tone: prefs.getInt('look-tone') ?? 0,
          marks: marks,
        ),
      ),
    );
  }

  static Future<void> clear() async {
    if (!androidPhone) return;
    await HomeWidget.saveWidgetData<String>(spaceKey, null);
    await HomeWidget.saveWidgetData<String>('summary', null);
    await HomeWidget.saveWidgetData<String>('pending', null);
    await publish(null);
  }

  static Future<bool> pin(int i) async {
    if (!androidPhone || await HomeWidget.isRequestPinWidgetSupported() != true)
      return false;
    await HomeWidget.requestPinWidget(qualifiedAndroidName: provider(i));
    return true;
  }
}

class GoogleAgenda extends StatefulWidget {
  final DateTime day;
  const GoogleAgenda({super.key, required this.day});
  @override
  State<GoogleAgenda> createState() => _GoogleAgendaState();
}

class _GoogleAgendaState extends State<GoogleAgenda> {
  String? access;
  String error = '';
  List events = [];
  bool busy = false;
  final scope = 'https://www.googleapis.com/auth/calendar.events';
  final listScope =
      'https://www.googleapis.com/auth/calendar.calendarlist.readonly';
  String calendar = 'primary';
  List calendars = [];
  @override
  void didUpdateWidget(GoogleAgenda old) {
    super.didUpdateWidget(old);
    if (dayKey(old.day) != dayKey(widget.day) && access != null) load();
  }

  Future<void> connect() async {
    try {
      if (kIsWeb) {
        final provider = GoogleAuthProvider()
          ..addScope(scope)
          ..addScope(listScope);
        final r = await FirebaseAuth.instance.currentUser!
            .reauthenticateWithPopup(provider);
        access = r.credential?.accessToken;
      } else if (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS) {
        final sign = GoogleSignIn(scopes: [scope, listScope]);
        final a = await sign.signIn();
        if (a == null) return;
        access = (await a.authentication).accessToken;
      } else {
        throw Exception(
          tr(
            'Usa la versión web para vincular Google Calendar.',
            'Use the web version to link Google Calendar.',
          ),
        );
      }
      if (access == null)
        throw Exception(
          tr('Sin autorización de Calendar', 'No Calendar permission'),
        );
      await loadCalendars();
      await load();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> load() async {
    if (!mounted) return;
    setState(() {
      busy = true;
      error = '';
      events = [];
    });
    try {
      final d = dateOnly(widget.day),
          end = DateTime(d.year, d.month, d.day + 1);
      String? page;
      final list = [];
      do {
        final r = await http.get(
          Uri(
            scheme: 'https',
            host: 'www.googleapis.com',
            pathSegments: ['calendar', 'v3', 'calendars', calendar, 'events'],
            queryParameters: {
              'timeMin': d.toUtc().toIso8601String(),
              'timeMax': end.toUtc().toIso8601String(),
              'singleEvents': 'true',
              'orderBy': 'startTime',
              if (page != null) 'pageToken': page,
            },
          ),
          headers: {'Authorization': 'Bearer $access'},
        );
        if (r.statusCode != 200)
          throw Exception(
            tr(
              'Calendar ${r.statusCode}: vuelve a vincular la cuenta',
              'Calendar ${r.statusCode}: link the account again',
            ),
          );
        final j = jsonDecode(r.body);
        list.addAll(j['items'] ?? []);
        page = j['nextPageToken'];
      } while (page != null);
      if (mounted) setState(() => events = list);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> loadCalendars() async {
    String? page;
    final list = [];
    do {
      final r = await http.get(
        Uri.https('www.googleapis.com', '/calendar/v3/users/me/calendarList', {
          if (page != null) 'pageToken': page,
        }),
        headers: {'Authorization': 'Bearer $access'},
      );
      if (r.statusCode != 200)
        throw Exception(
          tr(
            'No se pudieron consultar los calendarios',
            'Could not read the calendars',
          ),
        );
      final j = jsonDecode(r.body);
      list.addAll(j['items'] ?? []);
      page = j['nextPageToken'];
    } while (page != null);
    if (mounted)
      setState(() {
        calendars = list;
        calendar =
            (list.firstWhere(
                  (e) => e['primary'] == true,
                  orElse: () => list.isEmpty ? {'id': 'primary'} : list.first,
                )['id'])
                as String;
      });
  }

  bool get writable => calendars.any(
    (c) => c['id'] == calendar && ['owner', 'writer'].contains(c['accessRole']),
  );
  Future<void> edit([dynamic event]) async {
    final title = TextEditingController(text: event?['summary'] ?? '');
    final start = TextEditingController(
      text: event?['start']?['dateTime'] ?? '${dayKey(widget.day)}T09:00:00',
    );
    final end = TextEditingController(
      text: event?['end']?['dateTime'] ?? '${dayKey(widget.day)}T10:00:00',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          event == null
              ? tr('Nuevo evento', 'New event')
              : tr('Editar evento', 'Edit event'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: title,
              decoration: InputDecoration(labelText: tr('Título', 'Title')),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: start,
              decoration: InputDecoration(
                labelText: tr('Inicio ISO 8601', 'Start ISO 8601'),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: end,
              decoration: InputDecoration(
                labelText: tr('Fin ISO 8601', 'End ISO 8601'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Cancelar', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Guardar', 'Save')),
          ),
        ],
      ),
    );
    final t = title.text,
        a = DateTime.tryParse(start.text),
        b = DateTime.tryParse(end.text);
    title.dispose();
    start.dispose();
    end.dispose();
    if (ok != true) return;
    if (t.trim().isEmpty || a == null || b == null || !b.isAfter(a)) {
      setState(
        () => error = tr(
          'Comprueba título y horario',
          'Check the title and time',
        ),
      );
      return;
    }
    await mutate(event == null ? 'POST' : 'PATCH', event?['id'], {
      'summary': t,
      'start': {'dateTime': a.toUtc().toIso8601String()},
      'end': {'dateTime': b.toUtc().toIso8601String()},
    });
  }

  Future<void> mutate(
    String method,
    String? id, [
    Map<String, dynamic>? data,
  ]) async {
    try {
      final req = http.Request(
        method,
        Uri(
          scheme: 'https',
          host: 'www.googleapis.com',
          pathSegments: [
            'calendar',
            'v3',
            'calendars',
            calendar,
            'events',
            if (id != null) id,
          ],
        ),
      );
      req.headers.addAll({
        'Authorization': 'Bearer $access',
        'Content-Type': 'application/json',
      });
      if (data != null) req.body = jsonEncode(data);
      final r = await req.send();
      if (r.statusCode >= 300) throw Exception('Calendar ${r.statusCode}');
      await load();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      children: [
        ListTile(
          title: const Text('Google Calendar'),
          subtitle: Text(tr('Calendarios vinculados', 'Linked calendars')),
          trailing: TextButton(
            onPressed: busy ? null : connect,
            child: Text(
              access == null
                  ? tr('Vincular', 'Link')
                  : tr('Renovar acceso', 'Renew access'),
            ),
          ),
        ),
        if (access != null) ...[
          DropdownButton<String>(
            value: calendars.any((c) => c['id'] == calendar) ? calendar : null,
            items: [
              for (final c in calendars)
                DropdownMenuItem(
                  value: c['id'] as String,
                  child: Text(c['summary'] ?? c['id']),
                ),
            ],
            onChanged: busy
                ? null
                : (v) {
                    if (v != null) {
                      setState(() => calendar = v);
                      load();
                    }
                  },
          ),
          TextButton(
            onPressed: () {
              setState(() {
                access = null;
                events = [];
                calendars = [];
                error = '';
              });
            },
            child: Text(
              tr('Desconectar de esta vista', 'Disconnect from this view'),
            ),
          ),
          if (writable)
            TextButton(
              onPressed: busy ? null : () => edit(),
              child: Text(tr('Nuevo evento', 'New event')),
            ),
        ],
        if (busy) const LoadingBar(),
        if (error.isNotEmpty) Announce(Text(error)),
        for (final e in events)
          ListTile(
            leading: const Icon(Icons.calendar_today),
            title: Text(e['summary'] ?? tr('Evento', 'Event')),
            subtitle: Text(
              e['start']?['dateTime'] ?? e['start']?['date'] ?? '',
            ),
            trailing: writable && e['start']?['dateTime'] != null
                ? IconButton(
                    tooltip: tr(
                      'Editar ${e['summary'] ?? 'evento'}',
                      'Edit ${e['summary'] ?? 'event'}',
                    ),
                    icon: const Icon(Icons.edit),
                    onPressed: () => edit(e),
                  )
                : null,
          ),
      ],
    ),
  );
}

class ProfileArchives extends StatefulWidget {
  final Future<dynamic> Function(String) read;
  const ProfileArchives({super.key, this.read = api});
  @override
  State<ProfileArchives> createState() => _ProfileArchivesState();
}

class _ProfileArchivesState extends State<ProfileArchives> {
  // Keep the two requests independent. Opening the keyboard or changing
  // appearance should never refetch them or flash an empty section.
  late final history = widget.read('/seasons/history');
  late final awards = widget.read('/seasons/awards');
  Widget block(Future<dynamic> future, bool badge) => FutureBuilder<dynamic>(
    future: future,
    builder: (context, s) {
      final response = s.data;
      if (response is! List) return const SizedBox.shrink();
      final rows = response.whereType<Map>().where((r) {
        final key = r[badge ? 'season_id' : 'id'];
        final rank = r['rank'];
        return key is String &&
            key.trim().isNotEmpty &&
            rank is String &&
            rank.trim().isNotEmpty &&
            (badge || (r['xp'] is int && r['xp'] > 0));
      }).toList();
      if (rows.isEmpty) return const SizedBox.shrink();
      return QuestEntrance(
        child: Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                badge
                    ? tr('Insignias de cierre', 'Closing badges')
                    : tr('Temporadas archivadas', 'Archived seasons'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Panel(
                Column(
                  children: [
                    for (final r in rows)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                        ),
                        leading: Icon(
                          badge
                              ? Icons.verified_outlined
                              : Icons.shield_outlined,
                          color: badge ? context.lq.gold : context.lq.lilac,
                        ),
                        title: Text(
                          badge
                              ? "${r['rank']} · ${r['season_id']}"
                              : "${r['id']} · ${r['rank']}",
                        ),
                        subtitle: Text(
                          (badge
                                  ? [r['year']]
                                  : [
                                      r['name'],
                                      if (r['level'] != null)
                                        tr(
                                          "Nivel ${r['level']}",
                                          'Level ${r['level']}',
                                        ),
                                      if (r['friend_position'] != null)
                                        tr(
                                          "Puesto ${r['friend_position']}",
                                          'Position ${r['friend_position']}',
                                        ),
                                    ])
                              .whereType<String>()
                              .join(' · '),
                        ),
                        trailing: badge ? null : Text("${r['xp']} XP"),
                      ),
                  ],
                ),
                inset: 5,
              ),
            ],
          ),
        ),
      );
    },
  );
  @override
  Widget build(BuildContext context) =>
      Column(children: [block(history, false), block(awards, true)]);
}
