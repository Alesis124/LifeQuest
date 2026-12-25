/// Datos de una versión publicada en GitHub. Sin dependencias de Flutter.
class Release {
  final String version, url, notes;
  final List<int> parts; // mayor, menor, parche
  final int? build;
  final int size;
  final String? sha256;
  Release(
    this.version,
    this.parts,
    this.build,
    this.url,
    this.size,
    this.sha256,
    this.notes,
  );

  static final _tag = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)(?:[+\-](\d+))?$');

  /// Las publicaciones sin número de versión (datos de la IA) o sin APK no
  /// cuentan.
  static Release? read(Object? json) {
    if (json is! Map || json['draft'] == true || json['prerelease'] == true)
      return null;
    final tag = _tag.firstMatch('${json['tag_name']}');
    if (tag == null) return null;
    final apks = [
      for (final a in json['assets'] as List? ?? const [])
        if (a is Map &&
            '${a['name']}'.toLowerCase().endsWith('.apk') &&
            !RegExp('demo|prueba|debug').hasMatch('${a['name']}'.toLowerCase()))
          a,
    ];
    if (apks.isEmpty) return null;
    final apk = apks.firstWhere(
      (a) => '${a['name']}'.contains('arm64'),
      orElse: () => apks.first,
    );
    final url = '${apk['browser_download_url']}';
    if (!url.startsWith('https://github.com/')) return null;
    final digest = '${apk['digest']}';
    return Release(
      [1, 2, 3].map((i) => tag[i]!).join('.'),
      [1, 2, 3].map((i) => int.parse(tag[i]!)).toList(),
      tag[4] == null ? null : int.parse(tag[4]!),
      url,
      apk['size'] is int ? apk['size'] as int : 0,
      digest.startsWith('sha256:') ? digest.substring(7) : null,
      '${json['body'] ?? ''}'.trim(),
    );
  }

  int compare(Release other) {
    for (var i = 0; i < 3; i++) {
      if (parts[i] != other.parts[i]) return parts[i].compareTo(other.parts[i]);
    }
    return (build ?? 0).compareTo(other.build ?? 0);
  }

  bool newerThan(String installed, int code) {
    final mine = installed.split(RegExp(r'[+\-]')).first.split('.');
    for (var i = 0; i < 3; i++) {
      final n = i < mine.length ? int.tryParse(mine[i]) ?? 0 : 0;
      if (parts[i] != n) return parts[i] > n;
    }
    return build != null && build! > code;
  }

  static Release? latest(Object? list) {
    Release? best;
    if (list is List) {
      for (final item in list) {
        final r = read(item);
        if (r != null && (best == null || r.compare(best) > 0)) best = r;
      }
    }
    return best;
  }
}
