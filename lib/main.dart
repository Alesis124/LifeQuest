import 'a11y.dart';
import 'section_navigation.dart';
import 'session.dart';
import 'device_access.dart';
import 'reward.dart';
import 'motion.dart';
import 'task_sync.dart';
import 'spark.dart';

import 'dart:async';

import 'lifequest_firebase.dart';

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
import 'birthdays.dart';
import 'calendar_memory.dart';
import 'challenges.dart';
import 'model.dart';
import 'editor.dart';
import 'extras.dart';
import 'cache.dart';
import 'vector.dart';
import 'identity.dart';
import 'friend_notices.dart';
import 'full_backup.dart';
import 'friends.dart';
import 'friends_page.dart';
import 'delete_account.dart';
import 'privacy.dart';
import 'profile_summary.dart';
import 'manual.dart';
import 'dashboard.dart';
import 'style.dart';
import 'progress.dart';
import 'cosmetics.dart';
import 'reminders.dart';
import 'welcome.dart';
import 'integrations.dart';
import 'quick_done.dart';
import 'lifequest_ai_page.dart';
import 'phone.dart';
import 'achievements.dart';
import 'background.dart';
import 'showcase.dart';
import 'sounds.dart';
import 'export.dart';
import 'update.dart';
import 'model_install.dart';
import 'note_data.dart';
import 'note_share.dart';
import 'notes.dart';
import 'device_calendar.dart';
import 'agenda_picker.dart';
import 'i18n.dart';
import 'language.dart';
import 'language_models.dart';
import 'english_assistant_page.dart';
export 'editor.dart';

