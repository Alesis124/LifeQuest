import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'model.dart';
import 'i18n.dart';

/// One preference holds a matching snapshot, server revision and dirty flag.
/// Never replace an unreadable copy with an empty state.
class QuestCache {
  final SharedPreferences prefs;
  final String uid;
  QuestCache(this.prefs, this.uid);
  Future<void> queue = Future.value();
  String get key => 'lifequest-state-7-$uid';
  String? get raw => prefs.getString(key) ?? prefs.getString('lifequest-$uid');
  ({Game game, int revision, bool dirty}) read() {
    final s = prefs.getString(key);
    if (s != null) {
      final a = jsonDecode(s);
      return (
        game: Game.fromMap(a['game'] as Map<String, dynamic>),
        revision: a['revision'] as int,
        dirty: a['dirty'] as bool,
      );
    }
    final old = prefs.getString('lifequest-$uid');
    return (
      game: old == null ? Game() : Game.decode(old),
      revision: prefs.getInt('rev-$uid') ?? 0,
      dirty: prefs.getBool('dirty-$uid') ?? false,
    );
  }

  Future<void> write(Game game, int revision, bool dirty) {
    final text = jsonEncode({
      'revision': revision,
      'dirty': dirty,
      'game': game.toMap(),
    });
    final saved = queue.then((_) async {
      if (!await prefs.setString(key, text))
        throw StateError(tr('No se pudo guardar', 'Could not save'));
    });
    queue = saved.catchError((Object _) {});
    return saved;
  }
}
