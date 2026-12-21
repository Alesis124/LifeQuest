import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lifequest/account.dart' show LoginPage, loginError;
import 'package:lifequest/google_access.dart';
import 'package:lifequest/phone.dart' show phone;
import 'package:lifequest/spark.dart';
import 'package:lifequest/style.dart';
import 'package:lifequest/motion.dart';

void main() {
  PlatformException android(int n) => PlatformException(
    code: 'sign_in_failed',
    message:
        'com.google.android.gms.common.api.ApiException: $n: contact private@example.invalid',
    details: 'not-a-token',
  );
  test('El fallo genérico no se atribuye siempre al certificado', () {
    expect(googleIssue(android(10))!.configuration, isTrue);
    expect(googleIssue(android(10))!.code, '10');
    expect(googleIssue(android(12500))!.code, '12500');
    expect(googleIssue(android(8))!.configuration, isFalse);
    expect(googleIssue(android(7))!.message, contains('conexión'));
    expect(
      googleIssue(PlatformException(code: 'network_error'))!.message,
      contains('conexión'),
    );
    expect(googleIssue(android(12501))!.message, isEmpty);
    expect(
      googleIssue(PlatformException(code: 'sign_in_canceled'))!.message,
      isEmpty,
    );
    expect(
      googleIssue(PlatformException(code: 'sign_in_failed'))!.message,
      isNot(contains('firma')),
    );
    expect(loginError(android(10)), isNot(contains('private@')));
    expect(loginError(android(10)), isNot(contains('not-a-token')));
  });
  test(
    'Firebase separa proveedor desactivado, cuenta y credencial de Google',
    () {
      final failure = FirebaseAuthException(code: 'invalid-credential');
      expect(loginError(failure), contains('contraseña'));
      expect(googleIssue(failure)!.message, contains('credencial'));
      expect(
        googleIssue(
          FirebaseAuthException(code: 'operation-not-allowed'),
        )!.message,
        contains('desactivado'),
      );
      expect(
        googleIssue(
          FirebaseAuthException(code: 'network-request-failed'),
        )!.configuration,
        isFalse,
      );
      expect(
        googleIssue(
          FirebaseAuthException(
            code: 'account-exists-with-different-credential',
          ),
        ),
        isNull,
      );
    },
  );
  testWidgets(
    'Ayuda en el acceso lee el certificado local y solo copia la huella al pedirlo',
    (t) async {
      const sha = 'AA:01:02:03:04:05:06:07:08:09:10:11:12:13:14:15:16:17:18:19';
      final messenger = t.binding.defaultBinaryMessenger;
      String? copied;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(phone, (call) async {
        calls.add(call.method);
        if (call.method == 'googleSignature')
          return {
            'sha1': sha,
            'package': 'es.alesis.lifequest',
            'version': '0.9.5',
          };
        if (call.method == 'googleSettings') {
          expect(call.arguments, 'app');
          return true;
        }
        throw MissingPluginException();
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(phone, null);
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 680);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          theme: lifeTheme(),
          home: LoginPage(guest: () {}),
        ),
      );
      await t.pumpAndSettle();
      expect(calls, isEmpty);
      final help = find.text('¿Problemas con Google?');
      await t.ensureVisible(help);
      await t.pumpAndSettle();
      await t.tap(help);
      await t.pumpAndSettle();
      expect(calls, ['googleSignature']);
      expect(copied, isNull);
      expect(find.text(sha), findsOneWidget);
      final copy = find.text('Copiar SHA-1');
      await t.ensureVisible(copy);
      await t.pumpAndSettle();
      await t.tap(copy);
      await t.pumpAndSettle();
      expect(copied, sha);
      expect(find.text('Huella copiada'), findsOneWidget);
      final link = find.text('Revisar huellas en Firebase');
      await t.ensureVisible(link);
      await t.pumpAndSettle();
      await t.tap(link);
      await t.pumpAndSettle();
      expect(calls, ['googleSignature', 'googleSettings']);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'No inventa una firma si el sistema no tiene disponible la información',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          theme: lifeTheme(),
          home: const Scaffold(body: GoogleDetails()),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Copiar SHA-1'), findsNothing);
      expect(
        find.textContaining('No se ha podido leer la firma'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'Reducir movimiento deja la misión, el calendario y la llama sin transiciones',
    (t) async {
      Widget sample(int n) => MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: Column(
              children: [
                Pulse(value: n, burst: true, child: const Icon(Icons.check)),
                MonthMotion(month: n, child: const Text('Mes')),
                LiveFlame(days: n, lit: true, event: n),
              ],
            ),
          ),
        ),
      );
      await t.pumpWidget(sample(1));
      await t.pumpAndSettle();
      await t.pumpWidget(sample(2));
      await t.pump();
      expect(t.binding.hasScheduledFrame, isFalse);
      expect(t.takeException(), isNull);
    },
  );
}