Future<void> _restoreAccount() async {
  if (portableAuth) {
    await LifeSession.desktop.restore();
    return;
  }
  final app = await Firebase.initializeApp(
    options: androidPhone
        ? androidFirebase
        : DefaultFirebaseOptions.currentPlatform,
  );
  if (app.options.projectId != androidFirebase.projectId) {
    throw StateError('Proyecto de Firebase inesperado');
  }
  try {
    await FirebaseAuth.instance.setLanguageCode(appLanguage);
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const local = bool.fromEnvironment('LOCAL_MODE');
  try {
    late SharedPreferences prefs;
    // The local snapshot and the authenticated session are independent.
    // Wait for both before resolving the user or showing a protected view.
    await Future.wait<void>([
      SharedPreferences.getInstance().then<void>((value) {
        prefs = value;
        loadLanguage(value);
      }),
      if (!local) _restoreAccount(),
    ]);
    runApp(LifeQuest(prefs, local: local, protect: androidPhone));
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
                    child: Text(tr('Reintentar', 'Retry')),
                  ),
                  TextButton(
                    onPressed: () async => runApp(
                      LifeQuest(
                        await SharedPreferences.getInstance(),
                        local: true,
                        protect: androidPhone,
                      ),
                    ),
                    child: Text(tr('Abrir perfil local', 'Open local profile')),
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
  late bool guest =
      !widget.local &&
      (prefs.getBool('lq-guest') ?? false) &&
      LifeSession.current == null;
  bool get local => widget.local || guest;
  Future<void> chooseLocal() async {
    if (await prefs.setBool('lq-guest', true)) {
      await prefs.remove(localOutKey);
      if (mounted)
        setState(() {
          signedOut = false;
          guest = true;
        });
    }
  }

  Future<void> chooseOnline() async {
    await prefs.remove('lq-guest');
    if (mounted) setState(() => guest = false);
  }

  late bool signedOut = prefs.getBool(localOutKey) ?? false;
  void refreshLook() {
    if (mounted) setState(() {});
  }

  Future<void> enter() async {
    if (await prefs.remove(localOutKey) && mounted)
      setState(() => signedOut = false);
  }

  @override
  void initState() {
    super.initState();
    appLanguage = savedLanguage(prefs);
    languageNotifier.value = appLanguage;
    languageNotifier.addListener(languageChanged);
    unawaited(tellPhoneLanguage());
  }

  @override
  void dispose() {
    languageNotifier.removeListener(languageChanged);
    super.dispose();
  }

  void languageChanged() {
    if (!mounted) return;
    setState(() {});
    repaintAll(context);
    unawaited(tellPhoneLanguage());
    if (!widget.local && !portableAuth) {
      unawaited(
        Future<void>(
          () => FirebaseAuth.instance.setLanguageCode(appLanguage),
        ).catchError((Object _) {}),
      );
    }
  }

  /// Los avisos y diálogos de Android salen en el mismo idioma que la app.
  Future<void> tellPhoneLanguage() async {
    if (!androidPhone) return;
    try {
      await appChannel.invokeMethod<void>('language', appLanguage);
    } catch (_) {}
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
    scaffoldMessengerKey: appMessenger,
    title: 'LifeQuest',
    debugShowCheckedModeBanner: false,
    theme: lifeTheme(
      Brightness.light,
      readLook(
        prefs,
        Brightness.light,
        highContrast: MediaQuery.highContrastOf(context),
      ),
    ),
    darkTheme: lifeTheme(
      Brightness.dark,
      readLook(
        prefs,
        Brightness.dark,
        highContrast: MediaQuery.highContrastOf(context),
      ),
    ),
    themeMode: mode,
    locale: english ? const Locale('en') : const Locale('es', 'ES'),
    supportedLocales: const [Locale('es', 'ES'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (c, w) =>
        MediaQuery(data: accessMedia(MediaQuery.of(c), prefs), child: w!),
    home: local
        ? (signedOut
              ? SignedOut(enter)
              : widget.protect
              ? StartupLock(child: localHome())
              : localHome())
        : AccountGate(
            guest: chooseLocal,
            hasCache: (uid) {
              final name = prefs.getString('lq-handle-$uid');
              return name != null &&
                  usernameError(name) == null &&
                  QuestCache(prefs, uid).raw != null;
            },
            home: (u, profile) => Home(
              prefs,
              initialProfile: profile,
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
    onOnline: widget.local ? null : chooseOnline,
    onExit: () {
      if (!widget.local) {
        chooseOnline();
        return;
      }
      if (mounted) setState(() => signedOut = true);
    },
  );
}

class Home extends StatefulWidget {
  final SharedPreferences prefs;
  final String uid;
  final bool local;
  final Future<dynamic>? initialProfile;
  final ThemeMode mode;
  final ValueChanged<ThemeMode>? onTheme;
  final VoidCallback? onLook, onExit;
  final Future<void> Function()? onOnline;
  const Home(
    this.prefs, {
    super.key,
    required this.uid,
    this.local = false,
    this.initialProfile,
    this.mode = ThemeMode.system,
    this.onTheme,
    this.onLook,
    this.onExit,
    this.onOnline,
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
  final _calendarKey = GlobalKey<DeviceCalendarState>();
  DateTime selected = DateTime.now(), lastDay = DateTime.now();
  Timer? timer, soon;
  bool loadingAccount = false, importing = false;
  Future<void>? _syncInFlight;
  bool get syncing => _syncInFlight != null;
  bool dirty = false,
      damaged = false,
      storageError = false,
      pendingOnly = false,
      loggingOut = false;
  String syncStatus = tr('Conectando…', 'Connecting…'), query = '';
  final taskSearch = TextEditingController(),
      noteSearch = TextEditingController();
  Future<void> notices = Future.value();
  static List<String> get labels => [
    tr('Hoy', 'Today'),
    tr('Agenda', 'Calendar'),
    tr('Notas', 'Notes'),
    tr('Temporada', 'Season'),
    tr('Clasificación', 'Ranking'),
    tr('Perfil', 'Profile'),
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
  bool get assistantAvailable => local || androidPhone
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
    if (link.path == '/pass') {
      go(3);
      return;
    }
    if (link.path == '/streak') {
      go(0);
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
      await HomeWidget.registerInteractivityCallback(widgetAction);
    } catch (_) {}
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

  /// Recoge un enlace de amistad o un texto compartido desde otra app.
  Future<void> openIncoming() async {
    if (!androidPhone || damaged || loggingOut || loadingAccount) return;
    try {
      final data = await appChannel.invokeMapMethod<String, String>(
        'takeIncoming',
      );
      if (data == null || !mounted) return;
      // Se ha tocado un aviso de solicitud o de reto.
      final open = data['open'];
      if (open != null) {
        if (local) return;
        Navigator.of(context).popUntil((r) => r.isFirst);
        if (open == 'retos') {
          await openChallenges();
        } else {
          go(5);
          await openFriends();
        }
        return;
      }
      final text = data['text'], value = data['friend'];
      if (text != null) {
        final memo = memoFromShared(data['title'] ?? '', text);
        if (memo.empty) return;
        change(() => g.notes.add(memo.encode()));
        Navigator.of(context).popUntil((r) => r.isFirst);
        go(2);
        message(tr('Nota guardada en LifeQuest.', 'Note saved in LifeQuest.'));
        return;
      }
      if (value == null) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      go(5);
      await openFriends(link: value);
    } catch (_) {}
  }

  /// El apartado de amigos. Con un enlace recibido o para añadir a alguien,
  /// sigue ahí mismo una vez abierto.
  Future<void> openFriends({String? link, bool add = false}) async {
    // Una clave por visita: la anterior puede estar aún cerrándose.
    final panel = GlobalKey<FriendsPanelState>();
    unawaited(
      Navigator.of(context)
          .push<void>(
            MaterialPageRoute(
              builder: (routeContext) => FriendsPage(
                panelKey: panel,
                prefs: widget.prefs,
                local: local,
                name: '@${person(local, widget.prefs).handle}',
                career: career,
                pass: pass,
                onBio: cacheBio,
                openRanking: () {
                  Navigator.of(routeContext).pop();
                  go(4);
                },
              ),
            ),
          )
          .then((_) {
            // Al volver, el resumen del perfil se vuelve a pedir.
            if (mounted) setState(() => profileVersion++);
          }),
    );
    if (link == null && !add) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (link != null) {
      await panel.currentState?.receive(link);
    } else {
      await panel.currentState?.add();
    }
  }

  Future<void> cacheBio(String value) async {
    if (local ||
        !mounted ||
        widget.prefs.getString('lq-bio-${widget.uid}') == value)
      return;
    await widget.prefs.setString('lq-bio-${widget.uid}', value);
    if (mounted) setState(() {});
  }

  Future<void> readAlias() async {
    try {
      if (local) {
        await fallbackAlias(widget.prefs);
      } else {
        final p =
            await (widget.initialProfile ??
                api('/profile', expectedUser: widget.uid));
        if (!mounted ||
            p['name'] is! String ||
            usernameError(p['name']) != null)
          return;
        await widget.prefs.setString('lq-handle-${widget.uid}', p['name']);
        if (p['bio'] is String) await cacheBio(p['bio']);
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    languageNotifier.addListener(languageChanged);
    cache = QuestCache(widget.prefs, space);
    loadingAccount = !local && cache.raw == null;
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
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !loggingOut && !damaged && !loadingAccount)
        refreshReminders();
      if (mounted && !loggingOut) enter();
    });
    timer = Timer.periodic(const Duration(minutes: 1), (_) => resume());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) rewards.currentState?.clear();
    if (state == AppLifecycleState.paused && dirty && !local) {
      soon?.cancel();
      sync();
    }
    if (state == AppLifecycleState.resumed) {
      resume();
      unawaited(UpdateTask.current?.resume() ?? Future<void>.value());
      if (!welcoming) {
        openIncoming().then((_) {
          if (mounted && !loggingOut) checkForUpdate(context);
        });
      }
      if (!damaged && !loggingOut) {
        refreshReminders();
        if (!welcoming) unawaited(friendAlerts());
      }
    }
  }

  bool welcoming = false;

  /// Al entrar: permisos (solo la primera vez), lo que llegue de fuera y
  /// actualizaciones.
  Future<void> enter() async {
    if (!damaged) {
      welcoming = true;
      try {
        await welcome(context, widget.prefs);
      } finally {
        welcoming = false;
      }
      if (!mounted || loggingOut) return;
      if (!local && await restoreCalendars(widget.prefs, space)) {
        if (!mounted || loggingOut) return;
        setState(() => edits++);
        unawaited(sync());
      }
      if (local) unawaited(addBirthdays());
      if (!mounted || loggingOut) return;
      if (!loadingAccount) refreshReminders();
      unawaited(friendAlerts());
    }
    await openIncoming();
    if (mounted && !loggingOut) await checkForUpdate(context);
  }

  /// Solo una cuenta en línea tiene solicitudes y retos de los que avisar.
  Future<void> friendAlerts() => local
      ? silenceFriendNotices()
      : syncFriendNotices(widget.prefs, widget.uid);

  void resume() {
    if (!mounted || damaged || loggingOut) return;
    final d = now;
    if (dayKey(d) != dayKey(lastDay)) {
      if (dayKey(selected) == dayKey(lastDay)) selected = d;
      lastDay = d;
      refreshReminders();
    }
    setState(() {});
    notices = notices.then((_) => applyPending());
    if (!local) sync();
    // Con cuenta se miran después de sincronizar, sobre los datos al día.
    if (local) unawaited(addBirthdays());
  }

  String? _birthdayStamp;
  DateTime? _birthdayScan;

  /// Crea «Felicitar a…» para los cumpleaños de tus calendarios.
  Future<void> addBirthdays() async {
    if (!androidPhone || !mounted || damaged || loggingOut || loadingAccount) {
      return;
    }
    final today = now;
    final stamp =
        '${dayKey(today)}|${widget.prefs.getBool(birthdaysKey(space))}|'
        '${widget.prefs.getString(selectionKey(space))}';
    if (stamp == _birthdayStamp &&
        _birthdayScan != null &&
        today.difference(_birthdayScan!).inMinutes < 15) {
      return;
    }
    _birthdayStamp = stamp;
    _birthdayScan = today;
    final found = await upcomingBirthdays(widget.prefs, space, today);
    if (found.isEmpty || !mounted || loggingOut || (!local && dirty)) return;
    final seenKey = 'lq-bdays-$space';
    final seen = widget.prefs.getStringList(seenKey) ?? [];
    // Lo que ya creaste o borraste no vuelve.
    final fresh = [
      for (final q in found)
        if (!seen.contains(q.id) &&
            !g.quests.any(
              (x) =>
                  x.id == q.id ||
                  x.start == q.start &&
                      x.title.toLowerCase() == q.title.toLowerCase(),
            ))
          q,
    ];
    final next = {...seen, for (final q in found) q.id}.toList();
    await widget.prefs.setStringList(
      seenKey,
      next.length > 200 ? next.sublist(next.length - 200) : next,
    );
    if (fresh.isEmpty || !mounted || loggingOut) return;
    change(() => g.quests.addAll(fresh));
    message(
      fresh.length == 1
          ? tr(
              '🎂 ${fresh.first.title}: añadido a tus tareas.',
              '🎂 ${fresh.first.title}: added to your tasks.',
            )
          : tr(
              '🎂 ${fresh.length} cumpleaños añadidos a tus tareas.',
              '🎂 ${fresh.length} birthdays added to your tasks.',
            ),
    );
  }

  List<Duel> duels = [];
  DateTime? _duelCheck;
  bool _duelsLoaded = false;

  /// Retos con amigos: invitaciones para la tarjeta y tareas de los hábitos.
  Future<void> checkDuels() async {
    if (local || !mounted || damaged || loggingOut || loadingAccount) return;
    if (_duelCheck != null && now.difference(_duelCheck!).inMinutes < 15) {
      return;
    }
    _duelCheck = now;
    try {
      final next = Duel.list(
        await api('/challenges', expectedUser: widget.uid),
      );
      if (mounted && !loggingOut) useDuels(next);
    } catch (_) {
      // Se volverá a mirar; un servidor sin actualizar no tiene retos.
    }
  }

  void useDuels(List<Duel> next) {
    _duelsLoaded = true;
    setState(() => duels = next);
    adoptDuels(next);
  }

  /// Crea la tarea de cada hábito aceptado y retira la de los cancelados.
  void adoptDuels(List<Duel> list) {
    if (!mounted || damaged || loggingOut || loadingAccount || dirty) return;
    final seenKey = 'lq-duels-$space';
    final seen = widget.prefs.getStringList(seenKey) ?? [];
    final (:fresh, :gone, seen: next) = planDuels(
      g.quests,
      list,
      seen,
      dayKey(now),
    );
    if (next.length != seen.length) widget.prefs.setStringList(seenKey, next);
    if (fresh.isEmpty && gone.isEmpty) return;
    change(() {
      g.quests.removeWhere(gone.contains);
      g.quests.addAll(fresh);
    });
    message(
      fresh.isEmpty
          ? tr(
              'Un reto se ha cancelado y se ha quitado de tus tareas.',
              'A challenge was cancelled and has been removed from your tasks.',
            )
          : tr(
              'Reto aceptado: ya está en tus tareas.',
              'Challenge accepted: it is now in your tasks.',
            ),
    );
  }

  Future<void> openChallenges() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ChallengesPage(
          read: () => g,
          now: () => now,
          online: !local,
          add: (q) {
            if (!g.quests.any((x) => x.id == q.id)) {
              change(() => g.quests.add(q));
            }
          },
          check: (q) => change(() {
            g.toggle(q, now);
            if (g.done(q, now)) collectAchievements(g, now);
          }),
          onDuels: useDuels,
          server: (path, {String method = 'GET', Object? body}) async {
            // Las marcas salen de la copia del servidor: que esté al día.
            if (dirty) await sync();
            return api(
              path,
              method: method,
              body: body,
              expectedUser: widget.uid,
            );
          },
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  /// Aplica lo marcado como hecho desde los widgets y los avisos.
  Future<void> applyPending() async {
    if (!androidPhone || !mounted || damaged || loggingOut || loadingAccount) {
      return;
    }
    try {
      final mine = readMarks(
        await HomeWidget.getWidgetData<String>(marksKey),
      ).where((m) => m.space == space).toList();
      if (mine.isEmpty || !mounted || loggingOut) return;
      var count = 0;
      var earned = <Achievement>[];
      change(() {
        count = applyMarks(g, mine, now).length;
        if (count > 0) earned = collectAchievements(g, now);
      });
      await persist();
      // Lo apuntado mientras tanto se conserva para la próxima vez.
      final left = readMarks(
        await HomeWidget.getWidgetData<String>(marksKey),
      ).where((m) => !mine.contains(m));
      await HomeWidget.saveWidgetData<String>(marksKey, writeMarks(left));
      if (count == 0 || !mounted) return;
      playSound(widget.prefs, earned.isNotEmpty ? 'trophy' : 'done');
      message(
        count == 1
            ? tr(
                'Tarea completada desde fuera de la app.',
                'Task completed from outside the app.',
              )
            : tr(
                '$count tareas completadas desde fuera de la app.',
                '$count tasks completed from outside the app.',
              ),
      );
    } catch (_) {
      debugPrint('Pending marks unavailable');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    languageNotifier.removeListener(languageChanged);
    widgetLink?.cancel();
    pageFocus.dispose();
    eventDays.dispose();
    taskSearch.dispose();
    noteSearch.dispose();
    timer?.cancel();
    soon?.cancel();
    super.dispose();
  }

  void languageChanged() {
    if (mounted && !damaged) unawaited(refreshReminders());
  }

  void message(String s, {SnackBarAction? action}) {
    if (!mounted) return;
    rewards.currentState?.clear();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s), action: action));
  }

  Future<void> refreshReminders() {
    notices = notices.then((_) async {
      if (!mounted || loggingOut) return;
      try {
        await applyDefaults(widget.prefs, space);
      } catch (_) {
        debugPrint('Defaults unavailable');
      }
      // Antes de redibujar los widgets, para no perder lo marcado en ellos.
      await applyPending();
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
          reviewMinute: widget.prefs.getInt('evening-$space') ?? 1350,
          showTitle: widget.prefs.getBool('review-names-$space') ?? true,
        );
        await Reminders.comeback(g, enabled: enabled);
      } catch (_) {
        if (enabled)
          message(
            tr(
              'No se han podido programar los avisos. Revisa los permisos.',
              'Could not schedule the reminders. Check the permissions.',
            ),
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
    rewards.currentState?.clear();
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

  Future<void> sync() {
    if (local || !mounted || loggingOut || damaged || importing) {
      return Future<void>.value();
    }
    // A caller such as Ranking must wait for an outstanding task upload.
    // Always release the shared future, even if preparing the request fails.
    return _syncInFlight ??= _syncOnce().whenComplete(() {
      _syncInFlight = null;
      if (mounted) setState(() {});
    });
  }

  Future<void> _syncOnce() async {
    final stamp = edits;
    final sent = dirty ? g.encode() : null;
    setState(() {
      syncStatus = tr('Pendiente de sincronizar', 'Waiting to sync');
    });
    try {
      final remote = sent != null
          ? await api(
              '/state',
              method: 'PUT',
              body: {'revision': revision, 'state': jsonDecode(sent)},
              expectedUser: widget.uid,
            )
          : await api('/state', expectedUser: widget.uid);
      if (!mounted || loggingOut) return;
      final state = decodeState(
        remote,
        previous: revision,
        wrote: sent != null,
      );
      if (stamp != edits) {
        // Acknowledge only what was actually sent. A fast undo must be
        // compared against the successful write rather than its old base.
        if (sent != null && state.game?.encode() == sent) {
          revision = state.revision;
          await persist();
        }
        soon?.cancel();
        soon = Timer(const Duration(milliseconds: 300), sync);
        return;
      }
      final first = loadingAccount;
      loadingAccount = false;
      if ((dirty || state.revision != revision || first) &&
          state.game != null) {
        g = state.game!;
        edits++;
        revision = state.revision;
        dirty = false;
        await persist();
        if (mounted) refreshReminders();
      } else if (first) {
        await persist();
      }
      if (mounted && !dirty) {
        syncStatus = tr('Sincronizado', 'Synced');
        unawaited(publishStreak());
        unawaited(addBirthdays());
        // Lo que no se pudo crear con cambios pendientes, ahora sí.
        if (_duelsLoaded) adoptDuels(duels);
        unawaited(checkDuels());
      }
    } catch (e) {
      syncStatus = e is StateError && e.message == 'older-state'
          ? tr(
              'El servidor tiene una versión anterior. Se conserva tu copia.',
              'The server has an older version. Your copy is kept.',
            )
          : apiErrorMessage(e);
    } finally {
      if (mounted && dirty && stamp != edits) {
        soon?.cancel();
        soon = Timer(const Duration(milliseconds: 300), sync);
      }
    }
  }

  /// La racha que se ve en tu perfil la calcula la
  /// app; se manda solo cuando cambia, como mucho una vez al día.
  Future<void> publishStreak() async {
    final value = g.streak(now);
    final key = 'lq-card-${widget.uid}';
    final stamp = '$value|${dayKey(now)}';
    if (widget.prefs.getString(key) == stamp) return;
    try {
      await api(
        '/card',
        method: 'PUT',
        body: {'streak': value},
        expectedUser: widget.uid,
      );
      if (mounted && !loggingOut) await widget.prefs.setString(key, stamp);
    } catch (_) {
      // Un servidor antiguo o sin conexión: se intenta en otro momento.
    }
  }

  Future<void> create([Quest? suggestion, bool habit = false]) async {
    final q = await showDialog<Quest>(
      context: context,
      builder: (_) => QuestEditor(
        date: tab == 1 ? selected : now,
        suggestion: suggestion,
        startRepeat: habit,
      ),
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
          ? tr('Tarea creada para hoy.', 'Task created for today.')
          : tr(
              'Tarea creada desde el ${q.start}.',
              'Task created from ${q.start}.',
            ),
    );
  }

  Future<void> openAi() async {
    final english = androidPhone && assistantLanguage(widget.prefs) == 'en';
    final result = await Navigator.push<Object>(
      context,
      MaterialPageRoute(
        builder: (_) => english
            ? EnglishAssistantPage(prefs: widget.prefs)
            : androidPhone
            ? ModelInstall(uid: space, prefs: widget.prefs)
            : LifeQuestAiPage(uid: space, prefs: widget.prefs, local: local),
      ),
    );
    if (!mounted) return;
    // Desde un asistente se puede pasar al otro.
    if (result == 'es' || result == 'en') {
      await widget.prefs.setString(assistantLanguageKey, result as String);
      if (mounted) await openAi();
      return;
    }
    if (result is Quest) await create(result);
    if (result is List<Quest>) addQuests(result);
  }

  /// Varias propuestas del asistente ya revisadas en pantalla.
  void addQuests(List<Quest> drafts) {
    final base = DateTime.now().microsecondsSinceEpoch;
    change(() {
      for (final (i, q) in drafts.indexed) {
        final copy = Quest.fromJson(q.toJson()..['id'] = '${base + i}');
        if (copy.title.length > 512) copy.title = copy.title.substring(0, 512);
        g.quests.add(copy);
      }
      taskSearch.clear();
      query = '';
      pendingOnly = false;
    });
    message(
      drafts.length == 1
          ? tr('Tarea añadida.', 'Task added.')
          : tr(
              '${drafts.length} tareas añadidas.',
              '${drafts.length} tasks added.',
            ),
    );
  }

  final rewards = GlobalKey<RewardLayerState>();
  int travel = 0;

  void complete(Quest q, DateTime d) {
    if (!g.quests.contains(q) || !g.due(d).contains(q)) return;
    if (dayKey(d).compareTo(dayKey(now)) > 0) {
      message(
        tr(
          'Podrás completarla cuando llegue ese día.',
          'You will be able to complete it when that day arrives.',
        ),
      );
      return;
    }
    if (!g.done(q, d) && !g.checked(q, d)) {
      message(
        tr('Completa las subtareas primero.', 'Complete the subtasks first.'),
      );
      return;
    }
    final today = dayKey(d) == dayKey(now);
    final checked = g.done(q, d);
    final affectsStreak = today && q.required;
    final wasLit = affectsStreak && g.completeDay(now);
    var earned = <Achievement>[];
    change(() {
      g.toggle(q, d);
      if (g.done(q, d)) earned = collectAchievements(g, now);
    });
    if (g.done(q, d) == checked) return;
    if (checked) {
      message(tr('Tarea pendiente de nuevo.', 'Task pending again.'));
      return;
    }
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final ignited = affectsStreak && !wasLit && g.completeDay(now);
    playSound(
      widget.prefs,
      earned.isNotEmpty
          ? 'trophy'
          : ignited
          ? 'streak'
          : 'done',
    );
    rewards.currentState?.show(
      earned: q.xp,
      trophy: earned.isEmpty
          ? null
          : earned.length == 1
          ? tr(
              '¡Logro: ${earned.first.name}!',
              'Achievement: ${earned.first.name}!',
            )
          : tr(
              '¡${earned.length} logros nuevos!',
              '${earned.length} new achievements!',
            ),
      days: ignited ? g.streak(now) : null,
      left: affectsStreak && !ignited
          ? g.due(now).where((q) => q.required && !g.done(q, now)).length
          : null,
    );
  }

  Future<void> manage(String v, Quest q, DateTime d) async {
    if (v == 'move') {
      final target = DateTime(d.year, d.month, d.day + 1);
      if (q.due(target) || g.due(target).contains(q)) {
        message(
          tr(
            'Ya tienes esa tarea al día siguiente.',
            'You already have that task on the next day.',
          ),
        );
        return;
      }
      bool moved = false;
      change(() => moved = g.moveTo(q, d, target));
      message(
        moved
            ? tr(
                'Pospuesta al ${pretty(target)}.',
                'Postponed to ${pretty(target)}.',
              )
            : tr(
                'No se puede mover a esa fecha.',
                'It cannot be moved to that date.',
              ),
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
          message(
            tr(
              'La tarea ha cambiado. Ábrela de nuevo.',
              'The task has changed. Open it again.',
            ),
          );
          return;
        }
        change(() => g.updateQuest(q, edit));
      }
      return;
    }
    if (!await confirm(
          tr('Eliminar tarea', 'Delete task'),
          q.frequency == 'once'
              ? tr(
                  '¿Quieres quitar «${q.title}»?',
                  'Do you want to remove «${q.title}»?',
                )
              : tr(
                  'Se quitará «${q.title}» de todos los días. Se conservará la experiencia ganada.',
                  '«${q.title}» will be removed from every day. The experience earned is kept.',
                ),
          tr('Eliminar', 'Delete'),
        ) ||
        !mounted ||
        !g.quests.contains(q))
      return;
    final i = g.quests.indexOf(q);
    change(() => g.quests.remove(q));
    message(
      tr('Tarea eliminada.', 'Task deleted.'),
      action: SnackBarAction(
        label: tr('Deshacer', 'Undo'),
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
              child: Text(tr('Cancelar', 'Cancel')),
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
      if (q.deadline.isNotEmpty)
        tr('hasta ${q.deadline}', 'until ${q.deadline}'),
      if (q.frequency != 'once') tr('Recurrente', 'Recurring'),
      if (q.medication) tr('Medicación', 'Medication'),
      '+${q.xp} XP',
    ];
    return Column(
      children: [
        const Divider(height: 19),
        TaskWash(
          key: ValueKey(('wash', q.id, dayKey(d))),
          done: done,
          accent: context.lq.mint,
          child: Row(
            children: [
              Expanded(
                child: MergeSemantics(
                  child: Row(
                    children: [
                      Tooltip(
                        excludeFromSemantics: true,
                        message: done
                            ? tr('Marcar como pendiente', 'Mark as pending')
                            : tr('Completar tarea', 'Complete task'),
                        child: Pulse(
                          key: ValueKey((q.id, dayKey(d))),
                          value: done,
                          highlight: done,
                          burst: true,
                          child: Checkbox(
                            semanticLabel: [
                              q.title,
                              ...meta,
                              q.required
                                  ? tr(
                                      'Cuenta para la racha',
                                      'Counts for the streak',
                                    )
                                  : tr('Opcional', 'Optional'),
                              if (q.items.isNotEmpty)
                                tr(
                                  '${items.length} de ${q.items.length} subtareas',
                                  '${items.length} of ${q.items.length} subtasks',
                                ),
                            ].join(', '),
                            value: done,
                            shape: const CircleBorder(),
                            activeColor: context.lq.mint,
                            onChanged: (_) => complete(q, d),
                          ),
                        ),
                      ),
                      Expanded(
                        child: ExcludeSemantics(
                          child: InkWell(
                            canRequestFocus: false,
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
                                    decoration: done
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  meta.join(' · '),
                                  style: TextStyle(
                                    color: done
                                        ? context.lq.mint
                                        : context.lq.subtle,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: tr('Opciones de ${q.title}', 'Options for ${q.title}'),
                onSelected: (v) => manage(v, q, d),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Text(tr('Editar tarea', 'Edit task')),
                  ),
                  if (!done && !q.medication)
                    PopupMenuItem(
                      value: 'move',
                      child: Text(tr('Posponer un día', 'Postpone one day')),
                    ),
                  PopupMenuItem(
                    value: 'remove',
                    child: Text(tr('Eliminar tarea', 'Delete task')),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (q.items.isNotEmpty)
          ExpansionTile(
            tilePadding: const EdgeInsets.only(left: 14),
            title: Text(
              tr(
                'Subtareas · ${items.length}/${q.items.length}',
                'Subtasks · ${items.length}/${q.items.length}',
              ),
            ),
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
                child: Semantics(
                  container: true,
                  header: true,
                  child: Heading(
                    Text(
                      tab == 0
                          ? tr('Misiones de hoy', 'Today\'s quests')
                          : tr('Tareas del día', 'Tasks of the day'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 19,
                      ),
                    ),
                  ),
                ),
              ),
              Semantics(
                container: true,
                excludeSemantics: true,
                label: tr(
                  '$done de ${list.length} tareas completadas',
                  '$done of ${list.length} tasks completed',
                ),
                child: Pulse(
                  value: done,
                  child: Text(
                    '$done/${list.length}',
                    style: TextStyle(
                      color: context.lq.lilac,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: pendingOnly
                    ? tr('Mostrar todas', 'Show all')
                    : tr('Solo pendientes', 'Pending only'),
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
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: tr('Buscar tarea', 'Search task'),
              ),
            ),
          if (list.isNotEmpty)
            TweenAnimationBuilder<double>(
              tween: Tween(end: done / list.length),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 330),
              curve: Curves.easeOutCubic,
              builder: (c, x, _) => ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: x,
                  color: context.lq.mint,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          for (final (slot, q) in shown.indexed)
            TaskSlot(
              key: ValueKey((q.id, dayKey(d), 'mission')),
              slot: slot,
              child: questTile(q, d),
            ),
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
                  Heading(
                    Text(
                      list.isEmpty
                          ? tr('Tu agenda está libre', 'Your schedule is free')
                          : query.isNotEmpty
                          ? tr('Sin coincidencias', 'No matches')
                          : tr('¡Todo completado!', 'All done!'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    list.isEmpty
                        ? tr(
                            'Empieza con una tarea sencilla.',
                            'Start with a simple task.',
                          )
                        : query.isNotEmpty
                        ? tr('Prueba con otro nombre.', 'Try another name.')
                        : tr(
                            'No hay tareas pendientes.',
                            'There are no pending tasks.',
                          ),
                    style: TextStyle(color: context.lq.subtle),
                  ),
                  const SizedBox(height: 15),
                  OutlinedButton.icon(
                    onPressed: () => create(),
                    icon: const Icon(Icons.add),
                    label: Text(tr('Crear tarea', 'Create task')),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget streak() {
    final run = g.run(now), visits = run.days;
    return Panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Semantics(
                container: true,
                child: LiveFlame(days: visits, lit: g.completeDay(now)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Pulse(
                  value: visits,
                  highlight: g.completeDay(now),
                  child: Text(
                    tr(
                      '$visits ${visits == 1 ? "día" : "días"} de racha',
                      '$visits ${visits == 1 ? "day" : "day"} streak',
                    ),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            g.rest(now)
                ? tr('Día libre para tu racha', 'Free day for your streak')
                : g.completeDay(now)
                ? tr('¡Objetivos cumplidos!', 'Goals met!')
                : tr(
                    'Completa tus tareas para sumar un día.',
                    'Complete your tasks to add a day.',
                  ),
            style: TextStyle(fontSize: 13, color: context.lq.subtle),
          ),
          const SizedBox(height: 8),
          Semantics(
            container: true,
            child: Row(
              children: [
                Icon(
                  run.shields > 0 ? Icons.shield : Icons.shield_outlined,
                  size: 18,
                  color: context.lq.lilac,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    [
                      run.shields == 1
                          ? tr('1 protector', '1 shield')
                          : tr(
                              '${run.shields} protectores',
                              '${run.shields} shields',
                            ),
                      if (run.shields < shieldMax)
                        tr(
                          'otro en ${run.toNext} ${run.toNext == 1 ? "día" : "días"}',
                          'another in ${run.toNext} ${run.toNext == 1 ? "day" : "days"}',
                        ),
                    ].join(' · '),
                    style: TextStyle(fontSize: 13, color: context.lq.subtle),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              for (int i = 1; i <= 7; i++)
                Expanded(
                  child: weekDay(
                    DateTime(now.year, now.month, now.day + i - now.weekday),
                    run.saved,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget weekDay(DateTime d, Set<String> saved) {
    final done = g.completeDay(d), active = dayKey(d) == dayKey(now);
    final shielded = !done && saved.contains(dayKey(d));
    return Semantics(
      container: true,
      button: true,
      label: [
        if (active) tr('Hoy', 'Today'),
        pretty(d),
        if (done)
          tr('Racha conseguida', 'Streak earned')
        else if (shielded)
          tr('Salvado con un protector', 'Saved with a shield')
        else if (g.rest(d))
          tr('Día de descanso', 'Rest day')
        else if (dayKey(d).compareTo(dayKey(now)) <= 0)
          tr('Racha sin completar', 'Streak not completed')
        else
          tr('Con tareas', 'With tasks'),
      ].join(', '),
      hint: tr('Abrir en Agenda', 'Open in Calendar'),
      child: Tooltip(
        message: pretty(d),
        excludeFromSemantics: true,
        child: InkWell(
          onTap: () => go(1, d),
          child: ExcludeSemantics(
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
                Pulse(
                  value: done,
                  highlight: done,
                  burst: done,
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 380),
                    curve: Curves.easeOutCubic,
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
                      border: active
                          ? Border.all(color: context.lq.lilac)
                          : null,
                    ),
                    child: done
                        ? Icon(Icons.check, size: 17, color: context.lq.ink)
                        : shielded
                        ? Icon(Icons.shield, size: 17, color: context.lq.lilac)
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
                ),
              ],
            ),
          ),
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
        'Nivel y experiencia': Adventure(g.xp, g.xpBetween(now, now)),
        'Misiones de hoy': quests(now),
        'Retos': ChallengeCard(
          game: g,
          now: now,
          duels: duels,
          onOpen: openChallenges,
        ),
        'Racha': streak(),
        'Concentración': FocusTimer(widget.prefs, space),
        'Agenda': insight(
          Icons.event_outlined,
          tr('Mañana', 'Tomorrow'),
          '$n ${n == 1 ? "tarea prevista" : "tareas previstas"}',
          () => go(1, tomorrow),
        ),
        'Temporada': insight(
          Icons.shield_outlined,
          season.name,
          tr(
            'Nivel $sl · ${ranks[rankIndex(sl)]} · ${season.remaining(now)}',
            'Level $sl · ${ranks[rankIndex(sl)]} · ${season.remaining(now)}',
          ),
          () => go(3),
        ),
        'Récord personal': insight(
          Icons.emoji_events_outlined,
          tr('Mejor día', 'Best day'),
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
          headerSwipeOnly: swipeEnabled,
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
              child: Heading(
                Text(
                  pretty(selected) + ', ' + selected.year.toString(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: () => go(1, now),
              child: Text(tr('Hoy', 'Today')),
            ),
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
        else if (!local && !portableAuth)
          GoogleAgenda(day: selected),
        const SizedBox(height: 8),
        QuestEntrance(key: ValueKey(dayKey(selected)), child: quests(selected)),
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
        throw StateError(tr('Perfil no disponible', 'Profile not available'));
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
        tr(
          'La nota cambió en otro dispositivo. Se ha conservado una copia.',
          'The note changed on another device. A copy has been kept.',
        ),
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
    template: (memo) {
      change(() => g.notes.add(memo.encode()));
      editNote(g.notes.length - 1, NoteKind.text);
    },
    update: (i, m) => change(() => g.notes[i] = m.encode()),
    remove: (i) {
      final removed = g.notes[i];
      change(() => g.notes.removeAt(i));
      final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
      final bar = messenger.showSnackBar(
        SnackBar(
          content: Text(tr('Nota eliminada.', 'Note deleted.')),
          action: SnackBarAction(
            label: tr('Deshacer', 'Undo'),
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
    child: Heading(
      Text(
        s,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
      ),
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
            QuestEntrance(
              pop: true,
              key: ValueKey(sl),
              child: Crest(
                rank: rankIndex(sl),
                season: season.id,
                year: season.year,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              ranks[rankIndex(sl)] + tr(' · Pase $sl', ' · Pass $sl'),
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            Text(
              tr(
                '$seasonXp XP de temporada · Nivel total $level',
                '$seasonXp season XP · Total level $level',
              ),
            ),
            Text(
              season.remaining(now),
              style: TextStyle(
                color: context.lq.mint,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
            Text(
              tr('Hasta ${dayKey(season.end)}', 'Until ${dayKey(season.end)}'),
            ),
            const SizedBox(height: 12),

            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: pass.fraction),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 650),
              curve: Curves.easeOutCubic,
              builder: (c, x, _) => ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: x,
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              tr(
                '${pass.earned} de ${pass.needed} XP · Faltan ${pass.left} XP',
                '${pass.earned} of ${pass.needed} XP · ${pass.left} XP to go',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              tr(
                'Reclama cada insignia al alcanzar su nivel.',
                'Claim each badge when you reach its level.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.lq.subtle),
            ),
          ],
        ),
      ),
      heading(tr('Rangos del pase', 'Pass ranks')),
      for (var i = 0; i < ranks.length; i++) rankTile(i),
    ],
  );

  Widget rankTile(int i) {
    final active = rankIndex(sl) == i, achieved = sl >= thresholds[i];
    final key = [season.id, '$i', season.year].join('|');
    final claimed = g.claimed.contains(key), ready = achieved;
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
              Pulse(
                value: claimed,
                burst: claimed,
                child: Crest(
                  rank: i,
                  season: season.id,
                  year: season.year,
                  size: 66,
                ),
              ),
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
                      tr('Nivel ', 'Level ') +
                          thresholds[i].toString() +
                          (active ? tr(' · Actual', ' · Current') : ''),
                      style: TextStyle(color: context.lq.subtle),
                    ),
                    if (!claimed && ready)
                      TextButton(
                        onPressed: () {
                          change(() => g.claimed.add(key));
                          playSound(widget.prefs, 'trophy');
                        },
                        child: Text(tr('Reclamar', 'Claim')),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (claimed)
                QuestEntrance(
                  pop: true,
                  child: Icon(
                    Icons.check_circle_outline,
                    color: context.lq.mint,
                    semanticLabel: tr('Reclamado', 'Claimed'),
                  ),
                )
              else if (!achieved)
                Icon(
                  Icons.lock_outline,
                  size: 19,
                  color: context.lq.subtle,
                  semanticLabel: tr('Bloqueado', 'Locked'),
                )
              else if (active)
                Icon(
                  Icons.flag_rounded,
                  color: context.lq.lilac,
                  semanticLabel: tr('Rango actual', 'Current rank'),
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
      message(
        tr(
          'Copia en el portapapeles. Guárdala en un archivo privado.',
          'Copy on the clipboard. Save it in a private file.',
        ),
      );
    } catch (_) {
      message(
        tr(
          'El dispositivo no permite copiar los datos.',
          'The device does not allow copying the data.',
        ),
      );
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
            tr('Restaurar copia', 'Restore copy'),
            tr(
              'Se reemplazarán tus tareas, notas y progreso por los de la copia (${fresh.quests.length} tareas y ${fresh.notes.length} notas). Tendrás que volver a conectar tus calendarios. Las citas de Google se conservan.',
              'Your tasks, notes and progress will be replaced with those in the copy (${fresh.quests.length} tasks and ${fresh.notes.length} notes). You will have to connect your calendars again. Google appointments are kept.',
            ),
            tr('Restaurar', 'Restore'),
          ) ||
          !mounted)
        return;
      await replaceLocal(fresh);
      message(tr('Copia restaurada.', 'Copy restored.'));
    } catch (_) {
      message(
        tr(
          'No se pudo restaurar. Comprueba el contenido copiado.',
          'Could not restore. Check the copied content.',
        ),
      );
    }
  }

  /// Cambia el perfil local entero por el de una copia.
  Future<void> replaceLocal(Game fresh) async {
    // Never publish changes from a restored profile under an old calendar link.
    final binding = 'google-device-v1-$space';
    if (widget.prefs.containsKey(binding)) await widget.prefs.remove(binding);
    for (final k in widget.prefs.getKeys().where(
      (k) => k.startsWith('[${jsonEncode(binding)},'),
    )) {
      await widget.prefs.remove(k);
    }
    await cache.write(fresh, 0, false);
    if (!mounted) return;
    setState(() {
      damaged = false;
      g = fresh;
      revision = 0;
      dirty = false;
      storageError = false;
    });
    timer ??= Timer.periodic(const Duration(minutes: 1), (_) => resume());
    refreshReminders();
  }

  bool zipping = false;

  Future<void> fullBackup() async {
    if (zipping) return;
    zipping = true;
    try {
      final saved = await saveFullBackup(g, DateTime.now());
      if (saved != null) message(savedMessage(saved));
    } catch (e) {
      message(backupError(e));
    } finally {
      zipping = false;
    }
  }

  Future<void> restoreFull() async {
    if (zipping || importing || syncing) return;
    zipping = true;
    try {
      final copy = await openFullBackup();
      if (copy == null) return;
      try {
        await applyBackup(copy);
      } finally {
        await discardBackup();
      }
    } catch (e) {
      message(
        e is FormatException || e is PlatformException
            ? backupError(e)
            : apiErrorMessage(e),
      );
    } finally {
      zipping = false;
    }
  }

  /// Sin cuenta se restaura todo. Con cuenta, las tareas ya vienen del
  /// servidor: solo si está vacía se importan; si no, se recuperan las fotos
  /// y los audios de las notas.
  Future<void> applyBackup(Game copy) async {
    if (!mounted) return;
    final media = noteMedia(copy);
    final empty = !local && canImportState(revision, g, dirty: dirty);
    if (local || empty) {
      final what = tr(
        '${copy.quests.length} tareas, ${copy.notes.length} notas y ${media.length} fotos o audios',
        '${copy.quests.length} tasks, ${copy.notes.length} notes and ${media.length} photos or audio files',
      );
      if (!await confirm(
            tr('Restaurar copia', 'Restore copy'),
            local
                ? tr(
                    'Se reemplazarán tus tareas, notas y progreso por los de la copia: $what. Tendrás que volver a conectar tus calendarios. Las citas de Google se conservan.',
                    'Your tasks, notes and progress will be replaced with those in the copy: $what. You will have to connect your calendars again. Google appointments are kept.',
                  )
                : tr(
                    'Esta cuenta está vacía. Se enviará a tu servidor lo que hay en la copia: $what. Las fotos y los audios se quedan en este móvil.',
                    'This account is empty. What is in the copy will be sent to your server: $what. Photos and audio stay on this phone.',
                  ),
            tr('Restaurar', 'Restore'),
          ) ||
          !mounted) {
        return;
      }
      final found = await adoptBackupMedia(media);
      if (local) {
        await replaceLocal(copy);
        message(
          '${tr('Copia restaurada.', 'Copy restored.')} ${recoveredMessage(found)}',
        );
      } else {
        await sendImport(copy, message);
      }
      return;
    }
    final mine = noteMedia(g);
    if (mine.isEmpty) {
      message(
        tr(
          'Tus notas no tienen fotos ni audios que recuperar. Lo demás ya está en tu cuenta.',
          'Your notes have no photos or audio to recover. Everything else is already in your account.',
        ),
      );
      return;
    }
    final found = await adoptBackupMedia(mine);
    if (!mounted) return;
    setState(() {});
    message(recoveredMessage(found));
  }

  Widget showcaseEditor() =>
      ShowcasePage(read: () => g, change: (edit) => change(() => edit(g)));

  int profileVersion = 0;
  Color get frameColor => profileRing(context, g);
  Widget profile() {
    final who = person(local, widget.prefs);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProfileSummary(
          key: ValueKey(profileVersion),
          editPhoto: true,
          name: who.name,
          bio: storedBio(widget.prefs, uid: local ? null : widget.uid),
          handle: who.handle,
          localStore: local ? widget.prefs : null,
          career: career,
          frame: frameColor,
          streak: g.streak(now),
          completed: g.completions.length,
          lit: g.completeDay(now),
        ),
        const SizedBox(height: 10),
        if (!local || androidPhone) ...[
          FriendsEntry(
            key: ValueKey('friends-$profileVersion'),
            prefs: widget.prefs,
            local: local,
            onOpen: openFriends,
          ),
          const SizedBox(height: 10),
        ],
        ProfileShowcase(
          game: g,
          now: now,
          onPass: () => go(3),
          onAll: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => AchievementsPage(game: g, now: now),
            ),
          ),
          onEdit: () async {
            await Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => showcaseEditor()));
          },
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => shareProgress(context),
          icon: const Icon(Icons.ios_share_rounded),
          label: Text(tr('Compartir progreso', 'Share progress')),
        ),
        const SizedBox(height: 10),
        if (!local) const ProfileArchives(),
      ],
    );
  }

  Widget gear() => IconButton.filledTonal(
    tooltip: tr('Ajustes', 'Settings'),
    onPressed: openSettings,
    icon: const Icon(Icons.settings_outlined),
  );
  String get googleTitle => googleLinked(local, widget.prefs)
      ? (local
            ? tr('Cuenta de Google', 'Google account')
            : tr('Google vinculado', 'Google linked'))
      : tr('Vincular con Google', 'Link with Google');
  String get googleHint => local
      ? (widget.prefs.getString(localGoogleKey) ??
            tr('Cuenta preferida de Agenda', 'Preferred Calendar account'))
      : tr('Acceso a tu perfil en línea', 'Access to your online profile');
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
          frameColor: frameColor,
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

  Future<void> closeSession({bool forOnline = false}) async {
    if (loggingOut) return;
    if (!await confirm(
          forOnline
              ? tr('¿Abrir el acceso en línea?', 'Open online access?')
              : tr('¿Cerrar sesión?', 'Sign out?'),
          forOnline
              ? tr(
                  'Tus datos locales se quedan en este dispositivo. Para llevarlos a una cuenta nueva, usa Copiar datos y luego Importar copia local en Tus datos.',
                  'Your local data stays on this device. To move it to a new account, use Copy data and then Import local copy in Your data.',
                )
              : local
              ? tr(
                  'Los datos se quedan en este teléfono. Si quieres protegerlos al volver a entrar, configura antes una contraseña de apertura.',
                  'The data stays on this phone. If you want to protect it when you come back, set an app password first.',
                )
              : tr(
                  'Dejarás de recibir avisos de esta cuenta en el dispositivo.',
                  'You will stop receiving reminders from this account on the device.',
                ),
          forOnline
              ? tr('Continuar', 'Continue')
              : tr('Cerrar sesión', 'Sign out'),
        ) ||
        !mounted)
      return;
    await cache.queue;
    if (!mounted) return;
    if (!local && dirty && !syncing) await sync();
    if (!mounted) return;
    if ((!local && (syncing || importing)) || storageError) {
      message(
        tr(
          'Espera a que se guarden tus cambios antes de salir.',
          'Wait for your changes to be saved before leaving.',
        ),
      );
      return;
    }
    if (!local &&
        dirty &&
        !await confirm(
          tr('Cambios sin enviar', 'Unsent changes'),
          tr(
            'Los cambios seguirán en este dispositivo. Para sincronizarlos tendrás que volver a iniciar sesión con esta misma cuenta antes de borrar la aplicación.',
            'The changes will stay on this device. To sync them you will have to sign in again with this same account before deleting the app.',
          ),
          tr('Salir de todas formas', 'Leave anyway'),
        ))
      return;
    if (!mounted || syncing || importing) return;
    loggingOut = true;
    try {
      await notices.timeout(const Duration(seconds: 20));
      if (widget.prefs.getBool('reminders-$space') ?? false) {
        await Reminders.refresh(g, enabled: false);
        await Reminders.comeback(g, enabled: false);
      }
      try {
        await QuestWidget.clear();
      } on MissingPluginException {}
      if (local && !await widget.prefs.setBool(localOutKey, true))
        throw StateError('storage');
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      if (local) {
        if (forOnline) {
          await widget.onOnline?.call();
        } else {
          widget.onExit?.call();
        }
      } else {
        await stopFriendNotices(widget.prefs, widget.uid);
        await LifeSession.signOut();
        if (androidPhone) {
          try {
            await googleClient().signOut();
          } catch (_) {}
        }
      }
    } catch (_) {
      loggingOut = false;
      message(
        tr(
          'No se pudo cerrar la sesión. Inténtalo otra vez.',
          'Could not sign out. Try again.',
        ),
      );
      await refreshReminders();
    }
  }

  /// Borra la cuenta en el servidor y en Firebase. Lo de este dispositivo se
  /// limpia después, cuando ya no hay nada que pueda volver a subirse.
  Future<bool> eraseOnline(LifeUser user, String? password) async {
    if (!await user.confirmIdentity(password: password)) return false;
    if (LifeSession.current?.uid != widget.uid) {
      throw StateError(
        tr('La cuenta ha cambiado.', 'The account has changed.'),
      );
    }
    // Que ninguna sincronización en marcha vuelva a escribir los datos.
    loggingOut = true;
    soon?.cancel();
    try {
      await cache.queue;
      await _syncInFlight;
      final result = await api(
        '/account',
        method: 'DELETE',
        expectedUser: widget.uid,
      );
      if (result is! Map || result['auth_deleted'] != true) {
        try {
          await user.deleteSignIn();
        } catch (_) {
          throw StateError(signInLeft);
        }
      }
    } catch (_) {
      loggingOut = false;
      rethrow;
    }
    return true;
  }

  Future<void> deleteAccount(BuildContext ctx) async {
    final user = LifeSession.current;
    if (local || loggingOut || importing || user?.uid != widget.uid) return;
    final gone = await askDeleteAccount(
      ctx,
      email: user!.email,
      password: portableAuth || user.providers.contains('password'),
      google: !portableAuth && user.providers.contains('google.com'),
      erase: (password) => eraseOnline(user, password),
    );
    if (!gone || !mounted) return;
    final prefs = widget.prefs, uid = widget.uid;
    try {
      await notices.timeout(const Duration(seconds: 20));
      await Reminders.refresh(g, enabled: false);
      await Reminders.comeback(g, enabled: false);
    } catch (_) {}
    try {
      await QuestWidget.clear();
    } catch (_) {}
    await silenceFriendNotices();
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    try {
      await LifeSession.signOut();
      if (androidPhone) await googleClient().signOut();
    } catch (_) {}
    await forgetAccount(prefs, uid);
    appMessenger.currentState?.showSnackBar(
      SnackBar(
        content: Text(
          tr('Tu cuenta se ha eliminado.', 'Your account was deleted.'),
        ),
      ),
    );
  }

  Future<void> importLocal(BuildContext ctx) async {
    if (importing ||
        syncing ||
        local ||
        !canImportState(revision, g, dirty: dirty))
      return;
    importing = true;
    void report(String text) {
      if (ctx.mounted)
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(text)));
    }

    try {
      final copy = prepareImport(
        (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '',
      );
      if (!mounted || !ctx.mounted) return;
      if (!await confirm(
            tr('¿Importar en esta cuenta?', 'Import into this account?'),
            tr(
              'Enviarás a tu servidor ${copy.quests.length} tareas, ${copy.completions.length} registros y ${copy.notes.length} notas. La copia de origen se conserva. Los adjuntos, la foto, las citas y los amigos locales se quedan en el otro perfil.',
              'You will send your server ${copy.quests.length} tasks, ${copy.completions.length} records and ${copy.notes.length} notes. The source copy is kept. Attachments, photo, appointments and local friends stay in the other profile.',
            ),
            tr('Importar', 'Import'),
          ) ||
          !mounted ||
          !ctx.mounted)
        return;
      await sendImport(copy, report);
    } on FormatException {
      report(
        tr(
          'Copia los datos desde la otra instalación y comprueba que la copia sea válida y no supere 2 MB.',
          'Copy the data from the other installation and check that the copy is valid and no larger than 2 MB.',
        ),
      );
    } catch (e) {
      report(apiErrorMessage(e));
    } finally {
      importing = false;
    }
  }

  /// Sube una copia a una cuenta que todavía no tiene nada.
  Future<void> sendImport(Game copy, void Function(String) report) async {
    final server = decodeState(
      await api('/state', expectedUser: widget.uid),
      previous: 0,
    );
    if (server.revision != 0 ||
        server.game != null ||
        !canImportState(revision, g, dirty: dirty)) {
      report(
        tr(
          'Ya hay progreso en esta cuenta. Se conserva sin cambios.',
          'This account already has progress. It is kept unchanged.',
        ),
      );
      return;
    }
    final result = decodeState(
      await api(
        '/state',
        method: 'PUT',
        body: {
          'revision': 0,
          'state': jsonDecode(copy.encode()),
          'only_empty': true,
        },
        expectedUser: widget.uid,
      ),
      previous: 0,
      wrote: true,
    );
    if (!mounted) return;
    setState(() {
      g = result.game!;
      edits++;
      revision = result.revision;
      dirty = false;
      syncStatus = tr('Sincronizado', 'Synced');
      storageError = false;
    });
    await persist();
    await refreshReminders();
    report(tr('Copia importada y sincronizada.', 'Copy imported and synced.'));
  }

  Widget fullBackupPanel(BuildContext ctx, VoidCallback reload) => Panel(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading(
          Text(
            tr('Copia completa', 'Complete backup'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          tr(
            'Un archivo ZIP con tus tareas, progreso, notas, fotos y audios, para pasarlo a otro móvil o recuperarlo al reinstalar. No va cifrado: guárdalo en un sitio privado.',
            'A ZIP file with your tasks, progress, notes, photos and audio, to move them to another phone or recover them after reinstalling. It is not encrypted: keep it somewhere private.',
          ),
        ),
        const SizedBox(height: 16),
        if (!damaged)
          OutlinedButton.icon(
            onPressed: fullBackup,
            icon: const Icon(Icons.folder_zip_outlined),
            label: Text(tr('Guardar copia completa', 'Save complete backup')),
          ),
        TextButton.icon(
          onPressed: () async {
            await restoreFull();
            if (ctx.mounted) reload();
          },
          icon: const Icon(Icons.settings_backup_restore),
          label: Text(tr('Restaurar desde un ZIP', 'Restore from a ZIP')),
        ),
      ],
    ),
  );

  Widget exportButton(BuildContext ctx) => TextButton.icon(
    onPressed: () => Navigator.of(
      ctx,
    ).push(MaterialPageRoute<void>(builder: (_) => ExportPage(read: () => g))),
    icon: const Icon(Icons.table_view_outlined),
    label: Text(tr('Exportar a Excel o JSON', 'Export to Excel or JSON')),
  );

  Widget dataPage() => StatefulBuilder(
    builder: (ctx, rebuild) => SettingsBody(tr('Tus datos', 'Your data'), [
      if (local)
        Panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(
                Text(
                  tr('Copia de seguridad', 'Backup'),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                tr(
                  'La copia de texto incluye tareas, progreso, textos, listas y dibujos, pero no las fotos ni los audios. El perfil, las tarjetas de amigos y los eventos locales se quedan en este móvil.',
                  'The text copy includes tasks, progress, texts, lists and drawings, but not photos or audio. The profile, friend cards and local events stay on this phone.',
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: backup,
                icon: const Icon(Icons.copy_rounded),
                label: Text(tr('Copiar datos', 'Copy data')),
              ),
              TextButton(
                onPressed: () async {
                  await restore();
                  if (ctx.mounted) rebuild(() {});
                },
                child: Text(
                  tr(
                    'Restaurar desde el portapapeles',
                    'Restore from the clipboard',
                  ),
                ),
              ),
              if (!damaged) exportButton(ctx),
            ],
          ),
        )
      else ...[
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(syncStatus, style: Theme.of(ctx).textTheme.titleMedium),
              if (portableAuth && !LifeSession.desktop.persistent)
                Text(
                  tr(
                    'El almacén seguro del sistema no está disponible. Tu sesión se cerrará al salir de la aplicación.',
                    'The system\'s secure storage is not available. Your session will close when you leave the app.',
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                tr(
                  '${g.quests.length} tareas · ${g.completions.length} registros · ${g.notes.length} notas',
                  '${g.quests.length} tasks · ${g.completions.length} records · ${g.notes.length} notes',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  'Tus tareas, días completados, subtareas, progreso y notas se guardan en el servidor de LifeQuest. Las fotos y los audios de las notas solo están en el dispositivo donde se crearon; la copia completa sirve para llevarlos a otro.',
                  'Your tasks, completed days, subtasks, progress and notes are saved on the LifeQuest server. Photos and audio in notes are only on the device where they were made; the complete backup moves them to another one.',
                ),
              ),
            ],
          ),
        ),
        FilledButton(
          onPressed: () async {
            await sync();
            if (ctx.mounted) rebuild(() {});
          },
          child: Text(tr('Sincronizar ahora', 'Sync now')),
        ),
        OutlinedButton.icon(
          onPressed: backup,
          icon: const Icon(Icons.copy_rounded),
          label: Text(tr('Copiar datos', 'Copy data')),
        ),
        if (!damaged) exportButton(ctx),
        if (canImportState(revision, g, dirty: dirty)) ...[
          const SizedBox(height: 14),
          Text(
            tr(
              '¿Vienes de la edición local? Copia tus datos en la otra aplicación y vuelve aquí. Solo se puede importar en una cuenta nueva.',
              'Coming from the local edition? Copy your data in the other app and come back here. It can only be imported into a new account.',
            ),
          ),
          TextButton.icon(
            icon: const Icon(Icons.move_to_inbox_outlined),
            label: Text(tr('Importar copia local', 'Import local copy')),
            onPressed: () async {
              await importLocal(ctx);
              if (ctx.mounted) rebuild(() {});
            },
          ),
        ],
      ],
      if (androidPhone) fullBackupPanel(ctx, () => rebuild(() {})),
    ]),
  );
  Future<void> manual(BuildContext ctx, VoidCallback reload) async {
    final nav = Navigator.of(ctx);
    final target = await nav.push<String>(
      MaterialPageRoute(
        builder: (_) => UserManual(
          available: (name) => switch (name) {
            'ia' => assistantAvailable,
            'avisos' => Reminders.supported,
            'widgets' || 'evento' || 'agenda' => androidPhone,
            'amigos' => androidPhone || !local,
            _ => true,
          },
        ),
      ),
    );
    if (target == null || !mounted || !ctx.mounted) return;
    switch (target) {
      case 'cuenta':
        await editProfile(ctx);
      case 'ajustes':
        break;
      case 'compartir':
        await shareProgress(ctx);
      case 'interfaz' || 'accesibilidad' || 'avisos' || 'widgets' || 'datos':
        await nav.push<void>(
          MaterialPageRoute(
            builder: (_) => switch (target) {
              'interfaz' => LookPage(
                widget.prefs,
                (m) => widget.onTheme?.call(m),
                () {
                  widget.onLook?.call();
                  refreshReminders();
                },
              ),
              'accesibilidad' => AccessibilityPage(
                widget.prefs,
                () => widget.onLook?.call(),
              ),
              'avisos' => AlertsPage(
                widget.prefs,
                space,
                local,
                refreshReminders,
              ),
              'widgets' => WidgetsPage(
                widget.prefs,
                space,
                refreshReminders,
                game: g,
              ),
              _ => dataPage(),
            },
          ),
        );
      default:
        nav.popUntil((r) => r.isFirst);
        go(switch (target) {
          'agenda' || 'evento' => 1,
          'notas' => 2,
          'perfil' => 3,
          'amigos' => 5,
          _ => 0,
        });
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        switch (target) {
          case 'tarea' || 'habito':
            await create(null, target == 'habito');
          case 'evento':
            await _calendarKey.currentState?.newEvent();
          case 'agenda':
            final c = _calendarKey.currentContext;
            if (c != null && c.mounted) await Scrollable.ensureVisible(c);
            if (mounted && _calendarKey.currentState?.busy == false)
              await _calendarKey.currentState?.connect();
          case 'amigos':
            await openFriends(add: true);
          case 'ia':
            await openAi();
        }
        return;
    }
    if (ctx.mounted) reload();
  }

  Future<void> openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OptionsPage(
          help: manual,
          options: (ctx, reload) {
            Future<void> push(Widget page) async {
              await Navigator.of(
                ctx,
              ).push(MaterialPageRoute(builder: (_) => page));
              if (ctx.mounted) reload();
            }

            return [
              if (local && widget.onOnline != null)
                OptionRow(
                  tr('Tu cuenta', 'Your account'),
                  Icons.cloud_outlined,
                  tr('Iniciar sesión o registrarme', 'Sign in or sign up'),
                  tr(
                    'Accede a tus tareas desde otros dispositivos',
                    'Access your tasks from other devices',
                  ),
                  tr(
                    'firebase cuenta online Google',
                    'firebase account online Google',
                  ),
                  () => closeSession(forOnline: true),
                ),
              OptionRow(
                tr('Tu cuenta', 'Your account'),
                Icons.badge_outlined,
                tr('Editar perfil', 'Edit profile'),
                tr(
                  'Foto, nombre, usuario, biografía y correo',
                  'Photo, name, username, bio and email',
                ),
                tr(
                  'avatar datos personales bio biografia presentación',
                  'avatar personal data bio biography introduction',
                ),
                () async {
                  await editProfile(ctx);
                  if (ctx.mounted) reload();
                },
              ),
              if (!local)
                OptionRow(
                  tr('Tu cuenta', 'Your account'),
                  Icons.lock_person_outlined,
                  tr('Privacidad de la cuenta', 'Account privacy'),
                  tr('Cuenta pública o privada', 'Public or private account'),
                  tr(
                    'privacidad publico privado quien ve mi perfil',
                    'privacy public private who sees my profile',
                  ),
                  () => push(const PrivacyPage()),
                ),
              if (!local || androidPhone) ...[
                OptionRow(
                  tr('Tu cuenta', 'Your account'),
                  Icons.lock_outline,
                  tr('Cambiar contraseña', 'Change password'),
                  local
                      ? tr(
                          'Protege la apertura de LifeQuest',
                          'Protects opening LifeQuest',
                        )
                      : tr('Seguridad de la cuenta', 'Account security'),
                  tr('acceso bloqueo clave', 'access lock password'),
                  () => openPassword(ctx, local),
                ),
                if (!local)
                  OptionRow(
                    tr('Tu cuenta', 'Your account'),
                    Icons.devices_rounded,
                    tr(
                      'Acceso en otros dispositivos',
                      'Access on other devices',
                    ),
                    tr(
                      'Usar la misma cuenta en móvil, tablet, ordenador y web',
                      'Use the same account on phone, tablet, computer and web',
                    ),
                    tr(
                      'google contraseña sincronización windows linux apple',
                      'google password sync windows linux apple',
                    ),
                    () async {
                      await push(const DeviceAccess());
                      if (mounted) setState(() {});
                    },
                  ),
                if (!portableAuth)
                  OptionRow(
                    tr('Tu cuenta', 'Your account'),
                    Icons.link_rounded,
                    googleTitle,
                    googleHint,
                    tr(
                      'google calendar vincular conexión',
                      'google calendar link connection',
                    ),
                    () async {
                      await connectGoogle(ctx);
                      if (ctx.mounted) reload();
                    },
                  ),
              ],
              OptionRow(
                tr('Personalización', 'Personalisation'),
                Icons.translate_rounded,
                tr('Idioma', 'Language'),
                english ? 'English' : 'Español',
                'idioma lengua inglés español language english spanish',
                () => push(const LanguagePage()),
              ),
              OptionRow(
                tr('Personalización', 'Personalisation'),
                Icons.accessibility_new_rounded,
                tr('Accesibilidad', 'Accessibility'),
                tr(
                  'Lectura, contraste, movimiento y gestos',
                  'Reading, contrast, motion and gestures',
                ),
                tr(
                  'tamaño letra grande negrita accesible voz lector pantalla talkback voiceover teclado deslizar pestañas navegación',
                  'size font large bold accessible voice screen reader talkback voiceover keyboard swipe tabs navigation language english spanish',
                ),
                () => push(
                  AccessibilityPage(widget.prefs, () => widget.onLook?.call()),
                ),
              ),
              OptionRow(
                tr('Personalización', 'Personalisation'),
                Icons.palette_outlined,
                tr('Interfaz', 'Interface'),
                tr(
                  'Tema, colores, cristal e inicio',
                  'Theme, colors, glass and start page',
                ),
                tr(
                  'claro oscuro apariencia navegación tamaño compacto transparente glass',
                  'light dark appearance navigation size compact transparent glass',
                ),
                () => push(
                  LookPage(widget.prefs, (m) => widget.onTheme?.call(m), () {
                    widget.onLook?.call();
                    refreshReminders();
                  }),
                ),
              ),
              OptionRow(
                tr('Personalización', 'Personalisation'),
                Icons.emoji_events_outlined,
                tr(
                  'Pases y logros del perfil',
                  'Profile passes and achievements',
                ),
                tr(
                  'Elige cuáles se ven y en qué orden',
                  'Choose which are shown and in what order',
                ),
                tr(
                  'logros insignias pase temporada perfil vitrina orden',
                  'achievements badges pass season profile showcase order',
                ),
                () => push(showcaseEditor()),
              ),
              OptionRow(
                tr('Personalización', 'Personalisation'),
                Icons.palette_outlined,
                tr('Marco de la foto', 'Photo frame'),
                tr(
                  'Elige un color o deja la foto sin marco',
                  'Choose a color or leave the photo without a frame',
                ),
                tr(
                  'perfil avatar borde transparente color',
                  'profile avatar border transparent color',
                ),
                () => push(
                  StatefulBuilder(
                    builder: (c, redraw) =>
                        SettingsBody(tr('Marco de la foto', 'Photo frame'), [
                          Panel(
                            Cosmetics(
                              game: g,
                              store: local ? widget.prefs : null,
                              select: (v) {
                                change(() {
                                  g.frame = 'default';
                                  g.avatarRing = v;
                                });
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
                  tr('Personalización', 'Personalisation'),
                  Icons.notifications_none_rounded,
                  tr('Notificaciones', 'Notifications'),
                  tr(
                    'Recordatorios de tareas y revisión diaria',
                    'Task reminders and daily review',
                  ),
                  tr(
                    'permisos alarmas sonido hora exacta',
                    'permissions alarms sound exact time',
                  ),
                  () => push(
                    AlertsPage(widget.prefs, space, local, refreshReminders),
                  ),
                ),
              if (androidPhone)
                OptionRow(
                  tr('Personalización', 'Personalisation'),
                  Icons.music_note_outlined,
                  tr('Sonidos', 'Sounds'),
                  tr(
                    'Al completar tareas, rachas y logros',
                    'When completing tasks, streaks and achievements',
                  ),
                  tr(
                    'audio volumen silencio efectos recompensa',
                    'audio volume silence effects reward',
                  ),
                  () => push(SoundsPage(widget.prefs)),
                ),
              if (androidPhone)
                OptionRow(
                  tr('Personalización', 'Personalisation'),
                  Icons.widgets_outlined,
                  'Widgets',
                  tr(
                    'Racha, pase, pendientes, notas y resumen',
                    'Streak, pass, pending, notes and summary',
                  ),
                  tr(
                    'escritorio pantalla inicio privacidad',
                    'home screen desktop privacy',
                  ),
                  () => push(
                    WidgetsPage(widget.prefs, space, refreshReminders, game: g),
                  ),
                ),
              OptionRow(
                tr('Actividad y privacidad', 'Activity and privacy'),
                Icons.ios_share_rounded,
                tr('Compartir progreso', 'Share progress'),
                tr('Vista previa de tu imagen', 'Preview of your image'),
                tr(
                  'tarjeta nivel racha estadísticas',
                  'card level streak statistics',
                ),
                () => shareProgress(ctx),
              ),
              OptionRow(
                tr('Actividad y privacidad', 'Activity and privacy'),
                Icons.storage_rounded,
                tr('Tus datos', 'Your data'),
                local
                    ? tr(
                        'Copiar, restaurar y exportar',
                        'Copy, restore and export',
                      )
                    : tr('Sincronizar y exportar', 'Sync and export'),
                tr(
                  'seguridad copia exportar importar respaldo excel csv json',
                  'security copy export import backup excel csv json',
                ),
                () => push(dataPage()),
              ),
              if (androidPhone)
                OptionRow(
                  tr('Actividad y privacidad', 'Activity and privacy'),
                  Icons.admin_panel_settings_outlined,
                  tr('Permisos del dispositivo', 'Device permissions'),
                  tr(
                    'Cámara, calendario, audio y avisos',
                    'Camera, calendar, audio and reminders',
                  ),
                  tr(
                    'notificaciones micrófono galería',
                    'notifications microphone gallery',
                  ),
                  () async {
                    try {
                      await phone.invokeMethod('settings');
                    } catch (_) {
                      message(
                        tr(
                          'Abre los permisos en Ajustes de Android.',
                          'Open the permissions in Android Settings.',
                        ),
                      );
                    }
                  },
                ),
              if (androidPhone)
                OptionRow(
                  tr('Ayuda', 'Help'),
                  Icons.system_update_alt,
                  tr('Buscar actualizaciones', 'Check for updates'),
                  tr(
                    'Comprobar si hay una versión nueva',
                    'See whether there is a new version',
                  ),
                  tr('actualizar versión apk', 'update version apk'),
                  () => checkForUpdate(ctx, manual: true),
                ),
              OptionRow(
                tr('Ayuda', 'Help'),
                Icons.menu_book_outlined,
                tr('Manual de usuario', 'User manual'),
                tr(
                  'Guías con imágenes paso a paso',
                  'Step-by-step guides with images',
                ),
                tr('preguntas instrucciones', 'questions instructions'),
                () => manual(ctx, reload),
              ),
              OptionRow(
                tr('Ayuda', 'Help'),
                Icons.policy_outlined,
                tr('Política de privacidad', 'Privacy policy'),
                tr(
                  'Qué se guarda, quién lo ve y cómo borrarlo',
                  'What is stored, who sees it and how to delete it',
                ),
                tr('datos legal cuenta', 'data legal account'),
                () => openPrivacyPolicy(ctx),
              ),
              OptionRow(
                tr('Sesión', 'Session'),
                Icons.logout,
                tr('Cerrar sesión', 'Sign out'),
                local
                    ? tr('Perfil local', 'Local profile')
                    : tr('Cuenta en línea', 'Online account'),
                tr('salir desconectar', 'leave disconnect log out'),
                closeSession,
                alert: true,
              ),
              if (!local)
                OptionRow(
                  tr('Sesión', 'Session'),
                  Icons.person_off_outlined,
                  tr('Eliminar cuenta', 'Delete account'),
                  tr(
                    'Borra tu cuenta y sus datos para siempre',
                    'Deletes your account and its data for good',
                  ),
                  tr('borrar baja cerrar cuenta', 'remove close account'),
                  () => deleteAccount(ctx),
                  alert: true,
                ),
            ];
          },
        ),
      ),
    );
    if (mounted) setState(() => profileVersion++);
  }

  final pageFocus = FocusNode(
    debugLabel: tr('Pestañas de LifeQuest', 'LifeQuest tabs'),
    skipTraversal: true,
  );
  bool get swipeEnabled => widget.prefs.getBool('lq-swipe') ?? true;

  void step(int delta) {
    final active = tabs;
    final target = active.indexOf(tab) + delta;
    if (target >= 0 && target < active.length) go(active[target]);
  }

  KeyEventResult tabKeys(FocusNode _, KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    if (event is! KeyDownEvent ||
        !keys.isControlPressed ||
        keys.isAltPressed ||
        keys.isMetaPressed ||
        keys.isShiftPressed ||
        ModalRoute.of(context)?.isCurrent != true ||
        FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<EditableText>() !=
            null) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.pageUp &&
        key != LogicalKeyboardKey.pageDown) {
      return KeyEventResult.ignored;
    }
    step(key == LogicalKeyboardKey.pageUp ? -1 : 1);
    return KeyEventResult.handled;
  }

  void go(int i, [DateTime? day, bool back = false]) {
    rewards.currentState?.clear();
    if (i != tab) {
      travel = (i - tab).sign;
      if (pageFocus.context != null &&
          ModalRoute.of(context)?.isCurrent == true) {
        pageFocus.requestFocus();
      } else {
        FocusManager.instance.primaryFocus?.unfocus();
      }
    }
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
    4 => SocialPage(
      frameColor: frameColor,
      sync: sync,
      openChallenges: openChallenges,
      openFriends: openFriends,
    ),
    _ => profile(),
  };
  Widget assistant() => IconButton.filledTonal(
    tooltip: tr('Asistente de LifeQuest', 'LifeQuest assistant'),
    onPressed: openAi,
    icon: Icon(Icons.auto_awesome_outlined, color: context.lq.lilac),
  );
  Widget localLabel() => Padding(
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
                      child: Semantics(
                        container: true,
                        button: true,
                        selected: tab == i,
                        label: tr(
                          '${labels[i]}, pestaña ${tabs.indexOf(i) + 1} de ${tabs.length}',
                          '${labels[i]}, tab ${tabs.indexOf(i) + 1} of ${tabs.length}',
                        ),
                        child: Tooltip(
                          excludeFromSemantics: true,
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
                                    Pulse(
                                      value: tab == i,
                                      highlight: tab == i,
                                      child: Icon(
                                        icons[i],
                                        size: 21,
                                        color: tab == i
                                            ? context.lq.lilac
                                            : context.lq.subtle,
                                      ),
                                    ),
                                    if (wide) ...[
                                      const SizedBox(width: 22),
                                      Expanded(
                                        child: ExcludeSemantics(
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
                                      ),
                                    ],
                                  ],
                                ),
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
                            label: Text(tr('Asistente IA', 'AI assistant')),
                          )
                        : assistant(),
                  ],
                ],
              ),
            ),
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
                    local
                        ? tr('Perfil local', 'Local profile')
                        : tr('Mi perfil', 'My profile'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(tr('Nivel $level', 'Level $level')),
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
    if (loadingAccount && !damaged)
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (syncing) ...[
                    const LoadingCircle(),
                    const SizedBox(height: 20),
                    Text(
                      tr(
                        'Cargando tus tareas y tu progreso…',
                        'Loading your tasks and your progress…',
                      ),
                    ),
                  ] else ...[
                    Text(syncStatus, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: sync,
                      child: Text(tr('Reintentar', 'Retry')),
                    ),
                    TextButton(
                      onPressed: closeSession,
                      child: Text(tr('Cerrar sesión', 'Sign out')),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    if (damaged)
      return Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Panel(
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tr(
                      'No se ha podido abrir la copia local. Se conserva para recuperarla.',
                      'The local copy could not be opened. It is kept so it can be recovered.',
                    ),
                  ),
                  TextButton(
                    onPressed: backup,
                    child: Text(tr('Copiar datos', 'Copy data')),
                  ),
                  if (local)
                    TextButton(
                      onPressed: restore,
                      child: Text(tr('Restaurar copia', 'Restore copy')),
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
    final label = tab == 2
        ? tr('Nueva nota', 'New note')
        : tr('Nueva tarea', 'New task');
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
      child: Focus(
        focusNode: pageFocus,
        autofocus: true,
        includeSemantics: false,
        onKeyEvent: tabKeys,
        child: Scaffold(
          appBar: narrow
              ? AppBar(
                  title: const Brand(),
                  actions: [
                    if (local && tab != 5 && !short) localLabel(),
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
          body: RewardLayer(
            key: rewards,
            child: Aura(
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
                              content: Text(
                                tr(
                                  'No se pudo guardar. Conserva una copia antes de salir.',
                                  'Could not save. Keep a copy before leaving.',
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: backup,
                                  child: Text(tr('Copiar', 'Copy')),
                                ),
                                TextButton(
                                  onPressed: persist,
                                  child: Text(tr('Reintentar', 'Retry')),
                                ),
                              ],
                            ),
                          if (!local &&
                              dirty &&
                              !syncing &&
                              syncStatus !=
                                  tr(
                                    'Pendiente de sincronizar',
                                    'Waiting to sync',
                                  ))
                            MaterialBanner(
                              content: Text(syncStatus),
                              actions: [
                                TextButton(
                                  onPressed: sync,
                                  child: Text(tr('Reintentar', 'Retry')),
                                ),
                              ],
                            ),
                          Expanded(
                            child: SectionSwipe(
                              enabled: swipeEnabled,
                              index: entries.indexOf(tab),
                              count: entries.length,
                              onStep: step,
                              child: TabArrival(
                                key: ValueKey(tab),
                                direction: travel,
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
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Semantics(
                                                      header: true,
                                                      container: true,
                                                      liveRegion: true,
                                                      child: Text(
                                                        labels[tab],
                                                        style: TextStyle(
                                                          fontSize: landscape
                                                              ? 23
                                                              : narrow
                                                              ? 28
                                                              : 32,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          letterSpacing: -1,
                                                        ),
                                                      ),
                                                    ),
                                                    if (tab == 0)
                                                      Text(
                                                        pretty(now),
                                                        style: TextStyle(
                                                          color:
                                                              context.lq.subtle,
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
                                          content(),
                                          const SizedBox(height: 20),
                                        ],
                                      ),
                                    ),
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
                        icon: Pulse(
                          value: i == tab,
                          highlight: i == tab,
                          child: Icon(icons[i]),
                        ),
                        label: [
                          tr('Hoy', 'Today'),
                          tr('Agenda', 'Calendar'),
                          tr('Notas', 'Notes'),
                          tr('Pase', 'Pass'),
                          'Ranking',
                          tr('Perfil', 'Profile'),
                        ][i],
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
