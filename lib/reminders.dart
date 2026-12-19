import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'model.dart';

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
    await plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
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

  static Future<void> refresh(Game g, {required bool enabled}) async {
    await init();
    if (!ready) return;
    await plugin.cancelAll();
    if (!enabled) return;
    final now = tz.TZDateTime.now(tz.local);
    var id = 1;
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'lifequest_reminders',
        'Recordatorios',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
      macOS: DarwinNotificationDetails(),
    );
    for (var i = 0; i < 7; i++) {
      final d = DateTime(now.year, now.month, now.day + i);
      for (final q in g.due(d)) {
        if (g.done(q, d) || q.time.isEmpty || id >= 55) continue;
        final p = q.time.split(':');
        if (p.length != 2) continue;
        final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
        if (h == null || m == null) continue;
        final at = tz.TZDateTime(tz.local, d.year, d.month, d.day, h, m);
        if (at.isAfter(now)) {
          await plugin.zonedSchedule(
            id++,
            'LifeQuest',
            q.medication ? 'Tienes un registro personal pendiente.' : q.title,
            at,
            details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
        }
      }
      final evening = tz.TZDateTime(tz.local, d.year, d.month, d.day, 22, 30);
      if (evening.isAfter(now) && g.due(d).any((q) => !g.done(q, d))) {
        await plugin.zonedSchedule(
          100 + i,
          'Revisión diaria',
          'Consulta tus objetivos pendientes.',
          evening,
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
    }
  }
}
