import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Future<File> _file(String key) async {
  final root = await getApplicationSupportDirectory();
  return File('${root.path}/avatar-edits/$key.lqa');
}

Future<Uint8List?> readAvatar(String key) async {
  final file = await _file(key);
  if (!await file.exists()) return null;
  if (await file.length() > 20000000) return null;
  return file.readAsBytes();
}

Future<void> writeAvatar(String key, Uint8List bytes) async {
  final file = await _file(key);
  await file.parent.create(recursive: true);
  final tmp = await file.parent.createTemp('preparing-');
  try {
    final pending = File('${tmp.path}/photo.tmp');
    await pending.writeAsBytes(bytes, flush: true);
    await pending.rename(file.path);
  } finally {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  }
}

Future<void> removeAvatar(String key) async {
  final file = await _file(key);
  if (await file.exists()) await file.delete();
}
