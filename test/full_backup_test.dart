import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifequest/full_backup.dart';
import 'package:lifequest/model.dart';
import 'package:lifequest/note_data.dart';
import 'package:lifequest/phone.dart';

const photo = '11111111-2222-3333-4444-555555555555.jpg';
const voice = '66666666-7777-8888-9999-000000000000.m4a';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  String? stored;

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(appChannel, (call) async {
      calls.add(call);
      if (call.method == 'saveBackup') {
        stored = utf8.decode((call.arguments as Map)['json'] as Uint8List);
        return {'files': 2, 'missing': 0};
      }
      return call.method == 'openBackup' ? stored : null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(appChannel, null));

  Game sample() => Game()
    ..quests = [Quest(id: '1', title: 'Regar', start: '2026-12-29')]
    ..notes = [
      (Memo()
            ..title = 'Viaje'
            ..photo = photo
            ..voice = voice)
          .encode(),
    ];

  test('what is saved can be read back', () async {
    final game = sample();
    final saved = await saveFullBackup(game, DateTime(2026, 12, 29));
    expect(saved, (files: 2, missing: 0));
    final arguments = calls.single.arguments as Map;
    expect(arguments['name'], 'LifeQuest copia 2026-12-29.zip');
    expect(arguments['media'], [photo, voice]);
    final copy = await openFullBackup();
    expect(copy!.quests.single.title, 'Regar');
    expect(noteMedia(copy), [photo, voice]);
  });

  test('another file is refused and its contents thrown away', () async {
    stored = '{"app":"otra","game":{}}';
    await expectLater(openFullBackup(), throwsFormatException);
    expect(calls.map((c) => c.method), ['openBackup', 'discardBackup']);
  });

  test('cancelling does nothing', () async {
    stored = null;
    expect(await openFullBackup(), isNull);
  });

  test('messages say what is missing', () {
    expect(savedMessage((files: 1, missing: 0)), contains('1 foto o audio'));
    expect(
      savedMessage((files: 3, missing: 2)),
      contains('2 no están en este móvil'),
    );
    expect(
      recoveredMessage((files: 0, missing: 1)),
      contains('1 no venían en la copia'),
    );
  });
}
