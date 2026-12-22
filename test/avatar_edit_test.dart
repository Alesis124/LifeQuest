@TestOn("vm")
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lifequest/avatar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:lifequest/session.dart';

import 'session098_test.dart' show MemoryVault, reply, login;

class _Picker extends ImagePickerPlatform {
  _Picker(this.bytes);
  final Uint8List bytes;
  int calls = 0;
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    calls++;
    expect(source, ImageSource.gallery);
    return XFile.fromData(bytes, name: 'foto.jpg', mimeType: 'image/jpeg');
  }
}

const localKey = 'lifequest-avatar-local-07';
const channel = MethodChannel('plugins.flutter.io/path_provider');
final viewport = find.byKey(const ValueKey('avatar-viewport'));
final preview = find.descendant(of: viewport, matching: find.byType(Image));

PreparedAvatar picture() {
  final src = img.Image(width: 720, height: 480);
  img.fill(src, color: img.ColorRgb8(32, 180, 90));
  img.fillRect(
    src,
    x1: 0,
    y1: 0,
    x2: 359,
    y2: 479,
    color: img.ColorRgb8(220, 70, 32),
  );
  return prepareAvatarImage(Uint8List.fromList(img.encodePng(src)));
}

Future<void> waitFor(WidgetTester t, bool Function() condition) async {
  for (int i = 0; i < 160 && !condition(); i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await t.pump(const Duration(milliseconds: 25));
  }
  expect(condition(), isTrue);
  await t.pumpAndSettle();
}

Future<void> size(WidgetTester t, Size dimensions) async {
  await t.binding.setSurfaceSize(dimensions);
  addTearDown(() => t.binding.setSurfaceSize(null));
}

