import 'a11y.dart';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;

import 'api.dart';
import 'session.dart';
import 'avatar_edit.dart';
export 'avatar_edit.dart'
    show PreparedAvatar, AvatarFraming, AvatarEdit, AvatarArchive;
import 'photo_colors.dart';
import 'phone.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'i18n.dart';

enum _PhotoAction { pick, edit, remove }

class ProfilePhoto extends StatefulWidget {
  final double radius;
  final String? name;
  final bool editable;
  final bool quickEdit;
  final SharedPreferences? localStore;
  final Color? frameColor;
  const ProfilePhoto({
    super.key,
    this.radius = 44,
    this.name,
    this.editable = false,
    this.quickEdit = false,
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
              Text(
                tr('Foto de perfil', 'Profile photo'),
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                widget.localStore != null
                    ? tr(
                        'La foto y el encuadre se guardan en este dispositivo.',
                        'The photo and framing are stored on this device.',
                      )
                    : tr(
                        'Solo se sube el recorte. La copia para editar se guarda en este dispositivo.',
                        'Only the crop is uploaded. The editable copy stays on this device.',
                      ),
              ),
              const SizedBox(height: 12),
              if (cameraAvailable)
                ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: Text(tr('Hacer una foto', 'Take a photo')),
                  subtitle: Text(
                    tr(
                      'Usar la cámara para tu foto de perfil.',
                      'Use the camera for your profile photo.',
                    ),
                  ),
                  onTap: () => Navigator.pop(ctx, ImageSource.camera),
                ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(
                  cameraAvailable
                      ? tr('Elegir de la galería', 'Choose from gallery')
                      : tr('Elegir imagen', 'Choose image'),
                ),
                subtitle: Text(
                  tr(
                    'Acceso solo a la foto que elijas.',
                    'Access only to the photo you choose.',
                  ),
                ),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(tr('Cancelar', 'Cancel')),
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

  Future<AvatarEdit?> _pick() async {
    final source = await chooseSource();
    if (source == null || !mounted) return null;
    final allowed = await authorizePhoto(
      context,
      source,
      avatar: true,
      online: widget.localStore == null,
    );
    if (!allowed || !mounted) return null;
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 2048,
      maxHeight: 2048,
      imageQuality: 90,
      requestFullMetadata: false,
    );
    if (file == null || !mounted) return null;
    if (await file.length() > 12000000) {
      notify(
        tr(
          'La foto supera los 12 MB. Elige otra imagen.',
          'The photo is over 12 MB. Choose another image.',
        ),
      );
      return null;
    }
    return AvatarEdit(
      await compute(prepareAvatarImage, await file.readAsBytes()),
    );
  }

  Future<bool> _confirmRemoval() async =>
      (await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            tr('¿Eliminar la foto de perfil?', 'Delete the profile photo?'),
          ),
          content: Text(
            tr(
              'También se borrará la copia para editar en este dispositivo. La foto de tu galería se conserva.',
              'The editable copy on this device will also be deleted. The photo in your gallery is kept.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('Cancelar', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('Eliminar', 'Delete')),
            ),
          ],
        ),
      )) ==
      true;

  Future<AvatarEdit> _restore(AvatarArchive archive, Map current) async {
    final published = current['avatar_base64'] as String;
    try {
      final saved = await archive.load(
        published,
        updated: current['updated_at'] as String?,
      );
      if (saved != null) return saved;
    } catch (e) {
      debugPrint('LifeQuest photo archive: ${e.runtimeType}');
    }
    // Old versions and other devices only supply the published square.
    final previous = await compute(prepareAvatarImage, base64Decode(published));
    return AvatarEdit(previous, fromCrop: true);
  }

  Future<void> change(_PhotoAction action) async {
    if (busy || widget.name != null) return;
    final store = widget.localStore;
    final uid = store == null ? LifeSession.current?.uid : null;
    if (store == null && uid == null) {
      notify(
        tr(
          'Vuelve a iniciar sesión para editar la foto.',
          'Sign in again to edit the photo.',
        ),
      );
      return;
    }
    final archive = AvatarArchive.forProfile(uid);
    bool active() =>
        mounted &&
        widget.localStore == store &&
        widget.name == null &&
        (store != null || LifeSession.current?.uid == uid);
    setState(() => busy = true);
    try {
      AvatarEdit? pending;
      String? value;
      if (action == _PhotoAction.remove) {
        if (!await _confirmRemoval() || !active()) return;
      } else {
        AvatarEdit? candidate;
        if (action == _PhotoAction.edit) {
          final current = await photo as Map;
          if (!active()) return;
          candidate = await _restore(archive, current);
        } else {
          candidate = await _pick();
        }
        while (candidate != null && active()) {
          final selected = candidate;
          var framing = selected.framing;
          var replace = false;
          value = await Navigator.of(context).push<String?>(
            MaterialPageRoute(
              fullscreenDialog: true,
              builder: (_) => AvatarCropPage(
                prepared: selected.image,
                initial: selected.framing,
                editing: action == _PhotoAction.edit,
                limited: selected.fromCrop,
                onReplace: () => replace = true,
                onConfirmed: (view) => framing = view,
              ),
            ),
          );
          if (!active()) return;
          if (replace) {
            action = _PhotoAction.pick;
            candidate = await _pick();
            continue;
          }
          if (value == null) return;
          if (action == _PhotoAction.edit &&
              framing.turns == selected.framing.turns &&
              framing.scale == selected.framing.scale &&
              framing.offset == selected.framing.offset)
            return;
          pending = AvatarEdit(
            selected.image,
            framing: framing,
            fromCrop: selected.fromCrop,
          );
          break;
        }
        if (pending == null || value == null) return;
      }
      if (!active()) return;

      // Preserve the last confirmed edit if the picker is cancelled, the
      // account changes or the API refuses to publish the new crop.
      if (store == null) {
        await api(
          '/avatar',
          method: 'PUT',
          body: {'avatar_base64': value},
          expectedUser: uid,
        );
      } else {
        final ok = value == null
            ? await store.remove(localKey)
            : await store.setString(localKey, value);
        if (!ok) throw StateError('Storage');
      }

      Map updated = {'avatar_base64': value};
      String? warning;
      try {
        if (pending == null) {
          await archive.clear();
        } else {
          if (store == null) {
            updated = await api('/avatar', expectedUser: uid) as Map;
          }
          final published = updated['avatar_base64'];
          if (published is! String || published.isEmpty)
            throw StateError('Photo unavailable');
          await archive.save(
            pending,
            published,
            updated: updated['updated_at'] as String?,
          );
        }
      } catch (e) {
        debugPrint('LifeQuest photo storage: ${e.runtimeType}');
        warning = pending == null
            ? tr(
                'Foto eliminada del perfil. No se pudo borrar la copia de este dispositivo.',
                'Photo removed from the profile. The copy on this device could not be deleted.',
              )
            : tr(
                'Foto guardada. No se pudo guardar la copia para volver a editarla en este dispositivo.',
                'Photo saved. The editable copy could not be saved on this device.',
              );
      }
      if (active()) {
        setState(() => photo = Future.value(updated));
        notify(
          warning ??
              (value == null
                  ? tr('Foto eliminada', 'Photo deleted')
                  : tr('Foto de perfil guardada', 'Profile photo saved')),
        );
      }
    } on PlatformException catch (e) {
      notify(
        e.code.contains('access') || e.code.contains('permission')
            ? tr(
                'No se ha autorizado el acceso. Revisa los permisos en Ajustes.',
                'Access was not allowed. Check permissions in Settings.',
              )
            : tr(
                'No se pudo abrir la cámara o el selector de fotos.',
                'Could not open the camera or the photo picker.',
              ),
      );
    } on FormatException {
      notify(
        tr(
          'No se pudo leer la imagen. Prueba a elegir otra foto.',
          'Could not read the image. Try another photo.',
        ),
      );
    } catch (e) {
      notify(
        isConnectionError(e)
            ? tr(
                'No se pudo confirmar la foto. Comprueba tu conexión y vuelve a abrir el perfil.',
                'Could not confirm the photo. Check your connection and reopen the profile.',
              )
            : apiErrorMessage(e),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
    future: photo,
    builder: (context, s) {
      final value = s.data is Map ? s.data['avatar_base64'] : null;
      final shared = widget.name != null && s.data is Map
          ? ringColor(s.data['avatarRing'])
          : null;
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
      final canEdit =
          widget.name == null &&
          !busy &&
          s.connectionState == ConnectionState.done;
      final hasPhoto = value is String && value.isNotEmpty;
      if (!widget.editable) {
        final framed = Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              width: 2.5,
              color:
                  widget.frameColor ??
                  shared ??
                  Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: avatar,
        );
        if (!widget.quickEdit || widget.name != null) return framed;
        final cs = Theme.of(context).colorScheme;
        final label = s.hasError
            ? tr('Recargar foto', 'Reload photo')
            : hasPhoto
            ? tr('Editar foto de perfil', 'Edit profile photo')
            : tr('Cambiar foto', 'Change photo');
        return Tooltip(
          message: label,
          child: Semantics(
            button: true,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: !canEdit
                  ? null
                  : () {
                      if (s.hasError) {
                        setState(() => photo = fetch());
                        return;
                      }
                      change(hasPhoto ? _PhotoAction.edit : _PhotoAction.pick);
                    },
              child: Stack(
                children: [
                  framed,
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: cs.primary,
                        border: Border.all(color: cs.surface, width: 2),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: busy
                            ? SizedBox.square(
                                dimension: 14,
                                child: CircularProgressIndicator(
                                  semanticsLabel: tr('Cargando', 'Loading'),
                                  strokeWidth: 2,
                                  color: cs.onPrimary,
                                ),
                              )
                            : Icon(
                                s.hasError
                                    ? Icons.refresh
                                    : Icons.edit_outlined,
                                color: cs.onPrimary,
                                size: 14,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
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
          if (busy) const LoadingBar(),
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
              label: Text(tr('Recargar foto', 'Reload photo')),
            ),
          if (hasPhoto)
            FilledButton.tonalIcon(
              onPressed: canEdit && !s.hasError
                  ? () => change(_PhotoAction.edit)
                  : null,
              icon: const Icon(Icons.crop_rotate_outlined),
              label: Text(tr('Editar foto de perfil', 'Edit profile photo')),
            ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              TextButton(
                onPressed: busy ? null : () => change(_PhotoAction.pick),
                child: Text(tr('Cambiar foto', 'Change photo')),
              ),
              if (hasPhoto)
                TextButton(
                  onPressed: busy ? null : () => change(_PhotoAction.remove),
                  child: Text(tr('Eliminar foto', 'Delete photo')),
                ),
            ],
          ),
        ],
      );
    },
  );
}

class AvatarCropRequest {
  final Uint8List bytes;
  final int quarterTurns;
  final double left;
  final double top;
  final double side;
  const AvatarCropRequest({
    required this.bytes,
    required this.quarterTurns,
    required this.left,
    required this.top,
    required this.side,
  });
}

PreparedAvatar prepareAvatarImage(Uint8List rawBytes) {
  final decoded = img.decodeImage(rawBytes, frame: 0);
  if (decoded == null)
    throw FormatException(tr('Imagen no admitida', 'Unsupported image'));
  if (decoded.width * decoded.height > 16000000)
    throw FormatException(tr('Foto demasiado grande', 'Photo too large'));
  var baked = img.bakeOrientation(decoded);
  baked.exif = img.ExifData();
  if (math.max(baked.width, baked.height) > 2048) {
    baked = img.copyResize(
      baked,
      width: baked.width >= baked.height ? 2048 : null,
      height: baked.width < baked.height ? 2048 : null,
      interpolation: img.Interpolation.average,
    );
  }
  final jpg = Uint8List.fromList(img.encodeJpg(baked, quality: 92));
  return PreparedAvatar(bytes: jpg, width: baked.width, height: baked.height);
}

Rect computeAvatarCropRect({
  required int imageWidth,
  required int imageHeight,
  required double cropSize,
  required double scale,
  required Offset offset,
}) {
  final baseScale = math.max(cropSize / imageWidth, cropSize / imageHeight);
  final totalScale = baseScale * scale;
  final centerX = imageWidth / 2.0 - offset.dx / totalScale;
  final centerY = imageHeight / 2.0 - offset.dy / totalScale;
  final side = cropSize / totalScale;
  return Rect.fromLTWH(centerX - side / 2.0, centerY - side / 2.0, side, side);
}

String cropAvatarBytes(AvatarCropRequest req) {
  var decoded = img.decodeImage(req.bytes, frame: 0);
  if (decoded == null)
    throw FormatException(tr('Imagen no admitida', 'Unsupported image'));
  final turns = req.quarterTurns % 4;
  if (turns != 0) {
    decoded = img.copyRotate(decoded, angle: turns * 90);
  }
  final maxSide = math.min(decoded.width, decoded.height);
  final side = req.side.round().clamp(1, maxSide);
  final x = req.left.round().clamp(0, decoded.width - side);
  final y = req.top.round().clamp(0, decoded.height - side);
  final cropped = img.copyCrop(decoded, x: x, y: y, width: side, height: side);
  final resized = (cropped.width == 512 && cropped.height == 512)
      ? cropped
      : img.copyResize(
          cropped,
          width: 512,
          height: 512,
          interpolation: side > 512
              ? img.Interpolation.average
              : img.Interpolation.cubic,
        );
  return base64Encode(img.encodeJpg(resized, quality: 82));
}

class AvatarCropPage extends StatefulWidget {
  final PreparedAvatar prepared;
  final AvatarFraming initial;
  final ValueChanged<AvatarFraming>? onConfirmed;
  final bool editing, limited;
  final VoidCallback? onReplace;
  const AvatarCropPage({
    super.key,
    required this.prepared,
    this.initial = const AvatarFraming(),
    this.onConfirmed,
    this.onReplace,
    this.editing = false,
    this.limited = false,
  });

  @override
  State<AvatarCropPage> createState() => _AvatarCropPageState();
}

class _AvatarCropPageState extends State<AvatarCropPage> {
  late final ValueNotifier<AvatarFraming> _frame;
  late final Widget _image;
  double _startScale = 1;
  bool _saving = false, _showArrows = false;
  Offset _tap = Offset.zero;

  @override
  void initState() {
    super.initState();
    _frame = ValueNotifier(widget.initial.bounded(widget.prepared));
    _image = Image.memory(
      widget.prepared.bytes,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.low,
      gaplessPlayback: true,
      excludeFromSemantics: true,
    );
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  void _update(AvatarFraming next) {
    final last = _frame.value;
    if (_saving ||
        last.scale == next.scale &&
            last.offset == next.offset &&
            last.turns == next.turns)
      return;
    _frame.value = next;
    // The image listens to _frame at paint time. Only update the widgets
    // when the zoom control or visibility of Reset has actually changed.
    if (last.scale != next.scale || last.modified != next.modified) {
      setState(() {});
    }
  }

  void _zoom(double value, [Offset focal = Offset.zero]) {
    _update(_frame.value.move(widget.prepared, zoom: value, focal: focal));
  }

  Future<void> _confirm() async {
    if (_saving) return;
    final view = _frame.value;
    final src = widget.prepared;
    setState(() => _saving = true);
    try {
      final rect = computeAvatarCropRect(
        imageWidth: view.turns.isOdd ? src.height : src.width,
        imageHeight: view.turns.isOdd ? src.width : src.height,
        cropSize: 1,
        scale: view.scale,
        offset: view.offset,
      );
      final encoded = await compute(
        cropAvatarBytes,
        AvatarCropRequest(
          bytes: src.bytes,
          quarterTurns: view.turns,
          left: rect.left,
          top: rect.top,
          side: rect.width,
        ),
      );
      if (!mounted) return;
      widget.onConfirmed?.call(view);
      Navigator.of(context).pop(encoded);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            tr('No se pudo recortar la imagen.', 'Could not crop the image.'),
          ),
        ),
      );
    }
  }

  Widget _canvas(Color color) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      if (size.isEmpty) return const SizedBox.shrink();
      final diameter = math.min(size.shortestSide * .82, 380.0);
      Offset relative(Offset p) => (p - size.center(Offset.zero)) / diameter;
      return Listener(
        onPointerSignal: (event) {
          if (event is PointerScrollEvent && !_saving) {
            _zoom(
              _frame.value.scale * math.exp(-event.scrollDelta.dy * .002),
              relative(event.localPosition),
            );
          }
        },
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            gestureSettings: const DeviceGestureSettings(touchSlop: 2),
          ),
          child: Semantics(
            image: true,
            label: tr('Vista previa de la foto', 'Photo preview'),
            child: GestureDetector(
              key: const ValueKey('avatar-viewport'),
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onDoubleTapDown: (d) => _tap = relative(d.localPosition),
              onDoubleTap: () => _zoom(_frame.value.scale > 1.05 ? 1 : 2, _tap),
              onScaleStart: (_) => _startScale = _frame.value.scale,
              onScaleUpdate: (details) {
                if (_saving || !details.scale.isFinite || details.scale <= 0)
                  return;
                final next = _frame.value.move(
                  widget.prepared,
                  zoom: _startScale * details.scale,
                  focal: relative(details.localFocalPoint),
                  delta: details.focalPointDelta / diameter,
                );
                _update(next);
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Flow(
                    delegate: _AvatarFlow(widget.prepared, _frame, diameter),
                    children: [_image],
                  ),
                  IgnorePointer(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _AvatarMaskPainter(
                          cropSize: diameter,
                          ringColor: color,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _arrows() => ValueListenableBuilder<AvatarFraming>(
    valueListenable: _frame,
    builder: (context, view, _) {
      Widget arrow(String label, IconData icon, Offset delta) {
        final next = view.move(
          widget.prepared,
          zoom: view.scale,
          focal: Offset.zero,
          delta: delta * .04,
        );
        return IconButton(
          tooltip: tr('Mover foto $label', 'Move photo $label'),
          color: Colors.white,
          disabledColor: Colors.white38,
          onPressed: _saving || next.offset == view.offset
              ? null
              : () => _update(
                  _frame.value.move(
                    widget.prepared,
                    zoom: _frame.value.scale,
                    focal: Offset.zero,
                    delta: delta * .04,
                  ),
                ),
          icon: Icon(icon),
        );
      }

      final x = (view.offset.dx * 100).round();
      final y = (view.offset.dy * 100).round();
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              x == 0 && y == 0
                  ? tr('Foto centrada', 'Photo centered')
                  : [
                      if (x != 0)
                        '${x.abs()} % ${x < 0 ? tr("a la izquierda", "to the left") : tr("a la derecha", "to the right")}',
                      if (y != 0)
                        '${y.abs()} % ${y < 0 ? tr("arriba", "up") : tr("abajo", "down")}',
                    ].join(', '),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              arrow(
                tr('a la izquierda', 'left'),
                Icons.arrow_back_rounded,
                const Offset(-1, 0),
              ),
              arrow(
                tr('hacia arriba', 'up'),
                Icons.arrow_upward_rounded,
                const Offset(0, -1),
              ),
              arrow(
                tr('hacia abajo', 'down'),
                Icons.arrow_downward_rounded,
                const Offset(0, 1),
              ),
              arrow(
                tr('a la derecha', 'right'),
                Icons.arrow_forward_rounded,
                const Offset(1, 0),
              ),
            ],
          ),
        ],
      );
    },
  );

  Widget _controls(BuildContext context) {
    final scale = _frame.value.scale;
    final canZoomIn = scale < AvatarFraming.maxScale;
    final info = widget.limited
        ? tr(
            'Solo queda el recorte en este dispositivo. Elige la original para recuperar los bordes.',
            'Only the crop is left on this device. Choose the original to recover the edges.',
          )
        : tr(
            'Arrastra para encuadrar. Pellizca o usa la barra para ampliar.',
            'Drag to frame. Pinch or use the bar to zoom.',
          );
    return ColoredBox(
      color: const Color(0xff13151a),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                info,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: Colors.white70),
              ),
              if (widget.limited && widget.onReplace != null)
                TextButton.icon(
                  onPressed: _saving
                      ? null
                      : () {
                          widget.onReplace!.call();
                          Navigator.pop(context);
                        },
                  icon: const Icon(Icons.image_outlined),
                  label: Text(tr('Elegir original', 'Choose original')),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  IconButton(
                    tooltip: tr('Alejar', 'Zoom out'),
                    color: Colors.white70,
                    onPressed: _saving || scale <= 1
                        ? null
                        : () => _zoom(scale - .35),
                    icon: const Icon(Icons.zoom_out),
                  ),
                  Expanded(
                    child: Semantics(
                      label: tr('Zoom de la foto', 'Photo zoom'),
                      child: Slider(
                        value: scale,
                        min: 1,
                        max: AvatarFraming.maxScale,
                        semanticFormatterCallback: (v) =>
                            '${(v * 100).round()} %',
                        onChanged: _saving ? null : _zoom,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: tr('Acercar', 'Zoom in'),
                    color: Colors.white70,
                    onPressed: _saving || !canZoomIn
                        ? null
                        : () => _zoom(scale + .35),
                    icon: const Icon(Icons.zoom_in),
                  ),
                ],
              ),
              if (_showArrows) _arrows(),
              const SizedBox(height: 6),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                    ),
                    onPressed: _saving
                        ? null
                        : () => _update(_frame.value.rotate(widget.prepared)),
                    icon: const Icon(Icons.rotate_right),
                    label: Text(tr('Girar', 'Rotate')),
                  ),
                  FilledButton.icon(
                    onPressed: _saving ? null : _confirm,
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check),
                    label: Text(
                      _saving
                          ? tr('Guardando…', 'Saving…')
                          : widget.editing
                          ? tr('Guardar cambios', 'Save changes')
                          : tr('Usar esta foto', 'Use this photo'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff0b0d12),
    appBar: AppBar(
      backgroundColor: const Color(0xff13151a),
      foregroundColor: Colors.white,
      leading: IconButton(
        tooltip: tr('Cancelar', 'Cancel'),
        onPressed: _saving ? null : () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close),
      ),
      title: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          widget.editing
              ? tr('Editar foto de perfil', 'Edit profile photo')
              : tr('Ajustar foto', 'Adjust photo'),
        ),
      ),
      actions: [
        IconButton(
          tooltip: _showArrows
              ? tr('Ocultar flechas', 'Hide arrows')
              : tr('Mover foto con flechas', 'Move photo with arrows'),
          isSelected: _showArrows,
          onPressed: _saving
              ? null
              : () => setState(() => _showArrows = !_showArrows),
          icon: const Icon(Icons.open_with_rounded),
        ),
        if (_frame.value.modified)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: _saving ? null : () => _update(const AvatarFraming()),
            child: Text(tr('Restablecer', 'Reset')),
          ),
      ],
    ),
    body: LayoutBuilder(
      builder: (context, constraints) {
        final side =
            constraints.maxWidth >= 600 &&
            constraints.maxWidth > constraints.maxHeight * 1.32;
        final photo = Expanded(
          child: _canvas(Theme.of(context).colorScheme.primary),
        );
        final controls = _controls(context);
        if (side) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              photo,
              SizedBox(
                width: math.min(354, constraints.maxWidth * .42),
                child: Center(child: controls),
              ),
            ],
          );
        }
        return Column(
          children: [
            photo,
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: constraints.maxHeight * .52,
              ),
              child: controls,
            ),
          ],
        );
      },
    ),
  );
}

