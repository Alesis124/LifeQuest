"""Verify the installer definitions in a LifeQuest APK or Gradle's D8 output."""
from pathlib import Path
import re
from struct import unpack_from
import sys
import zipfile


REQUIRED = {
    'DataInstaller', 'DataInstaller$Spec', 'DataInstaller$Progress',
    'ModelSeedKt', 'ModelPack', 'ModelHttp', 'LanguageStore', 'LanguageFeed',
}
PREFIX = b'Les/alesis/lifequest/'


def definitions(data):
    # A missing class may still appear in type_ids and strings as a reference.
    # Only entries in class_defs are actual definitions.
    if len(data) < 112 or not data.startswith(b'dex\n') or data[7] != 0:
        raise ValueError('Invalid DEX header')
    if not b'035' <= data[4:7] <= b'040':
        raise ValueError('Unsupported DEX version: ' + repr(data[4:7]))

    def word(offset):
        return unpack_from('<I', data, offset)[0]

    strings, types = word(60), word(68)
    count, start = word(96), word(100)
    for i in range(count):
        class_idx = word(start + 32 * i)
        string_idx = word(types + 4 * class_idx)
        pos = word(strings + 4 * string_idx)
        # Each string_data_item begins with a ULEB128 length.
        while data[pos] & 128:
            pos += 1
        pos += 1
        if data.startswith(PREFIX, pos):
            yield data[pos + len(PREFIX):data.index(b';', pos)].decode('ascii', 'replace')


def dex_files(source):
    if source.is_dir():
        for path in source.rglob('*.dex'):
            yield path.read_bytes()
    elif source.suffix == '.dex':
        yield source.read_bytes()
    else:
        with zipfile.ZipFile(source) as archive:
            for name in archive.namelist():
                if re.fullmatch(r'classes[0-9]*\.dex', name):
                    yield archive.read(name)


def verify_installer(source):
    missing = REQUIRED.copy()
    for data in dex_files(Path(source)):
        missing.difference_update(definitions(data))
        if not missing:
            print('OK: Android installer and model classes present in DEX')
            return
    raise ValueError('Missing LifeQuest definitions in DEX: ' + ', '.join(sorted(missing)))


if __name__ == '__main__':
    if len(sys.argv) != 2:
        sys.exit('Usage: python scripts/check_installer_dex.py <apk-or-dex-directory>')
    try:
        verify_installer(sys.argv[1])
    except ValueError as exc:
        sys.exit(str(exc))
