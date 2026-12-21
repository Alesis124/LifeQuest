import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'api.dart';
import 'photo_colors.dart';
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
          maxWidth: 2048,
          maxHeight: 2048,
          imageQuality: 90,
          requestFullMetadata: false,
        );
        if (file == null) return;
        if (await file.length() > 12000000)
          throw Exception('Imagen demasiado grande');
        final rawBytes = await file.readAsBytes();
        final prepared = await compute(prepareAvatarImage, rawBytes);
        if (!mounted) return;
        final cropped = await Navigator.of(context).push<String?>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => AvatarCropPage(prepared: prepared),
          ),
        );
        if (cropped == null || !mounted) return;
        value = cropped;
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
      if (!widget.editable)
        return Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              width: 2.5,
              color:
                  widget.frameColor ?? shared ??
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

class PreparedAvatar {
  final Uint8List bytes;
  final int width;
  final int height;
  const PreparedAvatar({
    required this.bytes,
    required this.width,
    required this.height,
  });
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
  if (decoded == null) throw Exception('Imagen no admitida');
  final baked = img.bakeOrientation(decoded);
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
  if (decoded == null) throw Exception('Imagen no admitida');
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
  const AvatarCropPage({super.key, required this.prepared});

  @override
  State<AvatarCropPage> createState() => _AvatarCropPageState();
}

class _AvatarCropPageState extends State<AvatarCropPage> {
  static const double _maxScale = 4.0;

  double _scale = 1.0;
  double _startScale = 1.0;
  Offset _offset = Offset.zero;
  int _quarterTurns = 0;
  bool _saving = false;

  Offset? _lastFocalPoint;
  double _lastCropSize = 280.0;
  Size _lastViewportSize = const Size(360, 360);

  int get _imageWidth =>
      _quarterTurns.isOdd ? widget.prepared.height : widget.prepared.width;
  int get _imageHeight =>
      _quarterTurns.isOdd ? widget.prepared.width : widget.prepared.height;

  bool get _modified =>
      _scale > 1.001 || _offset != Offset.zero || _quarterTurns != 0;

  Offset _clampOffset(Offset candidate, double scale, double cropSize) {
    final baseScale = math.max(
      cropSize / _imageWidth,
      cropSize / _imageHeight,
    );
    final totalScale = baseScale * scale;
    final displayW = _imageWidth * totalScale;
    final displayH = _imageHeight * totalScale;
    final maxDx = math.max(0.0, (displayW - cropSize) / 2.0);
    final maxDy = math.max(0.0, (displayH - cropSize) / 2.0);
    return Offset(
      candidate.dx.clamp(-maxDx, maxDx),
      candidate.dy.clamp(-maxDy, maxDy),
    );
  }

  void _setScaleAroundCenter(double nextScale) {
    final clampedScale = nextScale.clamp(1.0, _maxScale);
    final ratio = clampedScale / _scale;
    setState(() {
      _offset = _clampOffset(_offset * ratio, clampedScale, _lastCropSize);
      _scale = clampedScale;
    });
  }

  void _rotate90() {
    setState(() {
      _quarterTurns = (_quarterTurns + 1) % 4;
      _offset = _clampOffset(
        Offset(-_offset.dy, _offset.dx),
        _scale,
        _lastCropSize,
      );
    });
  }

  void _reset() {
    setState(() {
      _scale = 1.0;
      _offset = Offset.zero;
      _quarterTurns = 0;
    });
  }

  void _toggleDoubleTapZoom() {
    if (_scale > 1.05) {
      setState(() {
        _scale = 1.0;
        _offset = Offset.zero;
      });
    } else {
      _setScaleAroundCenter(2.0);
    }
  }

