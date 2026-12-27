import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;
import 'i18n.dart';

// Keep large binary files outside the preferences used by tasks and notes.
const _store = 'photos';

Future<web.IDBDatabase> _open() {
  final done = Completer<web.IDBDatabase>();
  final req = web.window.indexedDB.open('lifequest-avatar-edits', 1);
  req.onupgradeneeded = ((web.Event e) {
    (req.result as web.IDBDatabase).createObjectStore(_store);
  }).toJS;
  req.onsuccess = ((web.Event e) {
    final db = req.result as web.IDBDatabase;
    if (done.isCompleted) {
      db.close();
    } else {
      done.complete(db);
    }
  }).toJS;
  void failed(web.Event e) {
    if (!done.isCompleted)
      done.completeError(
        StateError(tr('IndexedDB no disponible', 'IndexedDB not available')),
      );
  }

  req.onerror = failed.toJS;
  req.onblocked = failed.toJS;
  return done.future;
}

Future<Uint8List?> _transaction(
  String key, {
  Uint8List? bytes,
  bool remove = false,
}) async {
  final db = await _open();
  try {
    final done = Completer<Uint8List?>();
    final reading = !remove && bytes == null;
    final tx = db.transaction(_store.toJS, reading ? 'readonly' : 'readwrite');
    final store = tx.objectStore(_store);
    final req = remove
        ? store.delete(key.toJS)
        : bytes == null
        ? store.get(key.toJS)
        : store.put(bytes.toJS, key.toJS);
    tx.oncomplete = ((web.Event e) {
      if (done.isCompleted) return;
      final value = req.result;
      done.complete(
        reading && value.isA<JSUint8Array>()
            ? (value as JSUint8Array).toDart
            : null,
      );
    }).toJS;
    tx.onabort = ((web.Event e) {
      if (!done.isCompleted)
        done.completeError(
          StateError(
            tr(
              'No se pudo guardar la copia de la foto',
              'Could not save the photo copy',
            ),
          ),
        );
    }).toJS;
    return await done.future;
  } finally {
    db.close();
  }
}

Future<Uint8List?> readAvatar(String key) => _transaction(key);
Future<void> writeAvatar(String key, Uint8List bytes) async {
  await _transaction(key, bytes: bytes);
}

Future<void> removeAvatar(String key) async {
  await _transaction(key, remove: true);
}
