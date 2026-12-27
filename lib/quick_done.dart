import 'dart:convert';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show NotificationResponse;
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cache.dart';
import 'i18n.dart';
import 'integrations.dart';
import 'language.dart';
import 'model.dart';
import 'reminders.dart';

// Tareas marcadas desde un widget o un aviso. Fuera de la app solo se apuntan:
// el estado del juego lo escribe únicamente la app al abrirse o volver, para que
// dos procesos no se pisen los datos.
const marksKey = 'lq_outbox';
const spaceKey = 'lq_space';

typedef Mark = ({String space, String id, String day});

List<Mark> readMarks(String? raw) {
  if (raw == null) return [];
  try {
    return [
      for (final m in jsonDecode(raw) as List)
        (
          space: m['space'] as String,
          id: m['id'] as String,
          day: m['day'] as String,
        ),
    ];
  } catch (_) {
    return [];
  }
}

String writeMarks(Iterable<Mark> marks) => jsonEncode([
  for (final m in marks) {'space': m.space, 'id': m.id, 'day': m.day},
]);

/// Completa en [game] lo apuntado. Lo que ya no se pueda completar se ignora.
/// Devuelve las marcas que han completado una tarea.
List<Mark> applyMarks(Game game, Iterable<Mark> marks, DateTime today) {
  final applied = <Mark>[];
  for (final m in marks) {
    final day = DateTime.tryParse(m.day);
    if (day == null || m.day.compareTo(dayKey(today)) > 0) continue;
    for (final q in game.quests.where((q) => q.id == m.id).take(1)) {
      if (game.done(q, day)) continue;
      game.toggle(q, day);
      if (game.done(q, day)) applied.add(m);
    }
  }
  return applied;
}

Future<void> _turn = Future.value();

/// Apunta una tarea como hecha y refresca widgets y avisos. Desde el widget,
/// tocarla otra vez antes de abrir la app la desmarca.
Future<void> quickDone(String id, String day, {bool undo = false}) => _turn =
    _turn.then((_) => _quickDone(id, day, undo)).catchError((Object _) {});

Future<void> _quickDone(String id, String day, bool undo) async {
  final space = await HomeWidget.getWidgetData<String>(spaceKey);
  if (space == null) return;
  final mark = (space: space, id: id, day: day);
  final marks = readMarks(await HomeWidget.getWidgetData<String>(marksKey));
  if (!marks.contains(mark)) {
    marks.add(mark);
  } else if (undo) {
    marks.remove(mark);
  }
  await HomeWidget.saveWidgetData<String>(marksKey, writeMarks(marks));

  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  // Fuera de la app no hay nadie que haya puesto el idioma.
  appLanguage = savedLanguage(prefs);
  // Copia de trabajo: no se guarda.
  final game = QuestCache(prefs, space).read().game;
  final mine = marks.where((m) => m.space == space).toList();
  applyMarks(game, mine, DateTime.now());
  await QuestWidget.update(game, prefs, space, marks: mine);
  if (prefs.getBool('reminders-$space') ?? false) {
    await Reminders.refresh(
      game,
      enabled: true,
      review: prefs.getBool('review-$space') ?? true,
      reviewMinute: prefs.getInt('evening-$space') ?? 1350,
      showTitle: prefs.getBool('review-names-$space') ?? true,
    );
  }
}

/// Toque en una tarea de un widget: lifequest://done?id=…&day=…
@pragma('vm:entry-point')
Future<void> widgetAction(Uri? uri) async {
  final id = uri?.queryParameters['id'], day = uri?.queryParameters['day'];
  if (uri?.host != 'done' || id == null || day == null) return;
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await quickDone(id, day, undo: true);
}

/// Botón «Hecho» de un aviso.
@pragma('vm:entry-point')
Future<void> notificationAction(NotificationResponse response) async {
  final done = Reminders.donePayload(response.payload);
  if (response.actionId != Reminders.doneAction || done == null) return;
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await quickDone(done.id, done.day);
}
