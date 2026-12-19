import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const phone = MethodChannel('es.alesis.lifequest/phone');
bool get androidPhone =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

Future<bool> permit(BuildContext context, String name) async {
  if (!androidPhone) return false;
  final ok = await phone.invokeMethod<bool>('permission', name) == true;
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          name == 'mic'
              ? 'Activa el micrófono para grabar una nota.'
              : 'Activa el permiso de calendario para continuar.',
        ),
        action: SnackBarAction(
          label: 'Ajustes',
          onPressed: () => phone.invokeMethod('settings'),
        ),
      ),
    );
  }
  return ok;
}