/// The image always has the same layout. Panning only changes the matrix
/// used to paint it, leaving the clip, mask and buttons untouched.
class _AvatarFlow extends FlowDelegate {
  final PreparedAvatar source;
  final ValueNotifier<AvatarFraming> view;
  final double diameter;
  _AvatarFlow(this.source, this.view, this.diameter) : super(repaint: view);

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tightFor(
        width: source.width.toDouble(),
        height: source.height.toDouble(),
      );

  @override
  void paintChildren(FlowPaintingContext context) {
    final frame = view.value;
    final center = context.size.center(Offset.zero) + frame.offset * diameter;
    final s = diameter / math.min(source.width, source.height) * frame.scale;
    final matrix = Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..rotateZ(frame.turns * math.pi / 2)
      ..scaleByDouble(s, s, 1, 1)
      ..translateByDouble(-source.width / 2, -source.height / 2, 0, 1);
    context.paintChild(0, transform: matrix);
  }

  @override
  bool shouldRelayout(_AvatarFlow old) => source != old.source;
  @override
  bool shouldRepaint(_AvatarFlow old) =>
      source != old.source || view != old.view || diameter != old.diameter;
}

class _AvatarMaskPainter extends CustomPainter {
  final double cropSize;
  final Color ringColor;
  const _AvatarMaskPainter({required this.cropSize, required this.ringColor});

  @override
  bool shouldRepaint(_AvatarMaskPainter old) =>
      old.cropSize != cropSize || old.ringColor != ringColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final circleRect = Rect.fromCenter(
      center: center,
      width: cropSize,
      height: cropSize,
    );
    final scrim = Path()
      ..addRect(Offset.zero & size)
      ..addOval(circleRect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      scrim,
      Paint()..color = Colors.black.withValues(alpha: 0.62),
    );
    canvas.drawOval(
      circleRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = Colors.white.withValues(alpha: 0.9),
    );
    canvas.drawOval(
      circleRect.inflate(2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = ringColor.withValues(alpha: 0.55),
    );
  }
}
