import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifequest/phone.dart';
import 'package:lifequest/model_install.dart';
import 'package:lifequest/style.dart';

void main() {
  const engine = MethodChannel('es.alesis.lifequest/assistant40');
  TestWidgetsFlutterBinding.ensureInitialized();
  final bridge = TestDefaultBinaryMessengerBinding.instance;
  Map pack({bool ready = false, int partial = 0}) => {
    'installed': ready,
    'size': 98442271,
    'disk': 155894140,
    'partial': partial,
  };
  Future<void> start(
    WidgetTester t,
    Future<dynamic> Function(MethodCall) f,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(340, 740);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final p = await SharedPreferences.getInstance();
    bridge.defaultBinaryMessenger.setMockMethodCallHandler(phone, f);
    addTearDown(() {
      bridge.defaultBinaryMessenger.setMockMethodCallHandler(phone, null);
      bridge.defaultBinaryMessenger.setMockMethodCallHandler(engine, null);
    });
    await t.pumpWidget(
      MaterialApp(
        theme: lifeTheme(),
        home: ModelInstall(uid: 'yo', prefs: p),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label, {bool wait = true}) async {
    final b = find.text(label).first;
    await t.ensureVisible(b);
    await t.tap(b);
    if (wait) {
      await t.pumpAndSettle();
    } else {
      await t.pump();
    }
  }

  testWidgets('GitHub privado pide elegir acceso antes de enviar nada', (
    t,
  ) async {
    final calls = <MethodCall>[];
    await start(t, (c) async {
      calls.add(c);
      if (c.method == 'download') throw PlatformException(code: 'access');
      return pack();
    });
    await tap(t, 'Descargar IA');
    expect(calls.map((e) => e.method), ['model']);
    await tap(t, 'Tengo acceso privado');
    await t.enterText(find.byType(TextField), 'token-ficticio-de-prueba');
    await tap(t, 'Descargar');
    final args =
        calls.singleWhere((c) => c.method == 'download').arguments as Map;
    expect(args['repo'], 'Alesis124/LifeQuest');
    expect(args['token'], 'token-ficticio-de-prueba');
    expect(find.textContaining('GitHub no da acceso'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
  });
  testWidgets('Interrumpir descarga y ofrecer reanudar sin abrir el motor', (
    t,
  ) async {
    final done = Completer<Map>();
    int n = 0;
    await start(t, (c) async {
      if (c.method == 'download') return done.future;
      if (c.method == 'cancelDownload') {
        n = 20000000;
        done.completeError(PlatformException(code: 'cancel'));
        return null;
      }
      return pack(partial: n);
    });
    await tap(t, 'Descargar IA');
    await tap(t, 'Descargar de la publicación pública', wait: false);
    await t.pump(const Duration(milliseconds: 600));
    await bridge.defaultBinaryMessenger.handlePlatformMessage(
      phone.name,
      phone.codec.encodeMethodCall(
        const MethodCall('progress', {
          'stage': 'download',
          'done': 20,
          'total': 100,
        }),
      ),
      (_) {},
    );
    await t.pump();
    expect(find.text('Descargando · 20 %'), findsOneWidget);
    await tap(t, 'Cancelar');
    expect(find.text('Reanudar descarga'), findsOneWidget);
    expect(find.textContaining('20,00 MB'), findsOneWidget);
  });
  for (final failure in ['storage', 'integrity']) {
    testWidgets('Rechazar ZIP ante error de $failure y permitir reintento', (
      t,
    ) async {
      await start(t, (c) async {
        if (c.method == 'import') throw PlatformException(code: failure);
        return pack();
      });
      await tap(t, 'Instalar desde un ZIP');
      expect(
        find.textContaining(failure == 'storage' ? 'Falta espacio' : 'dañado'),
        findsOneWidget,
      );
      expect(find.text('Descargar IA'), findsOneWidget);
    });
  }
  testWidgets('Importar, abrir chat y quitar los datos del modelo', (t) async {
    int calls = 0;
    await start(t, (c) async => pack(ready: c.method == 'import'));
    bridge.defaultBinaryMessenger.setMockMethodCallHandler(engine, (c) async {
      calls++;
      return jsonEncode({
        'session_id': 's',
        'revision': 0,
        'simulation_only': true,
        'can_apply': false,
        'drafts': [],
        'engine_version': 41,
      });
    });
    expect(calls, 0);
    await tap(t, 'Instalar desde un ZIP');
    expect(calls, 1);
    expect(find.text('En este dispositivo'), findsOneWidget);
    await t.tap(find.byType(PopupMenuButton<String>));
    await t.pumpAndSettle();
    await tap(t, 'Gestionar modelo');
    await tap(t, 'Quitar modelo');
    await t.tap(find.text('Quitar modelo').last);
    await t.pumpAndSettle();
    expect(find.text('Descargar IA'), findsOneWidget);
    expect(calls, 1);
  });
}
