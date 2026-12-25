import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const phone = MethodChannel('es.alesis.lifequest/phone');
// Sonidos, archivos, actualizaciones y lo que llega de otras apps.
const appChannel = MethodChannel('es.alesis.lifequest/phone/app');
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
              : name == 'camera'
              ? 'La cámara está desactivada. Puedes elegir una foto o activar el permiso en Ajustes.'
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

/// The system picker grants access to one image. Reading the entire library
/// would require a much broader permission.
Future<bool> authorizePhoto(
  BuildContext context,
  ImageSource source, {
  required bool avatar,
  bool online = false,
}) async {
  if (!androidPhone) return true;
  if (source == ImageSource.camera) return permit(context, 'camera');
  return await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          scrollable: true,
          icon: const Icon(Icons.photo_library_outlined),
          title: const Text('Elegir una foto'),
          content: Text(
            'Android te permitirá elegir una imagen. LifeQuest solo recibirá esa foto. ' +
                (avatar
                    ? (online
                          ? 'Se enviará el recorte a tu perfil. La copia para editar se queda en este dispositivo.'
                          : 'Se guardará en tu perfil del teléfono.')
                    : 'Se adjuntará a esta nota.'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Abrir galería'),
            ),
          ],
        ),
      ) ??
      false;
}
