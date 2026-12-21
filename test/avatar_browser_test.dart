@TestOn('browser')
library;

import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lifequest/avatar.dart';

void main() {
  test(
    'El navegador guarda la copia en IndexedDB separada por perfil',
    () async {
      final a = AvatarArchive.forProfile('test-web');
      final b = AvatarArchive.forProfile('test-other-web');
      final source = prepareAvatarImage(
        Uint8List.fromList(img.encodeJpg(img.Image(width: 640, height: 480))),
      );
      const view = AvatarFraming(
        scale: 2.5,
        offset: Offset(.19, -.32),
        turns: 1,
      );
      await a.clear();
      await b.clear();
      expect(await a.load('publicada'), isNull);
      await a.save(AvatarEdit(source, framing: view), 'publicada');
      final edit = await a.load('publicada');
      expect(edit!.image.bytes, orderedEquals(source.bytes));
      expect(edit.framing.offset, view.offset);
      expect(edit.framing.scale, view.scale);
      expect(edit.framing.turns, view.turns);
      expect(await b.load('publicada'), isNull);
      expect(await a.load('distinta'), isNull);
      await a.clear();
      expect(await a.load('publicada'), isNull);
    },
  );
}
