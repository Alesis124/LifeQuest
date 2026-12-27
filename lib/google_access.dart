import 'a11y.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'phone.dart';
import 'lifequest_firebase.dart';
import 'i18n.dart';

/// The native plug-in maps several ApiException status codes to sign_in_failed.
/// Report only a recognized numeric code. Never display raw platform messages.
typedef GoogleIssue = ({String message, String code, bool configuration});

GoogleIssue? googleIssue(Object e) {
  GoogleIssue info(String message, String code, [bool setup = false]) =>
      (message: message, code: code, configuration: setup);
  if (e is FirebaseAuthException) {
    return switch (e.code) {
      'operation-not-allowed' => info(
        tr(
          'Google está desactivado como método de acceso en Firebase.',
          'Google is turned off as a sign-in method in Firebase.',
        ),
        'operation-not-allowed',
        true,
      ),
      'invalid-credential' ||
      'invalid-oauth-client-id' ||
      'invalid-oauth-provider' => info(
        tr(
          'Firebase no ha aceptado la credencial de Google. Comprueba el cliente web del proyecto.',
          'Firebase did not accept the Google credential. Check the project\'s web client.',
        ),
        e.code,
        true,
      ),
      'app-not-authorized' ||
      'invalid-api-key' ||
      'unauthorized-domain' => info(
        tr(
          'Firebase no autoriza esta aplicación. Revisa la configuración del proyecto.',
          'Firebase does not authorize this app. Check the project settings.',
        ),
        e.code,
        true,
      ),
      'network-request-failed' => info(
        tr(
          'No se pudo conectar con Firebase. Comprueba tu conexión e inténtalo de nuevo.',
          'Could not connect to Firebase. Check your connection and try again.',
        ),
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
      tr(
        'Google no tiene conexión. Revisa la red y vuelve a intentarlo.',
        'Google has no connection. Check the network and try again.',
      ),
      '7',
    );
  if (e.code == 'missing_google_id_token')
    return info(
      tr(
        'No se recibió el identificador de Google. Comprueba el cliente web de Firebase.',
        'The Google identifier was not received. Check the Firebase web client.',
      ),
      'id-token',
      true,
    );
  if (e.code != 'sign_in_failed' && status == null) return null;
  return switch (status) {
    10 => info(
      tr(
        'Google detectó un problema de configuración (10). Comprueba la firma de esta instalación y el cliente de Google.',
        'Google found a configuration problem (10). Check the signature of this installation and the Google client.',
      ),
      '10',
      true,
    ),
    12500 => info(
      tr(
        'Google no pudo completar el acceso (12500). Prueba de nuevo y, si persiste, revisa la configuración.',
        'Google could not complete sign-in (12500). Try again and, if it keeps happening, check the configuration.',
      ),
      '12500',
      true,
    ),
    12502 => info(
      tr(
        'Ya hay una solicitud de Google en curso. Termínala antes de volver a intentarlo.',
        'There is already a Google request in progress. Finish it before trying again.',
      ),
      '12502',
    ),
    4 || 5 => info(
      tr(
        'Vuelve a elegir tu cuenta de Google y comprueba que esté disponible en el móvil.',
        'Choose your Google account again and make sure it is available on the phone.',
      ),
      status.toString(),
    ),
    8 || 14 || 15 || 17 || 18 => info(
      tr(
        'Google Play no pudo completar el acceso. Revisa la conexión y vuelve a intentarlo.',
        'Google Play could not complete sign-in. Check the connection and try again.',
      ),
      status.toString(),
    ),
    _ => info(
      tr(
        'Google no pudo iniciar sesión. Inténtalo otra vez o consulta los detalles de esta instalación.',
        'Google could not sign in. Try again or see the details of this installation.',
      ),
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
        () => failure = tr(
          'Abre la consola de Firebase en tu ordenador y selecciona lifequest-alesis.',
          'Open the Firebase console on your computer and select lifequest-alesis.',
        ),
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
          () => failure = tr(
            'Selecciona la huella para copiarla manualmente.',
            'Select the fingerprint to copy it manually.',
          ),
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
                          tr('Acceso con Google', 'Google sign-in'),
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: tr('Cerrar', 'Close'),
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  if (widget.issue != null) ...[
                    Text(widget.issue!.message),
                    const SizedBox(height: 8),
                    Text(
                      tr('Código · ', 'Code · ') + widget.issue!.code,
                      style: theme.textTheme.labelLarge,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    tr('Proyecto · ', 'Project · ') + androidFirebase.projectId,
                  ),
                  if (snapshot.data != null)
                    SelectableText(
                      (snapshot.data?['package'] ?? '') +
                          ' · ' +
                          (snapshot.data?['version'] ?? ''),
                    ),
                  const SizedBox(height: 16),
                  Text(
                    tr(
                      'Huella SHA-1 de esta instalación',
                      'SHA-1 fingerprint of this installation',
                    ),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  if (snapshot.connectionState != ConnectionState.done)
                    const LoadingBar()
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
                      label: Text(
                        copied
                            ? tr('Huella copiada', 'Fingerprint copied')
                            : tr('Copiar SHA-1', 'Copy SHA-1'),
                      ),
                      icon: Icon(
                        copied ? Icons.check_rounded : Icons.copy_rounded,
                      ),
                    ),
                  ] else
                    Text(
                      tr(
                        'No se ha podido leer la firma. Puedes comprobarla con el asistente de Windows.',
                        'Could not read the signature. You can check it with the Windows assistant.',
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text(
                    tr('Si administras LifeQuest', 'If you manage LifeQuest'),
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr(
                      'Selecciona la aplicación Android en Firebase. Comprueba que esta huella esté registrada y que Google esté habilitado en Authentication. Después vuelve aquí y reintenta el acceso.',
                      'Select the Android app in Firebase. Check that this fingerprint is registered and that Google is enabled in Authentication. Then come back and try signing in again.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => open('app'),
                    icon: const Icon(Icons.open_in_new),
                    label: Text(
                      tr(
                        'Revisar huellas en Firebase',
                        'Check fingerprints in Firebase',
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => open('providers'),
                    child: Text(
                      tr('Ver métodos de acceso', 'See sign-in methods'),
                    ),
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
