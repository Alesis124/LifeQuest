import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'model.dart';
import 'phone.dart' show androidPhone, phone;
import 'quick_done.dart' show notificationAction;

import 'package:flutter/services.dart' show PlatformException;
import 'i18n.dart';

/// [done] es «día|tarea» cuando el aviso permite marcarla desde fuera.
typedef Alert = ({tz.TZDateTime when, String title, String body, String? done});

/// Número estable para que un aviso no cambie de texto cada vez que se
/// reprograma.
int _seed(String id, DateTime day) =>
    id.codeUnits.fold(day.day + day.month, (a, b) => a + b);

String? _doneFor(Game game, Quest q, DateTime day) =>
    !q.medication && game.checked(q, day) ? '${dayKey(day)}|${q.id}' : null;

/// Títulos que van rotando para que los avisos no suenen siempre igual.
String _taskTitle(Quest q, DateTime day) {
  final options = [
    tr('Es la hora', 'It\'s time'),
    tr('¡A por ello!', 'Go for it!'),
    tr('+${q.xp} XP te esperan', '+${q.xp} XP are waiting for you'),
    tr('Tu yo de mañana te lo agradecerá', 'Tomorrow\'s you will thank you'),
    tr('Un paso más en tu aventura', 'One more step in your adventure'),
    tr('Venga, que tú puedes', 'Come on, you can do it'),
    tr('Misión disponible', 'Quest available'),
  ];
  return options[_seed(q.id, day) % options.length];
}

/// Same criterion as Game.completeDay. An optional quest cannot put a
/// streak at risk, even if it is the only item left on the list.
Alert _eveningReview(
  List<Quest> left,
  int requiredCount,
  tz.TZDateTime when, {
  required bool showTitle,
  required int streak,
  required String? done,
}) {
  final q = left.first;
  final title = q.title.trim().replaceAll(RegExp(r'\s+'), ' ');
  final visible = showTitle && !q.medication && title.isNotEmpty;
  final short = title.runes.length > 64
      ? '${String.fromCharCodes(title.runes.take(63))}…'
      : title;
  final message = left.length == 1
      ? visible
            ? tr(
                'Te queda «$short» para completar la racha de hoy.',
                'You still have «$short» to complete today\'s streak.',
              )
            : tr(
                'Te queda una tarea para completar la racha de hoy.',
                'You have one task left to complete today\'s streak.',
              )
      : left.length == requiredCount
      ? tr(
          'Aún no has completado ninguna de las ${left.length} tareas que cuentan para tu racha.',
          'You have not completed any of the ${left.length} tasks that count for your streak yet.',
        )
      : tr(
          'Te faltan ${left.length} tareas para completar la racha de hoy.',
          'You have ${left.length} tasks left to complete today\'s streak.',
        );
  final options = left.length == 1
      ? [
          tr('¡Solo queda una!', 'Only one left!'),
          tr('El último empujón', 'The last push'),
          tr('Una más y lo tienes', 'One more and you\'ve got it'),
        ]
      : [
          tr('Tu racha de hoy', 'Your streak today'),
          tr('Aún estás a tiempo', 'You still have time'),
          tr('Que no se apague la llama', 'Don\'t let the flame go out'),
        ];
  return (
    when: when,
    title: streak >= 2
        ? tr(
            '🔥 Tu racha de $streak días está en juego',
            '🔥 Your $streak-day streak is at stake',
          )
        : options[_seed(q.id, when) % options.length],
    body: message,
    done: left.length == 1 ? done : null,
  );
}

List<Alert> reminderPlan(
  Game game,
  tz.TZDateTime now, {
  bool review = true,
  int reviewMinute = 22 * 60 + 30,
  bool showTitle = true,
  int limit = 60,
}) {
  final items = <Alert>[];
  if (game.quests.isEmpty) return items;
  final minute = reviewMinute >= 0 && reviewMinute < 1440 ? reviewMinute : 1350;
  for (var i = 0; i < 366 && items.length < limit; i++) {
    final day = DateTime(now.year, now.month, now.day + i);
    final due = game.due(day);
    final open = due.where((q) => !game.done(q, day)).toList();
    if (open.isEmpty) continue;
    final evening = tz.TZDateTime(
      now.location,
      day.year,
      day.month,
      day.day,
      minute ~/ 60,
      minute % 60,
    );
    final left = open.where((q) => q.required).toList();
    final notify = review && left.isNotEmpty && evening.isAfter(now);
    if (notify) {
      items.add(
        _eveningReview(
          left,
          due.where((q) => q.required).length,
          evening,
          showTitle: showTitle,
          // Solo se conoce la racha que hay en juego el propio día.
          streak: i == 0 ? game.streak(day) : 0,
          done: _doneFor(game, left.first, day),
        ),
      );
    }
    for (final q in open) {
      final time = q.time.split(':');
      if (time.length != 2) continue;
      final h = int.tryParse(time[0]), m = int.tryParse(time[1]);
      if (h == null || m == null || h < 0 || m < 0 || h > 23 || m > 59)
        continue;
      final at = tz.TZDateTime(
        now.location,
        day.year,
        day.month,
        day.day,
        h,
        m,
      );
      // Merge the two reminders only if the summary names this exact task.
      if (notify &&
          at == evening &&
          q.required &&
          left.length == 1 &&
          showTitle &&
          !q.medication &&
          q.title.trim().isNotEmpty)
        continue;
      if (at.isAfter(now))
        items.add((
          when: at,
          title: q.medication ? 'LifeQuest' : _taskTitle(q, day),
          body: q.medication
              ? tr(
                  'Tienes un registro personal pendiente.',
                  'You have a pending personal log.',
                )
              : q.title,
          done: _doneFor(game, q, day),
        ));
    }
  }
  items.sort((a, b) => a.when.compareTo(b.when));
  return items.take(limit).toList();
}

