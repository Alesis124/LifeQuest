import 'dart:convert';

import 'package:flutter/services.dart';

import 'export_data.dart';
import 'i18n.dart';
import 'model.dart';
import 'note_data.dart';
import 'phone.dart';

/// La copia completa: un ZIP con los datos y las fotos y audios de las notas.
/// Sirve para pasarlo todo a otro móvil o recuperarlo tras reinstalar.

/// Los archivos a los que apuntan las notas.
List<String> noteMedia(Game g) =>
    {for (final raw in g.notes) ...Memo.read(raw).media}.toList();

typedef BackupCount = ({int files, int missing});

BackupCount _count(Map<String, dynamic> r) =>
    (files: r['files'] as int? ?? 0, missing: r['missing'] as int? ?? 0);

/// Pide dónde guardarla. `null` si se cancela.
Future<BackupCount?> saveFullBackup(Game g, DateTime now) async {
  final r = await appChannel.invokeMapMethod<String, dynamic>('saveBackup', {
    'name': 'LifeQuest ${tr('copia', 'backup')} ${dayKey(now)}.zip',
    'json': Uint8List.fromList(utf8.encode(fullJson(g, now))),
    'media': noteMedia(g),
  });
  return r == null ? null : _count(r);
}

/// Lo que hay en un ZIP de LifeQuest. Los archivos quedan apartados hasta
/// llamar a [adoptBackupMedia] o [discardBackup].
Future<Game?> openFullBackup() async {
  final raw = await appChannel.invokeMethod<String>('openBackup');
  if (raw == null) return null;
  try {
    return readBackup(raw);
  } catch (_) {
    await discardBackup();
    rethrow;
  }
}

Game readBackup(String raw) {
  final data = jsonDecode(raw);
  if (data is! Map || data['app'] != 'LifeQuest' || data['game'] is! Map)
    throw const FormatException();
  return Game.decode(jsonEncode(data['game']));
}

Future<BackupCount> adoptBackupMedia(List<String> media) async => _count(
  (await appChannel.invokeMapMethod<String, dynamic>('adoptBackup', {
    'media': media,
  }))!,
);

Future<void> discardBackup() async {
  try {
    await appChannel.invokeMethod('discardBackup');
  } catch (_) {
    // Se vuelve a vaciar al abrir la siguiente copia.
  }
}

String savedMessage(BackupCount c) {
  final saved = c.files == 1
      ? tr(
          'Copia guardada con 1 foto o audio.',
          'Backup saved with 1 photo or audio.',
        )
      : tr(
          'Copia guardada con ${c.files} fotos y audios.',
          'Backup saved with ${c.files} photos and audio files.',
        );
  if (c.missing == 0) return saved;
  return '$saved ${tr('${c.missing} no están en este móvil.', '${c.missing} are not on this phone.')}';
}

String recoveredMessage(BackupCount c) {
  final found = c.files == 1
      ? tr('1 foto o audio en su sitio.', '1 photo or audio in place.')
      : tr(
          '${c.files} fotos y audios en su sitio.',
          '${c.files} photos and audio files in place.',
        );
  if (c.missing == 0) return found;
  return '$found ${tr('${c.missing} no venían en la copia.', '${c.missing} were not in the backup.')}';
}

String backupError(Object e) {
  if (e is PlatformException && e.code == 'storage')
    return tr(
      'No hay espacio suficiente. Libera algo y vuelve a intentarlo.',
      'There is not enough space. Free some and try again.',
    );
  if (e is FormatException || (e is PlatformException && e.code == 'integrity'))
    return tr(
      'Ese archivo no es una copia completa de LifeQuest o está dañado.',
      'That file is not a complete LifeQuest backup or is damaged.',
    );
  return tr(
    'No se pudo completar la copia. Inténtalo otra vez.',
    'The backup could not be completed. Try again.',
  );
}
