import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:lifequest/avatar.dart';

Uint8List _makeQuadrantImage({int width = 800, int height = 400}) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final right = x >= width ~/ 2;
      final bottom = y >= height ~/ 2;
      if (!right && !bottom) {
        image.setPixelRgba(x, y, 220, 40, 40, 255); // Top-left: red
      } else if (right && !bottom) {
        image.setPixelRgba(x, y, 40, 200, 40, 255); // Top-right: green
      } else if (!right && bottom) {
        image.setPixelRgba(x, y, 40, 80, 220, 255); // Bottom-left: blue
      } else {
        image.setPixelRgba(x, y, 230, 210, 40, 255); // Bottom-right: yellow
      }
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

void main() {
  test('cropAvatarBytes recorta un cuadrado 512x512 y respeta desplazamiento y giro', () {
    final prepared = prepareAvatarImage(_makeQuadrantImage());
    expect(prepared.width, 800);
    expect(prepared.height, 400);

    // Con escala 1 y desplazamiento máximo a la derecha (dx = +140 en cropSize=280, baseScale=0.7),
    // estamos viendo la parte izquierda (roja arriba, azul abajo).
    final leftRect = computeAvatarCropRect(
      imageWidth: prepared.width,
      imageHeight: prepared.height,
      cropSize: 280,
      scale: 1.0,
      offset: const Offset(140, 0),
    );
    final leftB64 = cropAvatarBytes(
      AvatarCropRequest(
        bytes: prepared.bytes,
        quarterTurns: 0,
        left: leftRect.left,
        top: leftRect.top,
        side: leftRect.width,
      ),
    );
    final leftImg = img.decodeImage(base64Decode(leftB64))!;
    expect(leftImg.width, 512);
    expect(leftImg.height, 512);
    final topPixel = leftImg.getPixel(100, 100);
    expect(topPixel.r, greaterThan(170));
    expect(topPixel.g, lessThan(90));

    // Al girar 90 grados en sentido horario, la imagen pasa a 400x800 y
    // la esquina superior izquierda (roja) pasa a la esquina superior derecha.
    final rotatedRect = computeAvatarCropRect(
      imageWidth: prepared.height,
      imageHeight: prepared.width,
      cropSize: 280,
      scale: 2.0,
      offset: const Offset(-70, 140),
    );
    final rotatedB64 = cropAvatarBytes(
      AvatarCropRequest(
        bytes: prepared.bytes,
        quarterTurns: 1,
        left: rotatedRect.left,
        top: rotatedRect.top,
        side: rotatedRect.width,
      ),
    );
    final rotatedImg = img.decodeImage(base64Decode(rotatedB64))!;
    expect(rotatedImg.width, 512);
    expect(rotatedImg.height, 512);
    final rotatedPixel = rotatedImg.getPixel(256, 256);
    expect(rotatedPixel.r, greaterThan(170));
    expect(rotatedPixel.g, lessThan(90));
  });

  testWidgets('AvatarCropPage permite acercar, girar, restablecer y confirmar', (
    tester,
  ) async {
    final prepared = prepareAvatarImage(_makeQuadrantImage(width: 600, height: 600));
    String? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<String?>(
                    MaterialPageRoute(
                      fullscreenDialog: true,
                      builder: (_) => AvatarCropPage(prepared: prepared),
                    ),
                  );
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();

    expect(find.text('Ajustar foto'), findsOneWidget);
    expect(find.text('Restablecer'), findsNothing);

    await tester.tap(find.byTooltip('Acercar'));
    await tester.pump();
    expect(find.text('Restablecer'), findsOneWidget);

    await tester.tap(find.text('Girar'));
    await tester.pump();

    await tester.tap(find.text('Restablecer'));
    await tester.pump();
    expect(find.text('Restablecer'), findsNothing);

    await tester.tap(find.text('Usar esta foto'));
    await tester.pump();
    for (var i = 0; i < 100 && result == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    final decoded = img.decodeImage(base64Decode(result!))!;
    expect(decoded.width, 512);
    expect(decoded.height, 512);
  });
}