class Reminders {
  static final plugin = FlutterLocalNotificationsPlugin();
  static bool ready = false;
  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);
  static Future<void> init() async {
    if (!supported || ready) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Europe/Madrid'));
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('lifequest_icon_monochrome'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
      macOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    bool? initialized;
    try {
      initialized = await plugin.initialize(
        settings,
        onDidReceiveBackgroundNotificationResponse: notificationAction,
      );
    } catch (_) {
      // Sin el botón «Hecho», pero los avisos siguen funcionando.
      initialized = await plugin.initialize(settings);
    }
    if (initialized == false) throw StateError('notification initialization');
    ready = true;
  }

  static Future<bool> permission() async {
    await init();
    if (!ready) return false;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return await plugin
                .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin
                >()
                ?.requestNotificationsPermission() ??
            false;
      case TargetPlatform.iOS:
        return await plugin
                .resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin
                >()
                ?.requestPermissions(alert: true, badge: true, sound: true) ??
            false;
      case TargetPlatform.macOS:
        return await plugin
                .resolvePlatformSpecificImplementation<
                  MacOSFlutterLocalNotificationsPlugin
                >()
                ?.requestPermissions(alert: true, badge: true, sound: true) ??
            false;
      default:
        return false;
    }
  }

  static AndroidFlutterLocalNotificationsPlugin? get android => plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  static NotificationDetails get details => NotificationDetails(
    android: AndroidNotificationDetails(
      'lifequest_reminders',
      tr('Recordatorios', 'Reminders'),
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
    macOS: DarwinNotificationDetails(),
  );

  static const doneAction = 'done';
  static const comebackId = 200;

  /// Saca el día y la tarea de la carga de un aviso con botón.
  static ({String id, String day})? donePayload(String? payload) {
    final parts = payload?.split('|') ?? const <String>[];
    if (parts.length < 3) return null;
    return (day: parts[1], id: parts.sublist(2).join('|'));
  }

  static NotificationDetails detailsFor(Alert item) => item.done == null
      ? details
      : NotificationDetails(
          android: AndroidNotificationDetails(
            'lifequest_reminders',
            tr('Recordatorios', 'Reminders'),
            importance: Importance.high,
            priority: Priority.high,
            actions: [
              AndroidNotificationAction(doneAction, tr('Hecho ✓', 'Done ✓')),
            ],
          ),
          iOS: DarwinNotificationDetails(),
          macOS: DarwinNotificationDetails(),
        );

  /// Aviso para volver si pasan tres días sin abrir la app. Se mueve hacia
  /// delante cada vez que se abre.
  static Future<void> comeback(Game g, {required bool enabled}) async {
    if (!supported) return;
    await init();
    if (!ready) return;
    if (!enabled || g.quests.isEmpty || !await allowed()) {
      await plugin.cancel(comebackId);
      return;
    }
    final now = tz.TZDateTime.now(tz.local);
    await plugin.zonedSchedule(
      comebackId,
      tr('¿Seguimos la aventura?', 'Shall we continue the adventure?'),
      tr(
        'Hace unos días que no pasas. Entra y suma XP antes de que acabe el pase.',
        'You have not dropped by for a few days. Come in and add XP before the pass ends.',
      ),
      tz.TZDateTime(now.location, now.year, now.month, now.day + 3, 18),
      details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  static Future<bool> precise() async =>
      androidPhone && await android?.canScheduleExactNotifications() == true;
  static Future<bool> allowed() async =>
      !androidPhone || await android?.areNotificationsEnabled() == true;
  static Future<bool> silentChannel() async {
    if (!androidPhone) return false;
    final channels = await android?.getNotificationChannels();
    return channels?.any(
          (c) =>
              c.id == 'lifequest_reminders' && c.importance == Importance.none,
        ) ??
        false;
  }

  static Future<void> refresh(
    Game g, {
    required bool enabled,
    bool review = true,
    int reviewMinute = 1350,
    bool showTitle = true,
  }) async {
    if (!supported) return;
    await init();
    if (!ready) return;
    final pending = await plugin.pendingNotificationRequests();
    final old = {
      for (final p in pending)
        if ((p.id > 0 && p.id <= 60) || (p.id >= 100 && p.id < 107)) p.id: p,
    };
    if (enabled && androidPhone) {
      try {
        final zone = await phone.invokeMethod<String>('timeZone');
        if (zone != null) tz.setLocalLocation(tz.getLocation(zone));
      } catch (_) {}
    }
    final now = tz.TZDateTime.now(tz.local);
    final plan = enabled && await allowed()
        ? reminderPlan(
            g,
            now,
            review: review,
            reviewMinute: reviewMinute,
            showTitle: showTitle,
          )
        : <Alert>[];
    var exact = plan.isNotEmpty && await precise();
    for (final id in old.keys.where((id) => id > plan.length)) {
      await plugin.cancel(id);
    }
    for (final (index, item) in plan.indexed) {
      final id = index + 1;
      final previous = old[id];
      String payload() =>
          'lq:${item.when.millisecondsSinceEpoch}:$exact:${now.location.name}'
          '${item.done == null ? '' : '|${item.done}'}';
      if (previous?.payload == payload() &&
          previous?.title == item.title &&
          previous?.body == item.body)
        continue;
      Future<void> schedule() => plugin.zonedSchedule(
        id,
        item.title,
        item.body,
        item.when,
        detailsFor(item),
        payload: payload(),
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
      try {
        await schedule();
      } on PlatformException catch (e) {
        if (!exact || e.code != 'exact_alarms_not_permitted') rethrow;
        exact = false;
        await schedule();
      }
    }
  }
}
