import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'api.dart';
import 'phone.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ProfilePhoto extends StatefulWidget {
  final double radius;
  final String? name;
  final bool editable;
  final SharedPreferences? localStore;
  final Color? frameColor;
  const ProfilePhoto({
    super.key,
    this.radius = 44,
    this.name,
    this.editable = false,
    this.localStore,
    this.frameColor,
  });
  @override
  State<ProfilePhoto> createState() => _ProfilePhotoState();
}

class _ProfilePhotoState extends State<ProfilePhoto> {
  late Future<dynamic> photo;
  bool busy = false;
  static const localKey = 'lifequest-avatar-local-07';
  Future<dynamic> fetch() => widget.localStore != null
      ? Future.value({'avatar_base64': widget.localStore!.getString(localKey)})
      : api(
          widget.name == null
              ? '/avatar'
              : '/avatar/${Uri.encodeComponent(widget.name!)}',
        );
  @override
  void initState() {
    super.initState();
    photo = fetch();
  }

  @override
  void didUpdateWidget(ProfilePhoto old) {
    super.didUpdateWidget(old);
    if (old.name != widget.name || old.localStore != widget.localStore)
      photo = fetch();
  }

  bool get cameraAvailable =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  Future<ImageSource?> chooseSource() => showModalBottomSheet<ImageSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Foto de perfil', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                widget.localStore != null
                    ? 'La foto se guarda en este dispositivo. Elige una foto de perfil.'
                    : 'Elige una foto. Solo se subirá la imagen seleccionada.',
              ),
              const SizedBox(height: 12),
              if (cameraAvailable)
                ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: const Text('Hacer una foto'),
                  subtitle: const Text(
                    'Usar la cámara para tu foto de perfil.',
                  ),
                  onTap: () => Navigator.pop(ctx, ImageSource.camera),
                ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(
                  cameraAvailable ? 'Elegir de la galería' : 'Elegir imagen',
                ),
                subtitle: const Text('Acceso solo a la foto que elijas.'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  void notify(String text) {
    if (mounted)
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> change(bool remove) async {
    setState(() => busy = true);
    try {
      String? value;
      if (!remove) {
        final source = await chooseSource();
        if (source == null || !mounted) return;
        if (!await authorizePhoto(
              context,
              source,
              avatar: true,
              online: widget.localStore == null,
            ) ||
            !mounted)
          return;
        final file = await ImagePicker().pickImage(
          source: source,
          maxWidth: 1024,
          maxHeight: 1024,
          imageQuality: 85,
          requestFullMetadata: false,
        );
        if (file == null) return;
        if (await file.length() > 12000000)
          throw Exception('Imagen demasiado grande');
        final decoded = img.decodeImage(await file.readAsBytes(), frame: 0);
        if (decoded == null) throw Exception('Imagen no admitida');
        final square = img.copyResizeCropSquare(
          img.bakeOrientation(decoded),
          size: 512,
        );
        value = base64Encode(img.encodeJpg(square, quality: 82));
      }
      if (!mounted) return;
      final store = widget.localStore;
      if (store == null) {
        await api('/avatar', method: 'PUT', body: {'avatar_base64': value});
      } else {
        final ok = value == null
            ? await store.remove(localKey)
            : await store.setString(localKey, value);
        if (!ok) throw StateError('Storage');
      }
      if (mounted) {
        final updated = fetch();
        setState(() {
          photo = updated;
        });
        notify(remove ? 'Foto eliminada' : 'Foto de perfil guardada');
      }
    } on PlatformException catch (e) {
      debugPrint('LifeQuest photo picker: ${e.code}');
      notify(
        e.code.contains('access') || e.code.contains('permission')
            ? 'No se ha autorizado el acceso. Revisa los permisos en Ajustes.'
            : 'No se pudo abrir la cámara o el selector de fotos.',
      );
    } catch (e, stack) {
      debugPrint('LifeQuest avatar: ${e.runtimeType}');
      debugPrintStack(stackTrace: stack);
      notify(apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
    future: photo,
    builder: (context, s) {
      final value = s.data is Map ? s.data['avatar_base64'] : null;
      ImageProvider? image;
      if (value is String) {
        try {
          image = MemoryImage(base64Decode(value));
        } catch (_) {}
      }
      final avatar = CircleAvatar(
        radius: widget.radius,
        backgroundImage: image,
        child: image == null
            ? Icon(Icons.person_outline, size: widget.radius)
            : null,
      );
      if (!widget.editable)
        return Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              width: 2.5,
              color:
                  widget.frameColor ??
                  Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: avatar,
        );
      return Column(
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                width: 3,
                color: widget.frameColor ?? Colors.transparent,
              ),
            ),
            child: avatar,
          ),
          const SizedBox(height: 8),
          if (busy) const LinearProgressIndicator(),
          if (s.hasError)
            TextButton.icon(
              onPressed: busy
                  ? null
                  : () {
                      final retry = fetch();
                      setState(() {
                        photo = retry;
                      });
                    },
              icon: const Icon(Icons.refresh),
              label: const Text('Recargar foto'),
            ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              TextButton(
                onPressed: busy ? null : () => change(false),
                child: const Text('Cambiar foto'),
              ),
              if (value != null)
                TextButton(
                  onPressed: busy ? null : () => change(true),
                  child: const Text('Eliminar foto'),
                ),
            ],
          ),
        ],
      );
    },
  );
}
