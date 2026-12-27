import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'i18n.dart';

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
              ? tr(
                  'Activa el micrófono para grabar una nota.',
                  'Turn on the microphone to record a note.',
                )
              : name == 'camera'
              ? tr(
                  'La cámara está desactivada. Puedes elegir una foto o activar el permiso en Ajustes.',
                  'The camera is turned off. You can choose a photo or turn on the permission in Settings.',
                )
              : tr(
                  'Activa el permiso de calendario para continuar.',
                  'Turn on the calendar permission to continue.',
                ),
        ),
        action: SnackBarAction(
          label: tr('Ajustes', 'Settings'),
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
          title: Text(tr('Elegir una foto', 'Choose a photo')),
          content: Text(
            tr(
                  'Android te permitirá elegir una imagen. LifeQuest solo recibirá esa foto. ',
                  'Android will let you choose an image. LifeQuest will only receive that photo. ',
                ) +
                (avatar
                    ? (online
                          ? tr(
                              'Se enviará el recorte a tu perfil. La copia para editar se queda en este dispositivo.',
                              'The crop will be sent to your profile. The editing copy stays on this device.',
                            )
                          : tr(
                              'Se guardará en tu perfil del teléfono.',
                              'It will be saved in your profile on the phone.',
                            ))
                    : tr(
                        'Se adjuntará a esta nota.',
                        'It will be attached to this note.',
                      )),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(tr('Cancelar', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(tr('Abrir galería', 'Open gallery')),
            ),
          ],
        ),
      ) ??
      false;
}
