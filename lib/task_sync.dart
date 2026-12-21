import 'dart:convert';
import 'model.dart';
import 'note_data.dart';

/// Both pending tasks (the schedule) and checked dates (the ledger) live in
/// the same revision. A response to an earlier edit cannot replace later input.
typedef RemoteState = ({int revision, Game? game});
RemoteState decodeState(
  dynamic item, {
  required int previous,
  bool wrote = false,
}) {
  if (item is! Map || item['revision'] is! int || !item.containsKey('state')) {
    throw const FormatException('Respuesta incompleta');
  }
  final revision = item['revision'] as int;
  if (revision < previous) throw StateError('older-state');
  if (item['state'] == null) {
    if (revision != 0 || wrote) throw const FormatException('Falta el estado');
    return (revision: revision, game: null);
  }
  return (revision: revision, game: Game.decode(jsonEncode(item['state'])));
}

bool canImportState(int revision, Game game, {required bool dirty}) =>
    revision == 0 && !dirty && game.encode() == Game().encode();

Game prepareImport(String raw) {
  if (utf8.encode(raw).length > 2000000) throw const FormatException('Tamaño');
  final data = jsonDecode(raw);
  if (data is! Map) throw const FormatException('Contenido');
  final game = Game.decode(jsonEncode(data['game'] ?? data));
  game.notes = game.notes.map((v) {
    final memo = Memo.read(v);
    if (memo.media.isEmpty) return v;
    memo
      ..photo = null
      ..voice = null
      ..duration = 0;
    if (memo.empty) memo.body = 'Adjunto guardado en el dispositivo de origen';
    return memo.encode();
  }).toList();
  if (game.encode() == Game().encode())
    throw const FormatException('Copia vacía');
  return game;
}
