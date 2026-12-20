import 'dart:async';
import 'package:flutter/foundation.dart' as platform;
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:home_widget/home_widget.dart';
import 'look.dart';
import 'progress_share.dart';
import 'tools_pages.dart';
import 'firebase_options.dart';
import 'account.dart';
import 'model.dart';
import 'editor.dart';
import 'extras.dart';
import 'cache.dart';
import 'vector.dart';
import 'identity.dart';
import 'friends.dart';
import 'profile_summary.dart';
import 'manual.dart';
import 'dashboard.dart';
import 'style.dart';
import 'progress.dart';
import 'cosmetics.dart';
import 'reminders.dart';
import 'integrations.dart';
import 'lifequest_ai_page.dart';
import 'phone.dart';
import 'model_install.dart';
import 'note_data.dart';
import 'notes.dart';
import 'device_calendar.dart';
import 'agenda_picker.dart';
export 'editor.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  var local =
      (!platform.kIsWeb &&
          platform.defaultTargetPlatform == platform.TargetPlatform.android &&
          !const bool.fromEnvironment('ONLINE_MODE')) ||
      const bool.fromEnvironment('LOCAL_MODE');
  try {
    if (!local) {
      FirebaseOptions? options;
      try {
        options = DefaultFirebaseOptions.currentPlatform;
      } on UnsupportedError {
        local = true;
      }
      if (!local) await Firebase.initializeApp(options: options);
    }
    runApp(
      LifeQuest(
        await SharedPreferences.getInstance(),
        local: local,
        protect: local && androidPhone,
      ),
    );
  } catch (e) {
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: lifeTheme(),
        home: Scaffold(
          body: Center(
            child: Panel(
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(apiErrorMessage(e)),
                  FilledButton(
                    onPressed: main,
                    child: const Text('Reintentar'),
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

class LifeQuest extends StatefulWidget {
  final SharedPreferences prefs;
  final bool local;
  final bool protect;
  const LifeQuest(
    this.prefs, {
    super.key,
    this.local = false,
    this.protect = false,
  });
  @override
  State<LifeQuest> createState() => _LifeQuestState();
}

class _LifeQuestState extends State<LifeQuest> {
  SharedPreferences get prefs => widget.prefs;
  bool get local => widget.local;
  late bool signedOut = prefs.getBool(localOutKey) ?? false;
  void refreshLook() {
    if (mounted) setState(() {});
  }

  Future<void> enter() async {
    if (await prefs.remove(localOutKey) && mounted)
      setState(() => signedOut = false);
  }

  static const modeKey = 'lifequest-appearance';
  late ThemeMode mode =
      ThemeMode.values
          .where((m) => m.name == prefs.getString(modeKey))
          .firstOrNull ??
      ThemeMode.system;
  Future<void> setMode(ThemeMode value) async {
    final old = mode;
    setState(() => mode = value);
    try {
      if (!await prefs.setString(modeKey, value.name))
        throw StateError('storage');
    } catch (_) {
      if (mounted && mode == value) setState(() => mode = old);
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LifeQuest',
    debugShowCheckedModeBanner: false,
    theme: lifeTheme(Brightness.light, readLook(prefs, Brightness.light)),
    darkTheme: lifeTheme(Brightness.dark, readLook(prefs, Brightness.dark)),
    themeMode: mode,
    locale: const Locale('es', 'ES'),
    supportedLocales: const [Locale('es', 'ES')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (c, w) => MediaQuery(
      data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
      child: w!,
    ),
    home: local
        ? (signedOut
              ? SignedOut(enter)
              : widget.protect
              ? StartupLock(child: localHome())
              : localHome())
        : AccountGate(
            home: (u) => Home(
              prefs,
              uid: u.uid,
              key: ValueKey(u.uid),
              mode: mode,
              onTheme: setMode,
              onLook: refreshLook,
            ),
          ),
  );
  Widget localHome() => Home(
    prefs,
    uid: '__offline_v7__',
    local: true,
    mode: mode,
    onTheme: setMode,
    onLook: refreshLook,
    onExit: () {
      if (mounted) setState(() => signedOut = true);
    },
  );
}

class Home extends StatefulWidget {
  final SharedPreferences prefs;
  final String uid;
  final bool local;
  final ThemeMode mode;
  final ValueChanged<ThemeMode>? onTheme;
  final VoidCallback? onLook, onExit;
  const Home(
    this.prefs, {
    super.key,
    required this.uid,
    this.local = false,
    this.mode = ThemeMode.system,
    this.onTheme,
    this.onLook,
    this.onExit,
  });
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  Game g = Game();
  late final QuestCache cache;
  int tab = 0, revision = 0, edits = 0;
  final _history = <int>[];
  final eventDays = ValueNotifier<Set<String>>({});
  // Keep the same observer and connection while the month moves beside the day.
  final _calendarKey = GlobalKey();
  DateTime selected = DateTime.now(), lastDay = DateTime.now();
  Timer? timer, soon;
  bool dirty = false,
      syncing = false,
      damaged = false,
      storageError = false,
      pendingOnly = false,
      loggingOut = false;
  String syncStatus = 'Conectando…', query = '';
  final taskSearch = TextEditingController(),
      noteSearch = TextEditingController();
  Future<void> notices = Future.value();
  static const labels = [
    'Hoy',
    'Agenda',
    'Notas',
    'Temporada',
    'Clasificación',
    'Perfil',
  ];
  static const icons = [
    Icons.home_rounded,
    Icons.calendar_month_outlined,
    Icons.edit_note_rounded,
    Icons.shield_outlined,
    Icons.leaderboard_outlined,
    Icons.person_outline_rounded,
  ];
  bool get local => widget.local;
  String get space => local ? 'offline:${widget.uid}' : widget.uid;
  bool get assistantAvailable => local
      ? const bool.fromEnvironment('LOCAL_ASSISTANT', defaultValue: true)
      : const bool.fromEnvironment('AI_PREVIEW_UI');
  DateTime get now => DateTime.now();
  Season get season => Season.at(now);
  int get seasonXp => g.xpBetween(season.start, season.end);
  Progress get career => Progress(g.xp);
  Progress get pass => Progress(seasonXp, pass: true);
  int get level => career.level;
  int get sl => pass.level;
  StreamSubscription<Uri?>? widgetLink;
  static bool checkedLaunch = false;
  void fromWidget(Uri? link) {
    if (!mounted ||
        damaged ||
        loggingOut ||
        link?.scheme != 'lifequest' ||
        link?.host != 'widget')
      return;
    if (link!.path == '/notes') {
      go(2);
      return;
    }
    if (link.path == '/today' || link.path == '/pending') {
      go(0);
      setState(() => pendingOnly = link.path == '/pending');
    }
  }

  Future<void> watchWidgets() async {
    if (!androidPhone) return;
    try {
      if (!checkedLaunch) {
        checkedLaunch = true;
        final initial = await HomeWidget.initiallyLaunchedFromHomeWidget();
        if (mounted) fromWidget(initial);
      }
      if (mounted)
        widgetLink = HomeWidget.widgetClicked.listen(
          fromWidget,
          onError: (Object _) {},
        );
    } catch (_) {}
  }

  Future<void> readAlias() async {
    try {
      if (local) {
        await fallbackAlias(widget.prefs);
      } else {
        final p = await api('/profile');
        await widget.prefs.setString('lq-handle-${widget.uid}', p['name']);
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    cache = QuestCache(widget.prefs, space);
    try {
      final initial = cache.read();
      g = initial.game;
      dirty = initial.dirty;
      revision = initial.revision;
    } catch (_) {
      damaged = true;
      return;
    }
    final first = widget.prefs.getInt('look-home') ?? 0;
    if (tabs.contains(first)) tab = first;
    readAlias();
    watchWidgets();
    if (!local) {
      sync();
      if (PushService.supported &&
          (widget.prefs.getBool('push-$space') ?? false)) {
        PushService.enable(message).catchError((Object _) {
          message('No se pudieron activar los avisos. Revisa los permisos.');
        });
      }
    }
    refreshReminders();
    timer = Timer.periodic(const Duration(minutes: 1), (_) => resume());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      resume();
      if (!damaged && !loggingOut) refreshReminders();
    }
  }

  void resume() {
    if (!mounted || damaged || loggingOut) return;
    final d = now;
    if (dayKey(d) != dayKey(lastDay)) {
      if (dayKey(selected) == dayKey(lastDay)) selected = d;
      lastDay = d;
      refreshReminders();
    }
    setState(() {});
    if (!local) sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widgetLink?.cancel();
    eventDays.dispose();
    taskSearch.dispose();
    noteSearch.dispose();
    timer?.cancel();
    soon?.cancel();
    super.dispose();
  }

  void message(String s, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s), action: action));
  }

  Future<void> refreshReminders() {
    notices = notices.then((_) async {
      if (!mounted || loggingOut) return;
      try {
        await QuestWidget.update(g, widget.prefs, space);
      } catch (_) {
        debugPrint('Widget unavailable');
      }
      final enabled = widget.prefs.getBool('reminders-$space');
      if (enabled == null || !mounted || loggingOut) return;
      try {
        await Reminders.refresh(
          g,
          enabled: enabled,
          review: widget.prefs.getBool('review-$space') ?? true,
        );
      } catch (_) {
        if (enabled)
          message(
            'No se han podido programar los avisos. Revisa los permisos.',
          );
      }
    });
    return notices;
  }

  Future<void> persist() async {
    try {
      await cache.write(g, revision, dirty);
      if (mounted && storageError) setState(() => storageError = false);
    } catch (_) {
      if (mounted) setState(() => storageError = true);
    }
  }

  void change(VoidCallback f) {
    if (!mounted || damaged || loggingOut) return;
    setState(() {
      f();
      edits++;
      dirty = !local;
    });
    persist();
    refreshReminders();
    if (!local) {
      soon?.cancel();
      soon = Timer(const Duration(milliseconds: 450), sync);
    }
  }

  Future<void> sync() async {
    if (local || syncing || !mounted || loggingOut || damaged) return;
    final stamp = edits;
    setState(() {
      syncing = true;
      syncStatus = 'Pendiente de sincronizar';
    });
    try {
      final remote = dirty
          ? await api(
              '/state',
              method: 'PUT',
              body: {'revision': revision, 'state': jsonDecode(g.encode())},
              expectedUser: widget.uid,
            )
          : await api('/state', expectedUser: widget.uid);
      if (!mounted || loggingOut) return;
      if (stamp != edits) {
        soon?.cancel();
        soon = Timer(const Duration(milliseconds: 300), sync);
        return;
      }
      final rev = remote['revision'] as int;
      if (rev < revision) {
        syncStatus = 'La copia del servidor es anterior. Conservamos la local.';
        return;
      }
      if ((dirty || rev != revision) && remote['state'] != null) {
        final parsed = Game.decode(jsonEncode(remote['state']));
        g = parsed;
        revision = rev;
        dirty = false;
        await persist();
        refreshReminders();
      }
      if (mounted && stamp == edits) syncStatus = 'Sincronizado';
    } catch (e) {
      syncStatus = apiErrorMessage(e);
    } finally {
      syncing = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> create([Quest? suggestion]) async {
    final q = await showDialog<Quest>(
      context: context,
      builder: (_) =>
          QuestEditor(date: tab == 1 ? selected : now, suggestion: suggestion),
    );
    if (q == null || !mounted) return;
    change(() {
      g.quests.add(q);
      taskSearch.clear();
      query = '';
      pendingOnly = false;
    });
    message(
      q.due(now)
          ? 'Tarea creada para hoy.'
          : 'Tarea creada desde el ${q.start}.',
    );
  }

  Future<void> openAi() async {
    final q = await Navigator.push<Quest>(
      context,
      MaterialPageRoute(
        builder: (_) => androidPhone && local
            ? ModelInstall(uid: space, prefs: widget.prefs)
            : LifeQuestAiPage(uid: space, prefs: widget.prefs, local: local),
      ),
    );
    if (mounted && q != null) await create(q);
  }

  void complete(Quest q, DateTime d) {
    if (!g.quests.contains(q) || !g.due(d).contains(q)) return;
    if (dayKey(d).compareTo(dayKey(now)) > 0) {
      message('Podrás completarla cuando llegue ese día.');
      return;
    }
    if (!g.done(q, d) && !g.checked(q, d)) {
      message('Completa las subtareas primero.');
      return;
    }
    change(() => g.toggle(q, d));
    message(
      g.done(q, d)
          ? '¡Tarea completada! +${q.xp} XP'
          : 'Tarea pendiente de nuevo.',
    );
  }

  Future<void> manage(String v, Quest q, DateTime d) async {
    if (v == 'move') {
      final target = DateTime(d.year, d.month, d.day + 1);
      if (q.due(target) || g.due(target).contains(q)) {
        message('Ya tienes esa tarea al día siguiente.');
        return;
      }
      bool moved = false;
      change(() => moved = g.moveTo(q, d, target));
      message(
        moved
            ? 'Pospuesta al ${pretty(target)}.'
            : 'No se puede mover a esa fecha.',
      );
      return;
    }
    if (v == 'edit') {
      final edit = await showDialog<Quest>(
        context: context,
        builder: (_) => QuestEditor(date: d, existing: q),
      );
      if (edit != null && mounted) {
        if (!g.quests.contains(q)) {
          message('La tarea ha cambiado. Ábrela de nuevo.');
          return;
        }
        change(() => g.updateQuest(q, edit));
      }
      return;
    }
    if (!await confirm(
          'Eliminar tarea',
          q.frequency == 'once'
              ? '¿Quieres quitar «${q.title}»?'
              : 'Se quitará «${q.title}» de todos los días. Se conservará la experiencia ganada.',
          'Eliminar',
        ) ||
        !mounted ||
        !g.quests.contains(q))
      return;
    final i = g.quests.indexOf(q);
    change(() => g.quests.remove(q));
    message(
      'Tarea eliminada.',
      action: SnackBarAction(
        label: 'Deshacer',
        onPressed: () {
          if (!g.quests.any((x) => x.id == q.id))
            change(() => g.quests.insert(i.clamp(0, g.quests.length), q));
        },
      ),
    );
  }

  Future<bool> confirm(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
  Widget questTile(Quest q, DateTime d) {
    final done = g.done(q, d), items = g.checks[g.key(q, d)] ?? [];
    final meta = [
      if (q.time.isNotEmpty) q.time,
      if (q.deadline.isNotEmpty) 'hasta ${q.deadline}',
      if (q.frequency != 'once') 'Recurrente',
      if (q.medication) 'Medicación',
      '+${q.xp} XP',
    ];
    return Column(
      children: [
        const Divider(height: 19),
        Row(
          children: [
            Tooltip(
              message: done ? 'Marcar como pendiente' : 'Completar tarea',
              child: Checkbox(
                value: done,
                shape: const CircleBorder(),
                activeColor: context.lq.mint,
                onChanged: (_) => complete(q, d),
              ),
            ),
            Expanded(
              child: InkWell(
                onTap: () => complete(q, d),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      q.title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: done ? context.lq.subtle : null,
                        decoration: done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      meta.join(' · '),
                      style: TextStyle(
                        color: done ? context.lq.mint : context.lq.subtle,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Opciones de ${q.title}',
              onSelected: (v) => manage(v, q, d),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('Editar tarea')),
                if (!done && !q.medication)
                  const PopupMenuItem(
                    value: 'move',
                    child: Text('Posponer un día'),
                  ),
                const PopupMenuItem(
                  value: 'remove',
                  child: Text('Eliminar tarea'),
                ),
              ],
            ),
          ],
        ),
        if (q.items.isNotEmpty)
          ExpansionTile(
            tilePadding: const EdgeInsets.only(left: 14),
            title: Text('Subtareas · ${items.length}/${q.items.length}'),
            children: [
              for (var i = 0; i < q.items.length; i++)
                CheckboxListTile(
                  value: items.contains(i),
                  title: Text(q.items[i]),
                  onChanged: (v) =>
                      change(() => g.setChecked(q, d, i, v == true)),
                ),
            ],
          ),
      ],
    );
  }

  Widget quests(DateTime d) {
    final list = g.due(d), done = list.where((q) => g.done(q, d)).length;
    final shown = list
        .where(
          (q) =>
              (!pendingOnly || !g.done(q, d)) &&
              q.title.toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    return Panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tab == 0 ? 'Misiones de hoy' : 'Tareas del día',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                  ),
                ),
              ),
              Text(
                '$done/${list.length}',
                style: TextStyle(
                  color: context.lq.lilac,
                  fontWeight: FontWeight.w700,
                ),
              ),
              IconButton(
                tooltip: pendingOnly ? 'Mostrar todas' : 'Solo pendientes',
                onPressed: () => setState(() => pendingOnly = !pendingOnly),
                icon: Icon(
                  pendingOnly ? Icons.filter_alt : Icons.filter_alt_outlined,
                  color: pendingOnly ? context.lq.mint : context.lq.subtle,
                  size: 22,
                ),
              ),
            ],
          ),
          if (list.length >= 5 || query.isNotEmpty)
            TextFormField(
              controller: taskSearch,
              onChanged: (v) => setState(() => query = v),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Buscar tarea',
              ),
            ),
          if (list.isNotEmpty)
            LinearProgressIndicator(
              value: done / list.length,
              color: context.lq.mint,
              minHeight: 4,
              borderRadius: BorderRadius.circular(20),
            ),
          for (final q in shown) questTile(q, d),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                children: [
                  Icon(
                    list.isEmpty ? Icons.add_task : Icons.task_alt_rounded,
                    color: context.lq.mint,
                    size: 42,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    list.isEmpty
                        ? 'Tu agenda está libre'
                        : query.isNotEmpty
                        ? 'Sin coincidencias'
                        : '¡Todo completado!',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    list.isEmpty
                        ? 'Empieza con una tarea sencilla.'
                        : query.isNotEmpty
                        ? 'Prueba con otro nombre.'
                        : 'No hay tareas pendientes.',
                    style: TextStyle(color: context.lq.subtle),
                  ),
                  const SizedBox(height: 15),
                  OutlinedButton.icon(
                    onPressed: () => create(),
                    icon: const Icon(Icons.add),
                    label: const Text('Crear tarea'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget streak() {
    final visits = g.streak(now);
    return Panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.local_fire_department_rounded, color: context.lq.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$visits ${visits == 1 ? "día" : "días"} de racha',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            g.rest(now)
                ? 'Día libre para tu racha'
                : g.completeDay(now)
                ? '¡Objetivos cumplidos!'
                : 'Completa tus tareas para sumar un día.',
            style: TextStyle(fontSize: 13, color: context.lq.subtle),
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              for (int i = 1; i <= 7; i++)
                Expanded(
                  child: weekDay(
                    DateTime(now.year, now.month, now.day + i - now.weekday),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget weekDay(DateTime d) {
    final done = g.completeDay(d), active = dayKey(d) == dayKey(now);
    return Tooltip(
      message: pretty(d),
      child: InkWell(
        onTap: () => go(1, d),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'LMXJVSD'[d.weekday - 1],
                style: TextStyle(
                  color: context.lq.subtle,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done
                    ? context.lq.mint
                    : active
                    ? context.lq.selected
                    : context.lq.bg,
                border: active ? Border.all(color: context.lq.lilac) : null,
              ),
              child: done
                  ? Icon(Icons.check, size: 17, color: context.lq.ink)
                  : FittedBox(
                      child: Text(
                        '${d.day}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget insight(
    IconData icon,
    String name,
    String value,
    VoidCallback onTap,
  ) => Card(
    child: ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      leading: Icon(icon, color: context.lq.lilac),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(value),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
  Widget today() {
    final tomorrow = DateTime(now.year, now.month, now.day + 1),
        n = g.due(tomorrow).length;
    return DashboardLayout(
      prefs: widget.prefs,
      uid: space,
      panels: {
        'Nivel y experiencia': Adventure(g.xp, g.xpBetween(now, now), g.coins),
        'Misiones de hoy': quests(now),
        'Racha': streak(),
        'Concentración': FocusTimer(widget.prefs, space),
        'Agenda': insight(
          Icons.event_outlined,
          'Mañana',
          '$n ${n == 1 ? "tarea prevista" : "tareas previstas"}',
          () => go(1, tomorrow),
        ),
        'Temporada': insight(
          Icons.shield_outlined,
          season.name,
          'Nivel $sl · ${ranks[rankIndex(sl)]}',
          () => go(3),
        ),
        'Récord personal': insight(
          Icons.emoji_events_outlined,
          'Mejor día',
          '${g.bestDay} XP',
          () => go(5),
        ),
      },
    );
  }

  Widget agenda() {
    final month = Card(
      child: ValueListenableBuilder<Set<String>>(
        valueListenable: eventDays,
        builder: (context, days, _) => AgendaPicker(
          selected: selected,
          eventDays: days,
          hasTasks: (d) => g.due(d).isNotEmpty,
          onDay: (v) => go(1, v),
        ),
      ),
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                pretty(selected) + ', ' + selected.year.toString(),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                ),
              ),
            ),
            TextButton(onPressed: () => go(1, now), child: const Text('Hoy')),
          ],
        ),
        if (androidPhone)
          DeviceCalendar(
            key: _calendarKey,
            day: selected,
            game: g,
            prefs: widget.prefs,
            scope: space,
            revision: edits,
            changed: change,
            onSelectDay: (v) => go(1, v),
            onDays: (days) {
              if (mounted && tab == 1) eventDays.value = days;
            },
          )
        else if (!local)
          GoogleAgenda(day: selected),
        const SizedBox(height: 8),
        quests(selected),
      ],
    );
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 648 &&
            MediaQuery.textScalerOf(context).scale(14) <= 18) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 10, child: month),
              const SizedBox(width: 16),
              Expanded(flex: 11, child: details),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [month, const SizedBox(height: 12), details],
        );
      },
    );
  }

  Future<void> editNote([int? i, NoteKind kind = NoteKind.text]) async {
    int? slot = i;
    String? expected = i == null ? null : g.notes[i];
    final original = expected;
    bool conflict = false;
    Future<void> autoSave(String? value) async {
      if (!mounted || damaged || loggingOut)
        throw StateError('Perfil no disponible');
      final old = expected;
      final index = slot;
      final same =
          index != null && index < g.notes.length && g.notes[index] == old;
      if (value == null && index == null && !storageError) return;
      if (old != value) {
        setState(() {
          // A different device may have replaced the snapshot during this edit.
          if (same) {
            if (value == null) {
              g.notes.removeAt(index);
              slot = null;
            } else {
              g.notes[index] = value;
            }
          } else if (value != null) {
            conflict = conflict || index != null;
            slot = g.notes.length;
            g.notes.add(value);
          }
          expected = value;
          edits++;
          dirty = !local;
        });
      }
      // QuestCache serializes writes. Note changes do not reschedule notifications.
      try {
        await cache.write(g, revision, dirty);
      } catch (_) {
        if (mounted) setState(() => storageError = true);
        rethrow;
      }
      if (!mounted) return;
      if (storageError) setState(() => storageError = false);
      if (old != null && old != value) unawaited(releaseUnused(old));
      if (!local) {
        soon?.cancel();
        soon = Timer(const Duration(milliseconds: 650), sync);
      }
    }

    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            MemoPage(original: original, kind: kind, onSave: autoSave),
      ),
    );
    if (!mounted) return;
    if (expected != null && !Memo.read(expected!).matches(noteSearch.text)) {
      setState(noteSearch.clear);
    }
    if (conflict)
      message(
        'La nota cambió en otro dispositivo. Se ha conservado una copia.',
      );
  }

  Future<void> releaseUnused(String old) async {
    if (!local || !androidPhone) return;
    final ids = Memo.read(old).media.toSet();
    if (ids.isEmpty) return;
    await cache.queue;
    if (!mounted || storageError || damaged) return;
    try {
      // Check both the saved copy and the live one, including an undone deletion.
      for (final text in [...cache.read().game.notes, ...g.notes]) {
        ids.removeAll(Memo.read(text).media);
      }
      for (final id in ids) {
        await discardMedia(id);
      }
    } catch (_) {
      /* Keep media if the saved snapshot cannot be read. */
    }
  }

  Widget notes() => NotesBoard(
    notes: g.notes,
    search: noteSearch,
    filter: (_) => setState(() {}),
    open: (i, k) => editNote(i, k),
    update: (i, m) => change(() => g.notes[i] = m.encode()),
    remove: (i) {
      final removed = g.notes[i];
      change(() => g.notes.removeAt(i));
      final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
      final bar = messenger.showSnackBar(
        SnackBar(
          content: const Text('Nota eliminada.'),
          action: SnackBarAction(
            label: 'Deshacer',
            onPressed: () => change(
              () => g.notes.insert(i.clamp(0, g.notes.length), removed),
            ),
          ),
        ),
      );
      bar.closed.then((_) {
        if (mounted) releaseUnused(removed);
      });
    },
  );

  Widget heading(String s) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Text(
      s,
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
    ),
  );
  Widget panel(Widget child) =>
      Padding(padding: const EdgeInsets.only(bottom: 16), child: Panel(child));
  Widget seasonPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      heading('${season.id} · ${season.name}'),
      panel(
        Column(
          children: [
            Crest(rank: rankIndex(sl), season: season.id, year: season.year),
            const SizedBox(height: 8),
            Text(
              ranks[rankIndex(sl)] + ' · Pase $sl',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            Text('$seasonXp XP de temporada · Nivel total $level'),
            Text('Hasta ${dayKey(season.end)}'),
            const SizedBox(height: 12),
            Text('${g.coins} QuestCoins'),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: pass.fraction,
              minHeight: 7,
              borderRadius: BorderRadius.circular(9),
            ),
            const SizedBox(height: 6),
            Text(
              '${pass.earned} de ${pass.needed} XP · Faltan ${pass.left} XP',
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: g.passes.contains(season.id) || g.coins < 10
                  ? null
                  : () => change(() {
                      g.spent += 10;
                      g.passes.add(season.id);
                    }),
              child: Text(
                g.passes.contains(season.id)
                    ? 'Pase desbloqueado'
                    : 'Desbloquear pase · 10 monedas',
              ),
            ),
          ],
        ),
      ),
      heading('Rangos del pase'),
      for (var i = 0; i < ranks.length; i++) rankTile(i),
    ],
  );

  Widget rankTile(int i) {
    final active = rankIndex(sl) == i, achieved = sl >= thresholds[i];
    final key = [season.id, '$i', season.year].join('|');
    final claimed = g.claimed.contains(key),
        ready = g.passes.contains(season.id) && achieved;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        color: active ? context.lq.selected : context.lq.panelColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: active ? context.lq.lilac : context.lq.line,
            width: active ? 1.5 : 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Crest(rank: i, season: season.id, year: season.year, size: 66),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ranks[i],
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                    Text(
                      'Nivel ' +
                          thresholds[i].toString() +
                          (active ? ' · Actual' : ''),
                      style: TextStyle(color: context.lq.subtle),
                    ),
                    if (!claimed && ready)
                      TextButton(
                        onPressed: () => change(() => g.claimed.add(key)),
                        child: const Text('Reclamar'),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (claimed)
                Icon(
                  Icons.check_circle_outline,
                  color: context.lq.mint,
                  semanticLabel: 'Reclamado',
                )
              else if (!achieved)
                Icon(
                  Icons.lock_outline,
                  size: 19,
                  color: context.lq.subtle,
                  semanticLabel: 'Bloqueado',
                )
              else if (active)
                Icon(
                  Icons.flag_rounded,
                  color: context.lq.lilac,
                  semanticLabel: 'Rango actual',
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> backup() async {
    try {
      await Clipboard.setData(
        ClipboardData(text: damaged ? cache.raw ?? '' : g.encode()),
      );
      message('Copia en el portapapeles. Guárdala en un archivo privado.');
    } catch (_) {
      message('El dispositivo no permite copiar los datos.');
    }
  }

  Future<void> restore() async {
    try {
      final raw = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
      if (raw.length > 2000000) throw const FormatException();
      final obj = jsonDecode(raw);
      final fresh = Game.decode(jsonEncode(obj['game'] ?? obj));
      if (!mounted ||
          !await confirm(
            'Restaurar copia',
            'Se reemplazarán tus tareas, notas y progreso por los de la copia (${fresh.quests.length} tareas y ${fresh.notes.length} notas). Tendrás que volver a conectar tus calendarios. Las citas de Google se conservan.',
            'Restaurar',
          ) ||
          !mounted)
        return;
      // Never publish changes from a restored profile under an old calendar link.
      final binding = 'google-device-v1-$space';
      if (widget.prefs.containsKey(binding)) await widget.prefs.remove(binding);
      for (final k in widget.prefs.getKeys().where(
        (k) => k.startsWith('[${jsonEncode(binding)},'),
      )) {
        await widget.prefs.remove(k);
      }
      await cache.write(fresh, 0, false);
      if (mounted) {
        setState(() {
          damaged = false;
          g = fresh;
          revision = 0;
          dirty = false;
          storageError = false;
        });
        timer ??= Timer.periodic(const Duration(minutes: 1), (_) => resume());
        refreshReminders();
        message('Copia restaurada.');
      }
    } catch (_) {
      message('No se pudo restaurar. Comprueba el contenido copiado.');
    }
  }

  int profileVersion = 0;
  Color get frameColor => g.frame == 'default'
      ? context.lq.lilac
      : Color(
          int.parse(
            rankColors[int.parse(g.frame.split('|')[1])].replaceFirst(
              '#',
              '0xff',
            ),
          ),
        );
  Widget profile() {
    final who = person(local, widget.prefs);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProfileSummary(
          key: ValueKey(profileVersion),
          name: who.name,
          handle: who.handle,
          localStore: local ? widget.prefs : null,
          career: career,
          pass: pass,
          season: season,
          frame: frameColor,
          streak: g.streak(now),
          completed: g.completions.length,
          onPass: () => go(3),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => shareProgress(context),
          icon: const Icon(Icons.ios_share_rounded),
          label: const Text('Compartir progreso'),
        ),
        const SizedBox(height: 10),
        if (!local || androidPhone)
          FriendsPanel(
            prefs: widget.prefs,
            local: local,
            name: '@${who.handle}',
            career: career,
            pass: pass,
            openRanking: () => go(4),
          ),
        if (!local) ...[const SeasonHistory(), const SeasonAwards()],
        if (g.claimed.isNotEmpty) ...[
          heading('Vitrina'),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final k in g.claimed)
                Crest(
                  rank: int.parse(k.split('|')[1]),
                  season: k.split('|')[0],
                  year: k.split('|')[2],
                ),
            ],
          ),
        ],
        heading('Mi cuenta'),
        OptionGroup([
          ListTile(
            leading: const Icon(Icons.manage_accounts_outlined),
            title: const Text('Editar perfil'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => editProfile(context),
          ),
          if (!local || androidPhone) ...[
            ListTile(
              leading: const Icon(Icons.link_rounded),
              title: Text(googleTitle),
              subtitle: Text(googleHint),
              onTap: () => connectGoogle(context),
            ),
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: const Text('Cambiar contraseña'),
              subtitle: local
                  ? const Text('Bloqueo de apertura en este móvil')
                  : null,
              onTap: () => openPassword(context, local),
            ),
          ],
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Cerrar sesión'),
            textColor: Theme.of(context).colorScheme.error,
            iconColor: Theme.of(context).colorScheme.error,
            onTap: closeSession,
          ),
        ]),
      ],
    );
  }

  Widget gear() => IconButton.filledTonal(
    tooltip: 'Ajustes',
    onPressed: openSettings,
    icon: const Icon(Icons.settings_outlined),
  );
  String get googleTitle => googleLinked(local, widget.prefs)
      ? (local ? 'Cuenta de Google' : 'Google vinculado')
      : 'Vincular con Google';
  String get googleHint => local
      ? (widget.prefs.getString(localGoogleKey) ?? 'Cuenta preferida de Agenda')
      : 'Acceso a tu perfil en línea';
  Future<void> connectGoogle(BuildContext ctx) async {
    final result = await manageGoogle(ctx, local, widget.prefs);
    if (mounted) {
      setState(() {});
      if (result != null) message(result);
    }
  }

  Future<void> editProfile(BuildContext ctx) async {
    await Navigator.of(ctx).push(
      MaterialPageRoute(
        builder: (_) =>
            AccountEdit(local: local, prefs: widget.prefs, frame: frameColor),
      ),
    );
    if (mounted) setState(() => profileVersion++);
  }

  Future<void> shareProgress(BuildContext ctx) async {
    await Navigator.of(ctx).push(
      MaterialPageRoute(
        builder: (_) => ProgressShare(
          store: local ? widget.prefs : null,
          handle: person(local, widget.prefs).handle,
          career: career,
          pass: pass,
          streak: g.streak(now),
          completed: g.completions.length,
          season: season,
        ),
      ),
    );
  }

  Future<void> closeSession() async {
    if (loggingOut) return;
    if (!await confirm(
          '¿Cerrar sesión?',
          local
              ? 'Los datos se quedan en este teléfono. Si quieres protegerlos al volver a entrar, configura antes una contraseña de apertura.'
              : 'Dejarás de recibir avisos de esta cuenta en el dispositivo.',
          'Cerrar sesión',
        ) ||
        !mounted)
      return;
    await cache.queue;
    if (!mounted) return;
    if ((!local && (dirty || syncing)) || storageError) {
      message('Espera a que se guarden tus cambios antes de salir.');
      return;
    }
    loggingOut = true;
    try {
      await notices.timeout(const Duration(seconds: 20));
      if (!local &&
          PushService.supported &&
          (widget.prefs.getBool('push-$space') ?? false))
        await PushService.disable();
      if (widget.prefs.getBool('reminders-$space') ?? false)
        await Reminders.refresh(g, enabled: false);
      try {
        await QuestWidget.clear();
      } on MissingPluginException {}
      if (local && !await widget.prefs.setBool(localOutKey, true))
        throw StateError('storage');
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      if (local) {
        widget.onExit?.call();
      } else {
        await FirebaseAuth.instance.signOut();
      }
    } catch (_) {
      loggingOut = false;
      message('No se pudo cerrar la sesión. Inténtalo otra vez.');
      await refreshReminders();
    }
  }

  Widget dataPage() => StatefulBuilder(
    builder: (ctx, rebuild) => SettingsBody('Tus datos', [
      if (local)
        Panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Copia de seguridad',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              const Text(
                'La copia incluye tareas, progreso, textos, listas y dibujos. El perfil, las tarjetas de amigos, los eventos locales, las fotos y los audios se quedan en este móvil y se pierden si desinstalas la app.',
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: backup,
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Copiar datos'),
              ),
              TextButton(
                onPressed: () async {
                  await restore();
                  if (ctx.mounted) rebuild(() {});
                },
                child: const Text('Restaurar desde el portapapeles'),
              ),
            ],
          ),
        )
      else ...[
        panel(Text(syncStatus)),
        FilledButton(
          onPressed: () async {
            await sync();
            if (ctx.mounted) rebuild(() {});
          },
          child: const Text('Sincronizar ahora'),
        ),
      ],
    ]),
  );
  Future<void> openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OptionsPage(
          options: (ctx, reload) {
            Future<void> push(Widget page) async {
              await Navigator.of(
                ctx,
              ).push(MaterialPageRoute(builder: (_) => page));
              if (ctx.mounted) reload();
            }

            return [
              OptionRow(
                'Tu cuenta',
                Icons.badge_outlined,
                'Editar perfil',
                'Foto, nombre, usuario y correo',
                'avatar datos personales',
                () async {
                  await editProfile(ctx);
                  if (ctx.mounted) reload();
                },
              ),
              if (!local || androidPhone) ...[
                OptionRow(
                  'Tu cuenta',
                  Icons.lock_outline,
                  'Cambiar contraseña',
                  local
                      ? 'Protege la apertura de LifeQuest'
                      : 'Seguridad de la cuenta',
                  'acceso bloqueo clave',
                  () => openPassword(ctx, local),
                ),
                OptionRow(
                  'Tu cuenta',
                  Icons.link_rounded,
                  googleTitle,
                  googleHint,
                  'google calendar vincular conexión',
                  () async {
                    await connectGoogle(ctx);
                    if (ctx.mounted) reload();
                  },
                ),
              ],
              OptionRow(
                'Personalización',
                Icons.palette_outlined,
                'Interfaz',
                'Tema, colores, cristal e inicio',
                'claro oscuro apariencia navegación tamaño compacto transparente glass',
                () => push(
                  LookPage(widget.prefs, (m) => widget.onTheme?.call(m), () {
                    widget.onLook?.call();
                    refreshReminders();
                  }),
                ),
              ),
              if (g.claimed.isNotEmpty)
                OptionRow(
                  'Personalización',
                  Icons.military_tech_outlined,
                  'Marcos de colección',
                  'Elige la insignia de tu foto',
                  'temporada',
                  () => push(
                    StatefulBuilder(
                      builder: (c, redraw) =>
                          SettingsBody('Marcos de colección', [
                            Panel(
                              Cosmetics(
                                game: g,
                                select: (v) {
                                  change(() => g.frame = v);
                                  redraw(() {});
                                },
                              ),
                            ),
                          ]),
                    ),
                  ),
                ),
              if (Reminders.supported)
                OptionRow(
                  'Personalización',
                  Icons.notifications_none_rounded,
                  'Notificaciones',
                  'Recordatorios y aviso de prueba',
                  'permisos alarmas sonido hora exacta',
                  () => push(
                    AlertsPage(widget.prefs, space, local, refreshReminders),
                  ),
                ),
              if (androidPhone)
                OptionRow(
                  'Personalización',
                  Icons.widgets_outlined,
                  'Widgets',
                  'Racha, pendientes y notas',
                  'escritorio pantalla inicio privacidad',
                  () =>
                      push(WidgetsPage(widget.prefs, space, refreshReminders)),
                ),
              OptionRow(
                'Actividad y privacidad',
                Icons.ios_share_rounded,
                'Compartir progreso',
                'Vista previa de tu imagen',
                'tarjeta nivel racha estadísticas',
                () => shareProgress(ctx),
              ),
              OptionRow(
                'Actividad y privacidad',
                Icons.storage_rounded,
                'Tus datos',
                local ? 'Copiar y restaurar' : 'Sincronizar ahora',
                'seguridad copia exportar importar respaldo',
                () => push(dataPage()),
              ),
              if (androidPhone)
                OptionRow(
                  'Actividad y privacidad',
                  Icons.admin_panel_settings_outlined,
                  'Permisos del dispositivo',
                  'Cámara, calendario, audio y avisos',
                  'notificaciones micrófono galería',
                  () async {
                    try {
                      await phone.invokeMethod('settings');
                    } catch (_) {
                      message('Abre los permisos en Ajustes de Android.');
                    }
                  },
                ),
              OptionRow(
                'Ayuda',
                Icons.menu_book_outlined,
                'Manual de usuario',
                'Guías con imágenes paso a paso',
                'preguntas instrucciones',
                () => push(const UserManual()),
              ),
              OptionRow(
                'Sesión',
                Icons.logout,
                'Cerrar sesión',
                local ? 'Perfil local' : 'Cuenta en línea',
                'salir desconectar',
                closeSession,
                alert: true,
              ),
            ];
          },
        ),
      ),
    );
    if (mounted) setState(() => profileVersion++);
  }

  void go(int i, [DateTime? day, bool back = false]) {
    if (i != tab) FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (i != tab && !back) {
        if (i == 0) {
          _history.clear();
        } else {
          _history.add(tab);
          if (_history.length > 32) _history.removeAt(1);
        }
      }
      if (tab == 1 && i != 1) eventDays.value = {};
      tab = i;
      taskSearch.clear();
      query = '';
      noteSearch.clear();
      pendingOnly = false;
      if (day != null) selected = day;
    });
  }

  List<int> get tabs => [0, 1, 2, 3, if (!local) 4, 5];
  Widget content() => switch (tab) {
    0 => today(),
    1 => agenda(),
    2 => notes(),
    3 => seasonPage(),
    4 => SocialPage(sync: sync),
    _ => profile(),
  };
  Widget assistant() => IconButton.filledTonal(
    tooltip: 'Asistente de LifeQuest',
    onPressed: openAi,
    icon: Icon(Icons.auto_awesome_outlined, color: context.lq.lilac),
  );
  Widget status() => !local
      ? IconButton(
          onPressed: syncing ? null : sync,
          tooltip: syncStatus,
          icon: Icon(
            syncing
                ? Icons.sync
                : dirty
                ? Icons.cloud_upload_outlined
                : Icons.cloud_done_outlined,
            color: dirty ? context.lq.gold : context.lq.subtle,
          ),
        )
      : Padding(
          padding: EdgeInsets.symmetric(horizontal: 7),
          child: Text(
            'Local',
            style: TextStyle(color: context.lq.subtle, fontSize: 13),
          ),
        );
  Widget side(bool wide) {
    final compact = MediaQuery.sizeOf(context).height < 550;
    final sideInset = MediaQuery.paddingOf(context).left;
    return Container(
      width:
          (wide
              ? 222.0
              : compact
              ? 66.0
              : 80.0) +
          sideInset,
      decoration: BoxDecoration(
        color: context.lq.rail,
        border: Border(right: BorderSide(color: context.lq.line)),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            if (!compact)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 29),
                child: wide
                    ? const Brand()
                    : Icon(Icons.bolt, color: context.lq.lilac, size: 36),
              ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 12),
                primary: false,
                children: [
                  for (final i in tabs)
                    Padding(
                      padding: EdgeInsets.only(bottom: compact ? 2 : 6),
                      child: Tooltip(
                        message: labels[i],
                        child: Material(
                          color: tab == i
                              ? context.lq.selected
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(18),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => go(i),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: compact ? 13 : 16,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (wide) const SizedBox(width: 16),
                                  Icon(
                                    icons[i],
                                    size: 21,
                                    color: tab == i
                                        ? context.lq.lilac
                                        : context.lq.subtle,
                                  ),
                                  if (wide) ...[
                                    const SizedBox(width: 22),
                                    Expanded(
                                      child: Text(
                                        labels[i],
                                        style: TextStyle(
                                          color: tab == i
                                              ? context.lq.lilac
                                              : context.lq.subtle,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (assistantAvailable) ...[
                    Divider(height: compact ? 8 : 34),
                    wide
                        ? OutlinedButton.icon(
                            onPressed: openAi,
                            icon: const Icon(Icons.auto_awesome_outlined),
                            label: const Text('Asistente IA'),
                          )
                        : assistant(),
                  ],
                ],
              ),
            ),
            if (!local && !compact) status(),
            if (wide)
              Material(
                color: Colors.transparent,
                child: ListTile(
                  onTap: () => go(5),
                  leading: CircleAvatar(
                    backgroundColor: context.lq.selected,
                    child: Icon(Icons.person_outline, color: context.lq.lilac),
                  ),
                  title: Text(
                    local ? 'Perfil local' : 'Mi perfil',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text('Nivel $level'),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
            if (!compact) const SizedBox(height: 18),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (damaged)
      return Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Panel(
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'No se ha podido abrir la copia local. Se conserva para recuperarla.',
                  ),
                  TextButton(
                    onPressed: backup,
                    child: const Text('Copiar datos'),
                  ),
                  if (local)
                    TextButton(
                      onPressed: restore,
                      child: const Text('Restaurar copia'),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    final size = MediaQuery.sizeOf(context),
        landscape = size.width > size.height && size.height < 550,
        narrow = size.width < 700 && !(landscape && size.width >= 520),
        scale = MediaQuery.textScalerOf(context).scale(14),
        wide = size.width >= 1120 && scale < 21 && !landscape,
        short = size.width < 380 || scale > 17;
    final entries = tabs;
    final label = tab == 2 ? 'Nueva nota' : 'Nueva tarea';
    void add() {
      if (tab == 2) {
        editNote();
      } else {
        create();
      }
    }

    return PopScope<Object?>(
      canPop: tab == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && tab != 0) {
          go(_history.isNotEmpty ? _history.removeLast() : 0, null, true);
        }
      },
      child: Scaffold(
        appBar: narrow
            ? AppBar(
                title: const Brand(),
                actions: [
                  if (tab != 5 && (!short || !local)) status(),
                  if (tab != 5 && assistantAvailable) assistant(),
                  if (tab == 5) gear(),
                  if (tab <= 2) const SizedBox(width: 5),
                  if (tab <= 2)
                    IconButton.filled(
                      tooltip: label,
                      onPressed: add,
                      icon: Icon(
                        Icons.add_rounded,
                        size: 27,
                        color: context.lq.ink,
                      ),
                    ),
                  const SizedBox(width: 10),
                ],
              )
            : null,
        body: Aura(
          child: Row(
            children: [
              if (!narrow) side(wide),
              Expanded(
                child: SafeArea(
                  left: narrow,
                  child: Column(
                    children: [
                      if (storageError)
                        MaterialBanner(
                          content: const Text(
                            'No se pudo guardar. Conserva una copia antes de salir.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: backup,
                              child: const Text('Copiar'),
                            ),
                            TextButton(
                              onPressed: persist,
                              child: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      if (!local &&
                          dirty &&
                          !syncing &&
                          syncStatus != 'Pendiente de sincronizar')
                        MaterialBanner(
                          content: Text(syncStatus),
                          actions: [
                            TextButton(
                              onPressed: sync,
                              child: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      Expanded(
                        child: SingleChildScrollView(
                          key: PageStorageKey('tab-$tab'),
                          padding: EdgeInsets.symmetric(
                            horizontal: narrow || landscape ? 16 : 30,
                            vertical: landscape
                                ? 6
                                : narrow
                                ? 12
                                : 28,
                          ),
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: tab == 0 ? 1170 : 760,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              labels[tab],
                                              style: TextStyle(
                                                fontSize: landscape
                                                    ? 23
                                                    : narrow
                                                    ? 28
                                                    : 32,
                                                fontWeight: FontWeight.w900,
                                                letterSpacing: -1,
                                              ),
                                            ),
                                            if (tab == 0)
                                              Text(
                                                pretty(now),
                                                style: TextStyle(
                                                  color: context.lq.subtle,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (tab == 5 && !narrow) gear(),
                                      if (tab <= 2 && !narrow)
                                        FilledButton.icon(
                                          onPressed: add,
                                          icon: const Icon(Icons.add),
                                          label: Text(label),
                                        ),
                                    ],
                                  ),
                                  SizedBox(height: landscape ? 8 : 20),
                                  KeyedSubtree(
                                    key: ValueKey(tab),
                                    child: content(),
                                  ),
                                  const SizedBox(height: 20),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: !narrow
            ? null
            : NavigationBar(
                height: 70,
                selectedIndex: entries.indexOf(tab),
                labelBehavior: short || context.lq.shortNav
                    ? NavigationDestinationLabelBehavior.onlyShowSelected
                    : NavigationDestinationLabelBehavior.alwaysShow,
                onDestinationSelected: (i) => go(entries[i]),
                destinations: [
                  for (final i in entries)
                    NavigationDestination(
                      icon: Icon(icons[i]),
                      label: const [
                        'Hoy',
                        'Agenda',
                        'Notas',
                        'Pase',
                        'Ranking',
                        'Perfil',
                      ][i],
                    ),
                ],
              ),
      ),
    );
  }
}
