// Manual integration test. Route only the test process to local emulators.
// No overrides or emulator addresses are compiled into the application.
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:lifequest/api.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/note_data.dart';
import 'package:lifequest/session.dart';
import 'package:lifequest/task_sync.dart';

class _LocalOnly extends http.BaseClient {
  final client = IOClient();
  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) async {
    final host = r.url.host;
    if (![
          'securetoken.googleapis.com',
          'identitytoolkit.googleapis.com',
        ].contains(host) &&
        r.url.origin != Uri.parse(apiBase).origin)
      throw StateError('Unexpected host');
    final auth = host.endsWith('.googleapis.com');
    final target = auth
        ? Uri.http('127.0.0.1:9099', '/$host${r.url.path}', {'key': 'demo-key'})
        : Uri.http('127.0.0.1:18098', r.url.path, r.url.queryParameters);
    final req = http.Request(r.method, target)..followRedirects = false;
    req.headers.addAll(r.headers);
    req.bodyBytes = await r.finalize().toBytes();
    return client.send(req);
  }

  @override
  void close() => client.close();
}

class _Vault implements SessionStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String data) async {
    value = data;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}

void main() {
  test(
    'Firebase Auth + FastAPI + SQLite. Una sola cuenta, varios clientes',
    () async {
      expect(
        Platform.environment['FIREBASE_AUTH_EMULATOR_HOST'],
        '127.0.0.1:9099',
      );
      expect(Platform.environment['FIREBASE_PROJECT_ID'], 'demo-lifequest');
      await http.runWithClient(() async {
        const email = 'online@example.invalid', pw = 'test-only-98-local';
        final today = DateTime(2026, 12, 21);
        final vault = _Vault();
        final a = PortableSession(vault: vault);
        void select(PortableSession s, TargetPlatform os) {
          debugDefaultTargetPlatformOverride = os;
          LifeSession.desktop = s;
        }

        try {
          select(a, TargetPlatform.windows);
          await a.login(email, pw, register: true);
          final uid = LifeSession.current!.uid;
          expect(vault.value, isNot(contains(pw)));
          expect(await a.current!.token(), isNotEmpty);
          await a.current!.updateDisplayName('Perfil de prueba');
          await api('/profile', expectedUser: uid);
          await api(
            '/profile',
            expectedUser: uid,
            method: 'PUT',
            body: {'name': 'viajero98'},
          );
          Future<RemoteState> read() => api(
            '/state',
            expectedUser: uid,
          ).then((v) => decodeState(v, previous: 0));
          Future<RemoteState> write(int rev, Game g) => api(
            '/state',
            method: 'PUT',
            expectedUser: uid,
            body: {'state': jsonDecode(g.encode()), 'revision': rev},
          ).then((v) => decodeState(v, previous: rev, wrote: true));
          final q = Quest(
            id: 'diaria',
            title: 'Leer quince minutos',
            frequency: 'repeat',
            xp: 25,
            start: dayKey(today),
          );
          final g = Game()
            ..quests.add(q)
            ..notes.add(
              (Memo()
                    ..title = 'Viaje'
                    ..body = 'Tren de las 12')
                  .encode(),
            );
          expect((await read()).game, isNull);
          final sent = await write(0, g);
          expect(sent.revision, 1);
          final b = PortableSession(vault: _Vault());
          select(b, TargetPlatform.linux);
          await b.login(email, pw);
          expect(b.current!.uid, uid);
          expect((await api('/profile'))['name'], 'viajero98');
          final copy = await read();
          expect(copy.game!.notes, g.notes);
          final task = copy.game!.quests.single;
          expect(copy.game!.done(task, today), isFalse);
          copy.game!.toggle(task, today);
          expect((await write(copy.revision, copy.game!)).game!.xp, 25);
          final c = PortableSession(vault: _Vault());
          select(c, TargetPlatform.iOS);
          await c.login(email, pw);
          expect(c.current!.uid, uid);
          final ios = await read();
          expect(ios.game!.done(ios.game!.quests.single, today), isTrue);
          expect(ios.game!.xp, 25);
          ios.game!.toggle(ios.game!.quests.single, today);
          final undo = await write(ios.revision, ios.game!);
          expect(undo.game!.xp, 0);
          final restored = PortableSession(vault: vault);
          select(restored, TargetPlatform.windows);
          await restored.restore();
          expect(restored.current!.uid, uid);
          expect((await read()).game!.done(q, today), isFalse);
          await restored.current!.token(force: true);
          expect((await read()).revision, undo.revision);
          final other = PortableSession(vault: _Vault());
          select(other, TargetPlatform.macOS);
          await other.login('separate@example.invalid', pw, register: true);
          expect((await api('/state'))['state'], isNull);
          await expectLater(read(), throwsException);
          await other.signOut();
          await other.login(email, pw);
          expect((await read()).game!.quests.single.id, 'diaria');
          await other.current!.changePasswordOrEmail(
            pw,
            'new-$pw',
            emailChange: false,
          );
          await other.signOut();
          await other.login(email, 'new-$pw');
          expect((await read()).game!.notes, g.notes);
          await restored.signOut();
          expect(vault.value, isNull);
          print(
            'Windows → Linux → iOS → Windows tras reinicio → macOS. Estado, nota, XP, deshacer, renovación y separación correctos.',
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      }, () => _LocalOnly());
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
