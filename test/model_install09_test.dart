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
  Map pack({bool ready = false, int partial = 0, int version = 1}) => {
    'installed': ready,
    'installedRevision': ready ? version : 0,
    'available': true,
    'revision': version,
    'hash': 'pin$version',
    'partialHash': 'pin$version',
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

  Future<String> reply(MethodCall c) async => jsonEncode({
    'session_id': 's',
    'revision': 0,
    'simulation_only': true,
    'can_apply': false,
    'drafts': [],
    'engine_version': 41,
  });
  Map words(int lang, {bool ready = true, int version = 1}) => {
    ...pack(ready: ready, version: version),
    'languageRevision': lang,
    'languageSize': lang == 0 ? 0 : 194450,
    if (lang != 0) 'languageHash': 'a' * 64,
  };
  testWidgets('Rust 45 y clásico conservan el perfil y el texto pendiente', (
    t,
  ) async {
    final requests = <Map>[];
    bridge.defaultBinaryMessenger.setMockMethodCallHandler(engine, (c) async {
      final input = jsonDecode(c.arguments as String) as Map;
      requests.add(input);
      return jsonEncode({
        ...jsonDecode(await reply(c)) as Map,
        'language_version': 44,
        'rust45_available': true,
        'inference_backend': input['classic'] == true ? 'numpy' : 'rust45',
      });
    });
    await start(t, (c) async => words(44));
    expect(find.text('LifeQuest IA 45'), findsOneWidget);
    expect(find.text('Rust · Lenguaje 44'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'Pendiente de enviar');
    Future<void> menu() async {
      await t.tap(find.byType(PopupMenuButton<String>));
      await t.pumpAndSettle();
      await tap(t, 'Motor de la IA');
    }

    for (final classic in [true, false]) {
      await menu();
      await tap(t, classic ? 'Clásico' : 'Rust 45 · Pruebas');
      expect(find.text('Pendiente de enviar'), findsOneWidget);
      await t.tap(find.byTooltip('Actualizar'));
      await t.pumpAndSettle();
      expect(requests.last['op'], 'get');
      expect(requests.last['sid'], 's');
      expect(requests.last['classic'] == true, classic);
      expect(
        find.text(classic ? 'Motor clásico · Local' : 'Rust · Lenguaje 44'),
        findsOneWidget,
      );
    }
    expect(requests.where((e) => e['op'] == 'new'), hasLength(1));
    await t.tap(find.byTooltip('Enviar'));
    await t.pumpAndSettle();
    expect(requests.last['op'], 'turn');
    await menu();
    expect(
      find.textContaining('Tiempo de la última respuesta local'),
      findsOneWidget,
    );
    await tap(t, 'Clásico');
    await t.enterText(find.byType(TextField).first, 'Llamar a Marta mañana');
    await t.tap(find.byTooltip('Enviar'));
    await t.pumpAndSettle();
    expect(requests.last['classic'], true);
    await menu();
    expect(
      find.textContaining(RegExp(r'Rust 45 · [0-9]+ ms\nClásico · [0-9]+ ms')),
      findsOneWidget,
    );
    await tap(t, 'Rust 45 · Pruebas');
  });

  testWidgets(
    'Modelo previo · IA 44 y 45 sin descargar los pesos ni perder texto',
    (t) async {
      bridge.defaultBinaryMessenger.setMockMethodCallHandler(engine, reply);
      int revision = 0, offered = 44;
      final downloads = <String>[];
      await start(t, (c) async {
        if (c.method == 'checkModel') return words(offered);
        if (c.method.startsWith('download')) {
          downloads.add(c.method);
          expect(c.arguments['languageHash'], 'a' * 64);
          expect(c.arguments['languageRevision'], offered);
          revision = offered;
        }
        return words(revision);
      });
      await t.enterText(find.byType(TextField).first, 'Texto pendiente');
      for (final n in [44, 45]) {
        if (n == 45) {
          offered = 45;
          await t.tap(find.byType(PopupMenuButton<String>));
          await t.pumpAndSettle();
          await tap(t, 'Gestionar modelo');
          await tap(t, 'Buscar actualizaciones');
        } else {
          await tap(t, 'Actualizar IA · v44');
        }
        expect(find.textContaining('Solo lenguaje'), findsOneWidget);
        expect(find.textContaining('98,44 MB'), findsNothing);
        expect(find.text('Lenguaje disponible · IA $n'), findsOneWidget);
        await tap(t, 'Actualizar IA');
        expect(find.text('LifeQuest IA $n'), findsOneWidget);
        expect(find.text('Texto pendiente'), findsOneWidget);
      }
      expect(downloads, ['downloadLanguage', 'downloadLanguage']);
    },
  );
  testWidgets('Primera instalación · un botón y reintento solo del lenguaje', (
    t,
  ) async {
    bridge.defaultBinaryMessenger.setMockMethodCallHandler(engine, reply);
    final downloads = <String>[];
    var hasModel = false;
    await start(t, (c) async {
      if (c.method == 'checkModel') return words(44);
      if (c.method.startsWith('download')) downloads.add(c.method);
      if (c.method == 'download') hasModel = true;
      if (c.method == 'downloadLanguage') {
        if (downloads.length == 2) throw PlatformException(code: 'integrity');
        return words(44);
      }
      return words(0, ready: hasModel);
    });
    expect(find.textContaining('98,64 MB'), findsOneWidget);
    await tap(t, 'Descargar IA');
    expect(find.textContaining('lenguaje no es válido'), findsOneWidget);
    expect(find.textContaining('Solo lenguaje'), findsOneWidget);
    await tap(t, 'Actualizar IA');
    expect(downloads, ['download', 'downloadLanguage', 'downloadLanguage']);
    expect(find.text('LifeQuest IA 44'), findsOneWidget);
  });
  testWidgets('IA 44 desde un archivo con GitHub fuera de línea', (t) async {
    bridge.defaultBinaryMessenger.setMockMethodCallHandler(engine, reply);
    await start(t, (c) async {
      if (c.method == 'checkModel') throw PlatformException(code: 'io');
      if (c.method == 'importLanguage') {
        expect(c.arguments.containsKey('languageHash'), isFalse);
        return words(44);
      }
      return words(0);
    });
    await t.tap(find.byType(PopupMenuButton<String>));
    await t.pumpAndSettle();
    await tap(t, 'Gestionar modelo');
    await tap(t, 'Importar IA 44 desde un JSON');
    expect(find.text('LifeQuest IA 44'), findsOneWidget);
  });
  testWidgets('Una versión antigua no se ofrece de nuevo', (t) async {
    bridge.defaultBinaryMessenger.setMockMethodCallHandler(engine, reply);
    await start(t, (c) async => words(c.method == 'checkModel' ? 44 : 45));
    expect(find.text('LifeQuest IA 45'), findsOneWidget);
    expect(find.textContaining('Actualizar IA'), findsNothing);
  });
  testWidgets('Consulta automática y descarga pública en un toque', (t) async {
    final calls = <MethodCall>[];
    await start(t, (c) async {
      calls.add(c);
      if (c.method == 'download') throw PlatformException(code: 'access');
      return pack();
    });
    // Lo primero es preguntar si Android ya tiene una instalación a medias.
    expect(calls.map((e) => e.method), ['working', 'model', 'checkModel']);
    await tap(t, 'Descargar IA');
    final args =
        calls.singleWhere((c) => c.method == 'download').arguments as Map;
    expect(args['repo'], 'Alesis124/LifeQuest-IA');
    expect(args['hash'], 'pin1');
    expect(args.containsKey('token'), isFalse);
    expect(find.textContaining('GitHub no da acceso'), findsOneWidget);
  });
  testWidgets(
    'Solo se pide acceso privado como alternativa y nunca se guarda',
    (t) async {
      final calls = <MethodCall>[];
      await start(t, (c) async {
        calls.add(c);
        if (c.method == 'checkModel' && c.arguments['token'] == null)
          throw PlatformException(code: 'access');
        if (c.method == 'download') throw PlatformException(code: 'access');
        return pack();
      });
      await tap(t, 'Acceso privado');
      await t.enterText(find.byType(TextField), 'token-ficticio-de-prueba');
      await tap(t, 'Consultar');
      await tap(t, 'Descargar IA');
      expect(
        calls.singleWhere((c) => c.method == 'download').arguments['token'],
        'token-ficticio-de-prueba',
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);
    },
  );
  testWidgets(
    'Un error local como el de la captura no bloquea la instalación',
    (t) async {
      await start(t, (c) async {
        if (c.method == 'model') throw PlatformException(code: 'operation');
        return pack(ready: c.method == 'import');
      });
      expect(find.textContaining('estado local'), findsOneWidget);
      expect(find.text('Descargar IA'), findsOneWidget);
      bridge.defaultBinaryMessenger.setMockMethodCallHandler(engine, reply);
      await tap(t, 'Instalar desde un ZIP');
      expect(find.text('En este dispositivo'), findsOneWidget);
    },
  );
  for (final broken in ['model', 'checkModel', 'ambos']) {
    testWidgets('Fallo nativo de $broken con reintento sin avisos duplicados', (
      t,
    ) async {
      bool fails = true;
      final calls = <String>[];
      await start(t, (c) async {
        calls.add(c.method);
        if (fails && (broken == 'ambos' || broken == c.method)) {
          throw PlatformException(
            code: 'runtime',
            message: 'NoClassDefFoundError',
          );
        }
        return pack();
      });
      expect(find.textContaining('Android no pudo cargar'), findsOneWidget);
      expect(find.text('Instalar desde un ZIP'), findsNothing);
      expect(find.text('Descargar IA'), findsNothing);
      expect(find.text('Acceso privado'), findsNothing);
      expect(find.textContaining('No se pudo consultar GitHub'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      fails = false;
      await tap(t, 'Reintentar');
      expect(calls, ['working', 'model', 'checkModel', 'model', 'checkModel']);
      expect(find.text('Descargar IA'), findsOneWidget);
      expect(find.textContaining('Android no pudo cargar'), findsNothing);
    });
  }
  testWidgets('Un fallo del catálogo conserva el acceso a la IA instalada', (
    t,
  ) async {
    bridge.defaultBinaryMessenger.setMockMethodCallHandler(engine, reply);
    await start(t, (c) async {
      if (c.method == 'checkModel') throw PlatformException(code: 'runtime');
      return pack(ready: true);
    });
    expect(find.text('En este dispositivo'), findsOneWidget);
  });
  testWidgets('Sin publicaciones ofrece el ZIP y se puede volver a buscar', (
    t,
  ) async {
    int checks = 0;
    await start(t, (c) async {
      if (c.method == 'checkModel' && checks++ == 0)
        return {'available': false};
      return pack();
    });
    expect(find.textContaining('Aún no hay'), findsOneWidget);
    expect(find.text('Instalar desde un ZIP'), findsOneWidget);
    expect(find.text('Descargar IA'), findsNothing);
    await tap(t, 'Buscar actualizaciones');
    expect(find.text('Descargar IA'), findsOneWidget);
  });
  testWidgets(
    'Abre sin esperar a GitHub, ofrece la actualización y mantiene el borrador',
    (t) async {
      final check = Completer<Map>();
      int attempts = 0;
      bridge.defaultBinaryMessenger.setMockMethodCallHandler(engine, reply);
      await start(t, (c) async {
        if (c.method == 'checkModel') return check.future;
        if (c.method == 'download') {
          expect(c.arguments['hash'], 'pin2');
          if (++attempts == 1) throw PlatformException(code: 'integrity');
          return pack(ready: true, version: 2);
        }
        return pack(ready: true);
      });
      expect(find.text('En este dispositivo'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'Texto pendiente');
      check.complete(pack(version: 2));
      await t.pumpAndSettle();
      await tap(t, 'Actualizar IA · Datos v2');
      expect(find.text('Datos instalados · v1'), findsOneWidget);
      await tap(t, 'Actualizar IA');
      expect(find.textContaining('dañado'), findsOneWidget);
      expect(find.text('Datos instalados · v1'), findsOneWidget);
      await tap(t, 'Abrir asistente');
      expect(find.text('Texto pendiente'), findsOneWidget);
      await tap(t, 'Actualizar IA · Datos v2');
      await tap(t, 'Actualizar IA');
      expect(find.text('Actualizar IA · Datos v2'), findsNothing);
      expect(find.text('Texto pendiente'), findsOneWidget);
      await t.tap(find.byType(PopupMenuButton<String>));
      await t.pumpAndSettle();
      await tap(t, 'Gestionar modelo');
      expect(find.text('Datos instalados · v2'), findsOneWidget);
      expect(find.textContaining('última versión'), findsOneWidget);
    },
  );
  testWidgets('Un motor posterior requiere actualizar la aplicación', (
    t,
  ) async {
    await start(
      t,
      (c) async => c.method == 'checkModel'
          ? {'available': false, 'requiresEngine': 42}
          : pack(),
    );
    expect(find.textContaining('Para usar la IA 42'), findsOneWidget);
    expect(find.text('Descargar IA'), findsNothing);
    expect(find.text('Acceso privado'), findsNothing);
    expect(find.text('Instalar desde un ZIP'), findsOneWidget);
  });
  for (final state in ['offline', 'same', 'older']) {
    testWidgets('IA instalada sigue disponible si el catálogo indica $state', (
      t,
    ) async {
      bridge.defaultBinaryMessenger.setMockMethodCallHandler(engine, reply);
      await start(t, (c) async {
        if (c.method == 'checkModel') {
          if (state == 'offline') throw PlatformException(code: 'io');
          return pack(version: state == 'older' ? 1 : 2);
        }
        return pack(ready: true, version: 2);
      });
      expect(find.text('En este dispositivo'), findsOneWidget);
      await t.tap(find.byType(PopupMenuButton<String>));
      await t.pumpAndSettle();
      await tap(t, 'Gestionar modelo');
      expect(find.text('Actualizar IA'), findsNothing);
      expect(find.text('Abrir asistente'), findsOneWidget);
      expect(
        find.textContaining('última versión'),
        state == 'same' ? findsOneWidget : findsNothing,
      );
    });
  }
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
    await tap(t, 'Descargar IA', wait: false);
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