  Future<void> _confirm() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final clamped = _clampOffset(_offset, _scale, _lastCropSize);
      final rect = computeAvatarCropRect(
        imageWidth: _imageWidth,
        imageHeight: _imageHeight,
        cropSize: _lastCropSize,
        scale: _scale,
        offset: clamped,
      );
      final encoded = await compute(
        cropAvatarBytes,
        AvatarCropRequest(
          bytes: widget.prepared.bytes,
          quarterTurns: _quarterTurns,
          left: rect.left,
          top: rect.top,
          side: rect.width,
        ),
      );
      if (mounted) Navigator.of(context).pop(encoded);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('No se pudo recortar la imagen.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: const Color(0xff0b0d12),
      appBar: AppBar(
        backgroundColor: const Color(0xff13151a),
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: 'Cancelar',
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close),
        ),
        title: const Text('Ajustar foto'),
        actions: [
          if (_modified)
            TextButton(
              onPressed: _saving ? null : _reset,
              child: const Text('Restablecer'),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final viewport = Size(
                  constraints.maxWidth,
                  constraints.maxHeight,
                );
                final cropSize = (math.min(viewport.width, viewport.height) * 0.82)
                    .clamp(120.0, 380.0);
                _lastCropSize = cropSize;
                _lastViewportSize = viewport;

                final baseScale = math.max(
                  cropSize / _imageWidth,
                  cropSize / _imageHeight,
                );
                final totalScale = baseScale * _scale;
                final displayW = _imageWidth * totalScale;
                final displayH = _imageHeight * totalScale;
                final clampedOffset = _clampOffset(_offset, _scale, cropSize);
                final cropCenter = Offset(
                  viewport.width / 2.0,
                  viewport.height / 2.0,
                );

                return Listener(
                  onPointerSignal: (event) {
                    if (event is PointerScrollEvent && !_saving) {
                      final delta = -event.scrollDelta.dy * 0.002;
                      if (delta != 0) {
                        _setScaleAroundCenter(_scale + delta);
                      }
                    }
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onDoubleTap: _saving ? null : _toggleDoubleTapZoom,
                    onScaleStart: _saving
                        ? null
                        : (details) {
                            _startScale = _scale;
                            _lastFocalPoint = details.localFocalPoint;
                          },
                    onScaleUpdate: _saving
                        ? null
                        : (details) {
                            final prevFocal =
                                _lastFocalPoint ?? details.localFocalPoint;
                            final currFocal = details.localFocalPoint;
                            _lastFocalPoint = currFocal;

                            final nextScale = (_startScale * details.scale)
                                .clamp(1.0, _maxScale);
                            final prevP = prevFocal - cropCenter;
                            final currP = currFocal - cropCenter;
                            final k = nextScale / _scale;
                            final nextOffset =
                                currP - (prevP - clampedOffset) * k;

                            setState(() {
                              _scale = nextScale;
                              _offset = _clampOffset(
                                nextOffset,
                                nextScale,
                                cropSize,
                              );
                            });
                          },
                    onScaleEnd: (_) {
                      _lastFocalPoint = null;
                    },
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRect(
                          child: Center(
                            child: Transform.translate(
                              offset: clampedOffset,
                              child: OverflowBox(
                                minWidth: displayW,
                                maxWidth: displayW,
                                minHeight: displayH,
                                maxHeight: displayH,
                                child: RotatedBox(
                                  quarterTurns: _quarterTurns,
                                  child: Image.memory(
                                    widget.prepared.bytes,
                                    fit: BoxFit.fill,
                                    gaplessPlayback: true,
                                    filterQuality: FilterQuality.medium,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        IgnorePointer(
                          child: CustomPaint(
                            size: _lastViewportSize,
                            painter: _AvatarMaskPainter(
                              cropSize: cropSize,
                              ringColor: cs.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            color: const Color(0xff13151a),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Arrastra y haz zoom para encuadrar tu foto',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: Colors.white70),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Alejar',
                        color: Colors.white70,
                        onPressed: _saving || _scale <= 1.001
                            ? null
                            : () => _setScaleAroundCenter(_scale - 0.35),
                        icon: const Icon(Icons.zoom_out),
                      ),
                      Expanded(
                        child: Slider(
                          value: _scale,
                          min: 1.0,
                          max: _maxScale,
                          onChanged: _saving ? null : _setScaleAroundCenter,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Acercar',
                        color: Colors.white70,
                        onPressed: _saving || _scale >= _maxScale - 0.001
                            ? null
                            : () => _setScaleAroundCenter(_scale + 0.35),
                        icon: const Icon(Icons.zoom_in),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white24),
                        ),
                        onPressed: _saving ? null : _rotate90,
                        icon: const Icon(Icons.rotate_right),
                        label: const Text('Girar'),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _saving ? null : _confirm,
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.check),
                          label: Text(
                            _saving ? 'Guardando...' : 'Usar esta foto',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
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
