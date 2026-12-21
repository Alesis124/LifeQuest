import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'phone.dart';
import 'lifequest_firebase.dart';

/// The native plug-in maps several ApiException status codes to sign_in_failed.
/// Report only a recognized numeric code. Never display raw platform messages.
typedef GoogleIssue = ({String message, String code, bool configuration});

GoogleIssue? googleIssue(Object e) {
  GoogleIssue info(String message, String code, [bool setup = false]) =>
      (message: message, code: code, configuration: setup);
  if (e is FirebaseAuthException) {
    return switch (e.code) {
      'operation-not-allowed' => info(
        'Google está desactivado como método de acceso en Firebase.',
        'operation-not-allowed',
        true,
      ),
      'invalid-credential' ||
      'invalid-oauth-client-id' ||
      'invalid-oauth-provider' => info(
        'Firebase no ha aceptado la credencial de Google. Comprueba el cliente web del proyecto.',
        e.code,
        true,
      ),
      'app-not-authorized' ||
      'invalid-api-key' ||
      'unauthorized-domain' => info(
        'Firebase no autoriza esta aplicación. Revisa la configuración del proyecto.',
        e.code,
        true,
      ),
      'network-request-failed' => info(
        'No se pudo conectar con Firebase. Comprueba tu conexión e inténtalo de nuevo.',
        e.code,
      ),
      _ => null,
    };
  }
  if (e is! PlatformException) return null;
  final message = e.message ?? '';
  final status = int.tryParse(
    RegExp(
          r'(?:ApiException:\s*|statusCode[=:]\s*|^\s*)(\d{1,5})(?=\s*:|\b)',
          caseSensitive: false,
        ).firstMatch(message)?.group(1) ??
        '',
  );
  if (e.code == 'sign_in_canceled' ||
      e.code == 'sign_in_cancelled' ||
      status == 12501 ||
      status == 16)
    return info('', 'cancelled');
  if (e.code == 'network_error' || status == 7)
    return info(
      'Google no tiene conexión. Revisa la red y vuelve a intentarlo.',
      '7',
    );
  if (e.code == 'missing_google_id_token')
    return info(
      'No se recibió el identificador de Google. Comprueba el cliente web de Firebase.',
      'id-token',
      true,
    );
  if (e.code != 'sign_in_failed' && status == null) return null;
  return switch (status) {
    10 => info(
      'Google detectó un problema de configuración (10). Comprueba la firma de esta instalación y el cliente de Google.',
      '10',
      true,
    ),
    12500 => info(
      'Google no pudo completar el acceso (12500). Prueba de nuevo y, si persiste, revisa la configuración.',
      '12500',
      true,
    ),
    12502 => info(
      'Ya hay una solicitud de Google en curso. Termínala antes de volver a intentarlo.',
      '12502',
    ),
    4 || 5 => info(
      'Vuelve a elegir tu cuenta de Google y comprueba que esté disponible en el móvil.',
      status.toString(),
    ),
    8 || 14 || 15 || 17 || 18 => info(
      'Google Play no pudo completar el acceso. Revisa la conexión y vuelve a intentarlo.',
      status.toString(),
    ),
    _ => info(
      'Google no pudo iniciar sesión. Inténtalo otra vez o consulta los detalles de esta instalación.',
      status?.toString() ?? 'sign_in_failed',
      true,
    ),
  };
}

Future<OAuthCredential?> googleCredential() async {
  final account = await googleClient().signIn();
  if (account == null) return null;
  final token = await account.authentication;
  if (token.idToken == null || token.idToken!.isEmpty) {
    throw PlatformException(code: 'missing_google_id_token');
  }
  return GoogleAuthProvider.credential(
    idToken: token.idToken,
    accessToken: token.accessToken,
  );
}

Future<void> showGoogleDetails(BuildContext context, [GoogleIssue? issue]) =>
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => GoogleDetails(issue: issue),
    );

class GoogleDetails extends StatefulWidget {
  final GoogleIssue? issue;
  const GoogleDetails({super.key, this.issue});
  @override
  State<GoogleDetails> createState() => _GoogleDetailsState();
}

class _GoogleDetailsState extends State<GoogleDetails> {
  late final Future<Map<String, String>?> details = phone
      .invokeMapMethod<String, String>('googleSignature')
      .timeout(const Duration(seconds: 5), onTimeout: () => null);
  bool copied = false;
  String? failure;

  Future<void> open(String section) async {
    try {
      if (await phone.invokeMethod<bool>('googleSettings', section) == true)
        return;
    } catch (_) {}
    if (mounted)
      setState(
        () => failure =
            'Abre la consola de Firebase en tu ordenador y selecciona lifequest-alesis.',
      );
  }

  Future<void> copy(String value) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (mounted)
        setState(() {
          copied = true;
          failure = null;
        });
    } catch (_) {
      if (mounted)
        setState(
          () => failure = 'Selecciona la huella para copiarla manualmente.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: FractionallySizedBox(
        widthFactor: 1,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: FutureBuilder<Map<String, String>?>(
            future: details,
            builder: (context, snapshot) {
              final sha = snapshot.data?['sha1'] ?? '';
              final ready = RegExp(
                r'^(?:[0-9A-F]{2}:){19}[0-9A-F]{2}$',
              ).hasMatch(sha);
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Acceso con Google',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cerrar',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  if (widget.issue != null) ...[
                    Text(widget.issue!.message),
                    const SizedBox(height: 8),
                    Text(
                      'Código · ' + widget.issue!.code,
                      style: theme.textTheme.labelLarge,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text('Proyecto · ' + androidFirebase.projectId),
                  if (snapshot.data != null)
                    SelectableText(
                      (snapshot.data?['package'] ?? '') +
                          ' · ' +
                          (snapshot.data?['version'] ?? ''),
                    ),
                  const SizedBox(height: 16),
                  Text(
                    'Huella SHA-1 de esta instalación',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  if (snapshot.connectionState != ConnectionState.done)
                    const LinearProgressIndicator()
                  else if (ready) ...[
                    SelectableText(
                      sha,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 15,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.tonalIcon(
                      onPressed: () => copy(sha),
                      label: Text(copied ? 'Huella copiada' : 'Copiar SHA-1'),
                      icon: Icon(
                        copied ? Icons.check_rounded : Icons.copy_rounded,
                      ),
                    ),
                  ] else
                    const Text(
                      'No se ha podido leer la firma. Puedes comprobarla con el asistente de Windows.',
                    ),
                  const SizedBox(height: 16),
                  Text(
                    'Si administras LifeQuest',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Selecciona la aplicación Android en Firebase. Comprueba que esta huella esté registrada y que Google esté habilitado en Authentication. Después vuelve aquí y reintenta el acceso.',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => open('app'),
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Revisar huellas en Firebase'),
                  ),
                  TextButton(
                    onPressed: () => open('providers'),
                    child: const Text('Ver métodos de acceso'),
                  ),
                  if (failure != null) Text(failure!),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