void main() {
  testWidgets('Alternativa al arrastre para encuadrar la foto', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: AvatarCropPage(
          prepared: picture(),
          initial: const AvatarFraming(scale: 2),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Mover foto con flechas'));
    await t.pumpAndSettle();
    final start = t.getCenter(preview);
    await t.tap(find.byTooltip('Mover foto a la derecha'));
    await t.pumpAndSettle();
    expect(t.getCenter(preview).dx, greaterThan(start.dx));
    expect(find.text('4 % a la derecha'), findsOneWidget);
    await t.tap(find.byTooltip('Mover foto a la izquierda'));
    await t.pumpAndSettle();
    expect(find.text('Foto centrada'), findsOneWidget);
    expect(t.getCenter(preview).dx, closeTo(start.dx, .01));
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  final source = picture();
  final cropped = cropAvatarBytes(
    AvatarCropRequest(
      bytes: source.bytes,
      quarterTurns: 0,
      left: 0,
      top: 0,
      side: 340,
    ),
  );
  late Directory folder;
  final archive = AvatarArchive.forProfile(null);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('avatar edits ');
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getApplicationSupportDirectory');
      return folder.path;
    });
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    await folder.delete(recursive: true);
  });

  test(
    'Reabrir mantiene la imagen completa, la rotación y la cuenta correcta',
    () async {
      final a = AvatarArchive.forProfile('usuario-a');
      final b = AvatarArchive.forProfile('usuario-b');
      const view = AvatarFraming(
        scale: 2.4,
        offset: Offset(-.30, .58),
        turns: 1,
      );
      await a.save(
        AvatarEdit(source, framing: view),
        'webp-publicado',
        updated: 't1',
      );
      expect(await archive.load('webp-publicado', updated: 't1'), isNull);
      expect(await b.load('webp-publicado', updated: 't1'), isNull);
      expect(await a.load('webp-nuevo', updated: 't1'), isNull);
      expect(await a.load('webp-publicado', updated: 't2'), isNull);
      final loaded = (await AvatarArchive.forProfile('usuario-a')
          .load('webp-publicado', updated: 't1'))!;
      expect(loaded.framing.offset, view.offset);
      expect(loaded.framing.turns, 1);
      expect(loaded.framing.scale, 2.4);
      expect(loaded.image.bytes, orderedEquals(source.bytes));
      expect(loaded.image.width, 720);
      expect(loaded.image.height, 480);
      await a.clear();
      expect(await a.load('webp-publicado', updated: 't1'), isNull);
    },
  );

  test('Evita huecos al girar y ampliar en todos los bordes', () {
    for (final s in [1.0, 1.35, 2.0, 3.8, 4.0, 7.0]) {
      for (final pos in const [
        Offset(30, 40),
        Offset(-20, 40),
        Offset(45, -25),
        Offset(-43, -30),
      ]) {
        var view = AvatarFraming(offset: pos, scale: s).bounded(source);
        for (int turn = 0; turn < 4; turn++) {
          final w = view.turns.isOdd ? source.height : source.width;
          final h = view.turns.isOdd ? source.width : source.height;
          final crop = computeAvatarCropRect(
            imageWidth: w,
            imageHeight: h,
            cropSize: 1,
            scale: view.scale,
            offset: view.offset,
          );
          expect(crop.left, greaterThanOrEqualTo(-1e-8));
          expect(crop.top, greaterThanOrEqualTo(-1e-8));
          expect(crop.right, lessThanOrEqualTo(w + 1e-8));
          expect(crop.bottom, lessThanOrEqualTo(h + 1e-8));
          view = view.rotate(source);
        }
      }
    }
  });

  test('El punto bajo los dedos permanece en su sitio al ampliar', () {
    const start = AvatarFraming(scale: 1.5, offset: Offset(.1, .05));
    const focal = Offset(.32, -.24);
    const delta = Offset(-.012, .025);
    final end = start.move(source, zoom: 2.85, focal: focal, delta: delta);
    final a = (focal - delta - start.offset) / start.scale;
    final b = (focal - end.offset) / end.scale;
    expect((a - b).distance, lessThan(1e-10));
  });

  testWidgets(
    'Con zoom 4x acumula cada evento entre fotogramas, sin frenar el arrastre',
    (t) async {
      await size(t, const Size(412, 878));
      await t.pumpWidget(
        MaterialApp(
          home: AvatarCropPage(
            prepared: source,
            initial: const AvatarFraming(scale: 4),
          ),
        ),
      );
      await t.pumpAndSettle();
      final before = t.getCenter(preview);
      final finger = await t.startGesture(t.getCenter(viewport));
      await finger.moveBy(const Offset(6, 0));
      await t.pump();
      final start = t.getCenter(preview);
      expect(start.dx - before.dx, closeTo(6, .001));
      for (int i = 0; i < 18; i++) {
        await finger.moveBy(const Offset(3, -2));
      }
      await t.pump();
      final shift = t.getCenter(preview) - start;
      expect(shift.dx, closeTo(54, .001));
      expect(shift.dy, closeTo(-36, .001));
      await finger.up();
      await t.pump(const Duration(milliseconds: 350));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Conserva el mismo punto de interés al girar el móvil', (
    t,
  ) async {
    await size(t, const Size(412, 878));
    const view = AvatarFraming(scale: 2.5, offset: Offset(.19, -.27), turns: 3);
    await t.pumpWidget(
      MaterialApp(
        home: AvatarCropPage(prepared: source, initial: view),
      ),
    );
    for (final sz in const [
      Size(412, 878),
      Size(878, 412),
      Size(320, 530),
      Size(1366, 768),
    ]) {
      await t.binding.setSurfaceSize(sz);
      await t.pumpAndSettle();
      final diameter = math.min(t.getSize(viewport).shortestSide * .82, 380.0);
      final displayed =
          (t.getCenter(preview) - t.getCenter(viewport)) / diameter;
      expect((view.offset - displayed).distance, lessThan(1e-6));
      expect(t.takeException(), isNull);
    }
  });

  testWidgets(
    'Editar, guardar, volver a abrir y cancelar no degrada la fuente',
    (t) async {
      await size(t, const Size(412, 850));
      SharedPreferences.setMockInitialValues({localKey: cropped});
      final prefs = await SharedPreferences.getInstance();
      const view = AvatarFraming(
        scale: 2.4,
        offset: Offset(.14, .19),
        turns: 1,
      );
      await t.runAsync(
        () => archive.save(AvatarEdit(source, framing: view), cropped),
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ProfilePhoto(editable: true, localStore: prefs)),
        ),
      );
      await t.pumpAndSettle();
      Future<void> edit() async {
        await t.tap(find.text('Editar foto de perfil'));
        await waitFor(t, () => viewport.evaluate().isNotEmpty);
        expect(find.text('Elegir original'), findsNothing);
      }

      await edit();
      expect(t.widget<Slider>(find.byType(Slider)).value, 2.4);
      await t.tap(find.byTooltip('Acercar'));
      await t.pump();
      await t.tap(find.text('Girar'));
      await t.pump();
      await t.tap(find.text('Guardar cambios'));
      await waitFor(
        t,
        () =>
            viewport.evaluate().isEmpty &&
            find.byType(LinearProgressIndicator).evaluate().isEmpty,
      );
      final value = prefs.getString(localKey)!;
      expect(value, isNot(cropped));
      final saved = (await t.runAsync(() => archive.load(value)))!;
      expect(saved.framing.turns, 2);
      expect(saved.framing.scale, closeTo(2.75, .00001));
      expect(saved.image.bytes, orderedEquals(source.bytes));
      expect(img.decodeImage(base64Decode(value))!.width, 512);
      await edit();
      expect(
        t.widget<Slider>(find.byType(Slider)).value,
        closeTo(2.75, .00001),
      );
      await t.tap(find.text('Restablecer'));
      await t.pump();
      await t.tap(find.byTooltip('Cancelar'));
      await t.pumpAndSettle();
      expect(prefs.getString(localKey), value);
      expect((await t.runAsync(() => archive.load(value)))!.framing.turns, 2);
      await t.tap(find.text('Eliminar foto'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.text('Eliminar'));
      await waitFor(
        t,
        () =>
            !prefs.containsKey(localKey) &&
            find.byType(LinearProgressIndicator).evaluate().isEmpty,
      );
      expect(await t.runAsync(() => archive.load(value)), isNull);
      expect(find.text('Editar foto de perfil'), findsNothing);
    },
  );
  testWidgets(
    'Desde Perfil se puede editar un recorte anterior sin elegir foto ni pedir permisos',
    (t) async {
      await size(t, const Size(360, 680));
      SharedPreferences.setMockInitialValues({localKey: cropped});
      final prefs = await SharedPreferences.getInstance();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProfilePhoto(quickEdit: true, localStore: prefs),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Editar foto de perfil'));
      await waitFor(t, () => viewport.evaluate().isNotEmpty);
      expect(find.text('Elegir original'), findsOneWidget);
      expect(
        t.widget<AvatarCropPage>(find.byType(AvatarCropPage)).prepared.width,
        512,
      );
      await t.tap(find.byTooltip('Cancelar'));
      await t.pumpAndSettle();
      expect(prefs.getString(localKey), cropped);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'La API solo recibe el cuadrado de 512. Recupera el encuadre aunque el servidor normalice la foto',
    (t) async {
      await size(t, const Size(412, 850));
      final prior = LifeSession.desktop;
      final realPicker = ImagePickerPlatform.instance;
      addTearDown(() {
        LifeSession.desktop = prior;
        ImagePickerPlatform.instance = realPicker;
      });
      final pick = _Picker(source.bytes);
      ImagePickerPlatform.instance = pick;
      final session = LifeSession.desktop = PortableSession(
        vault: MemoryVault(),
      );
      var uploads = 0;
      Map<String, dynamic> remote = {'avatar_base64': null};
      await http.runWithClient(
        () async {
          await session.login('portatil@example.invalid', 'test');
          await t.pumpWidget(
            const MaterialApp(
              home: Scaffold(body: ProfilePhoto(editable: true)),
            ),
          );
          await t.pumpAndSettle();
          await t.tap(find.text('Cambiar foto'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 450));
          await t.tap(find.text('Elegir imagen'));
          await waitFor(t, () => viewport.evaluate().isNotEmpty);
          expect(find.text('Elegir original'), findsNothing);
          final storedBefore = t
              .widget<AvatarCropPage>(find.byType(AvatarCropPage))
              .prepared;
          await t.tap(find.byTooltip('Acercar'));
          await t.pump();
          await t.tap(find.text('Girar'));
          await t.pump();
          final g = await t.startGesture(t.getCenter(viewport));
          await g.moveBy(const Offset(20, -25));
          await g.moveBy(const Offset(10, -10));
          await g.up();
          await t.pump(const Duration(milliseconds: 380));
          final center = t.getCenter(preview) - t.getCenter(viewport);
          await t.tap(find.text('Usar esta foto'));
          await waitFor(
            t,
            () =>
                find.text('Editar foto de perfil').evaluate().isNotEmpty &&
                viewport.evaluate().isEmpty &&
                find.byType(LinearProgressIndicator).evaluate().isEmpty,
          );
          expect(uploads, 1);
          expect(pick.calls, 1);
          await t.pumpWidget(const SizedBox.shrink());
          await t.pumpWidget(
            const MaterialApp(
              home: Scaffold(body: ProfilePhoto(editable: true)),
            ),
          );
          await t.pumpAndSettle();
          await t.tap(find.text('Editar foto de perfil'));
          await waitFor(t, () => viewport.evaluate().isNotEmpty);
          final page = t.widget<AvatarCropPage>(find.byType(AvatarCropPage));
          expect(page.initial.turns, 1);
          expect(page.initial.scale, 1.35);
          expect(
            (t.getCenter(preview) - t.getCenter(viewport) - center).distance,
            lessThan(.001),
          );
          expect(page.prepared.width, 720);
          expect(page.prepared.bytes, orderedEquals(storedBefore.bytes));
          expect(pick.calls, 1);
          expect(uploads, 1);
          await t.tap(find.byTooltip('Cancelar'));
          await t.pumpAndSettle();
        },
        () => MockClient((request) async {
          if (request.url.path != '/avatar') return reply(login);
          if (request.method == 'PUT') {
            uploads++;
            final payload = jsonDecode(request.body) as Map;
            expect(payload.keys, orderedEquals(['avatar_base64']));
            final pic = img.decodeJpg(base64Decode(payload['avatar_base64']))!;
            expect(pic.width, 512);
            expect(pic.height, 512);
            remote = {
              'avatar_base64': base64Encode(img.encodeJpg(pic, quality: 78)),
              'updated_at': 't1',
            };
            return reply({'ok': true});
          }
          return reply(remote);
        }),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
