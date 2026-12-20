import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'model.dart';
import 'phone.dart' show androidPhone, phone;
import 'package:flutter/services.dart' show PlatformException;

typedef Alert = ({tz.TZDateTime when, String title, String body});
List<Alert> reminderPlan(
  Game game,
  tz.TZDateTime now, {
  bool review = true,
  int limit = 60,
}) {
  final items = <Alert>[];
  if (game.quests.isEmpty) return items;
  for (var i = 0; i < 366 && items.length < limit; i++) {
    final day = DateTime(now.year, now.month, now.day + i);
    final open = game.due(day).where((q) => !game.done(q, day)).toList();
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
      if (at.isAfter(now))
        items.add((
          when: at,
          title: 'LifeQuest',
          body: q.medication
              ? 'Tienes un registro personal pendiente.'
              : q.title,
        ));
    }
    final evening = tz.TZDateTime(
      now.location,
      day.year,
      day.month,
      day.day,
      22,
      30,
    );
    if (review && open.isNotEmpty && evening.isAfter(now)) {
      items.add((
        when: evening,
        title: 'Revisión diaria',
        body: 'Consulta tus objetivos pendientes.',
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
    final initialized = await plugin.initialize(
      const InitializationSettings(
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
      ),
    );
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
  static const details = NotificationDetails(
    android: AndroidNotificationDetails(
      'lifequest_reminders',
      'Recordatorios',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
    macOS: DarwinNotificationDetails(),
  );
  static Future<void> testNow() async {
    await init();
    await plugin.show(
      95001,
      'LifeQuest · Prueba',
      'Tus notificaciones locales están listas.',
      details,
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
        ? reminderPlan(g, now, review: review)
        : <Alert>[];
    var exact = plan.isNotEmpty && await precise();
    for (final id in old.keys.where((id) => id > plan.length)) {
      await plugin.cancel(id);
    }
    for (final (index, item) in plan.indexed) {
      final id = index + 1;
      final previous = old[id];
      String payload() =>
          'lq:${item.when.millisecondsSinceEpoch}:$exact:${now.location.name}';
      if (previous?.payload == payload() &&
          previous?.title == item.title &&
          previous?.body == item.body)
        continue;
      Future<void> schedule() => plugin.zonedSchedule(
        id,
        item.title,
        item.body,
        item.when,
        details,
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
