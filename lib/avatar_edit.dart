import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:crypto/crypto.dart';

import 'avatar_storage_io.dart'
    if (dart.library.js_interop) 'avatar_storage_web.dart'
    as storage;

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

/// Offset in units of one crop diameter, in the rotated coordinate system.
/// It survives changes to the screen size, pixel density and orientation.
class AvatarFraming {
  final double scale;
  final Offset offset;
  final int turns;
  static const maxScale = 4.0;

  const AvatarFraming({
    this.scale = 1,
    this.offset = Offset.zero,
    this.turns = 0,
  });

  bool get modified => scale != 1 || offset != Offset.zero || turns != 0;

  AvatarFraming bounded(PreparedAvatar source) {
    final s = scale.clamp(1.0, maxScale);
    final w = turns.isOdd ? source.height : source.width;
    final h = turns.isOdd ? source.width : source.height;
    final short = math.min(w, h);
    final dx = (s * w / short - 1) / 2;
    final dy = (s * h / short - 1) / 2;
    return AvatarFraming(
      scale: s,
      turns: turns % 4,
      offset: Offset(offset.dx.clamp(-dx, dx), offset.dy.clamp(-dy, dy)),
    );
  }

  /// Each pointer event starts at the last accepted transform, even when
  /// multiple events arrive before Flutter paints the following frame.
  AvatarFraming move(
    PreparedAvatar source, {
    required double zoom,
    required Offset focal,
    Offset delta = Offset.zero,
  }) {
    final s = zoom.clamp(1.0, maxScale);
    final next = s == scale
        ? offset + delta
        : focal + (offset - (focal - delta)) * (s / scale);
    return AvatarFraming(scale: s, turns: turns, offset: next).bounded(source);
  }

  AvatarFraming rotate(PreparedAvatar source) => AvatarFraming(
    scale: scale,
    turns: (turns + 1) % 4,
    offset: Offset(-offset.dy, offset.dx),
  ).bounded(source);
}

class AvatarEdit {
  final PreparedAvatar image;
  final AvatarFraming framing;
  final bool fromCrop;
  const AvatarEdit(
    this.image, {
    this.framing = const AvatarFraming(),
    this.fromCrop = false,
  });
}

/// Private, device-only copy. Neither the file nor the crop instructions are
/// part of the game snapshot, the public avatar or a friend's profile.
class AvatarArchive {
  final String _key;
  AvatarArchive.forProfile(String? uid)
    : _key = sha256
          .convert(utf8.encode(uid == null ? 'local' : 'account:$uid'))
          .toString();

  // Online /avatar returns a normalized WebP. Bind to that copy, not to
  // the outgoing JPEG, so another device changing the photo invalidates it.
  static String _stamp(String published, String? updated) =>
      sha256.convert(utf8.encode('$updated|$published')).toString();

  Future<void> clear() => storage.removeAvatar(_key);

  Future<void> save(
    AvatarEdit edit,
    String published, {
    String? updated,
  }) async {
    final image = edit.image;
    final frame = edit.framing.bounded(image);
    final meta = utf8.encode(
      jsonEncode({
        'version': 1,
        'stamp': _stamp(published, updated),
        'width': image.width,
        'height': image.height,
        'scale': frame.scale,
        'x': frame.offset.dx,
        'y': frame.offset.dy,
        'turns': frame.turns,
        'limited': edit.fromCrop,
        'length': image.bytes.length,
      }),
    );
    final data = BytesBuilder(copy: false)
      ..add(meta)
      ..addByte(10)
      ..add(image.bytes);
    await storage.writeAvatar(_key, data.takeBytes());
  }

  Future<AvatarEdit?> load(String published, {String? updated}) async {
    final bytes = await storage.readAvatar(_key);
    if (bytes == null || bytes.isEmpty) return null;
    final sep = bytes.indexOf(10);
    if (sep <= 0 || sep > 2048) return null;
    try {
      final meta = jsonDecode(utf8.decode(bytes.sublist(0, sep))) as Map;
      if (meta['version'] != 1 || meta['stamp'] != _stamp(published, updated)) {
        return null;
      }
      final data = Uint8List.sublistView(bytes, sep + 1);
      final w = meta['width'] as int;
      final h = meta['height'] as int;
      if (data.length != meta['length'] ||
          data.length < 4 ||
          data[0] != 0xff ||
          data[1] != 0xd8 ||
          data[data.length - 2] != 0xff ||
          data.last != 0xd9 ||
          w < 1 ||
          h < 1 ||
          w * h > 16000000)
        return null;
      final image = PreparedAvatar(bytes: data, width: w, height: h);
      final frame = AvatarFraming(
        scale: (meta['scale'] as num).toDouble(),
        turns: meta['turns'] as int,
        offset: Offset(
          (meta['x'] as num).toDouble(),
          (meta['y'] as num).toDouble(),
        ),
      );
      if (!frame.scale.isFinite || !frame.offset.isFinite) return null;
      return AvatarEdit(
        image,
        framing: frame.bounded(image),
        fromCrop: meta['limited'] == true,
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }
}
