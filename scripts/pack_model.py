"""Build a data-only LifeQuest release without changing the app's original pin."""
import argparse
import hashlib
import json
from pathlib import Path
import tempfile
import zipfile


def describe(path):
    digest = hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            digest.update(chunk)
    return dict(name=path.name, size=path.stat().st_size, sha256=digest.hexdigest())


def make(assets, destination, revision):
    root = Path(__file__).resolve().parents[1]
    android = root / 'android/app/src/main'
    base = json.loads((android / 'assets/paquete.json').read_text(encoding='utf-8-sig'))
    if not 1 <= revision <= 99_999_999:
        raise SystemExit('La revisión debe ser un entero positivo de hasta ocho cifras.')
    if not assets.is_dir() or assets.resolve() == destination.resolve():
        raise SystemExit('Selecciona una carpeta de datos y otra distinta para la salida.')
    if revision == 1:
        name, tag = base['name'], base['tag']
    else:
        name, tag = f'LifeQuest-IA41-datos-v{revision}.zip', f'ia41-datos-v{revision}'
    destination.mkdir(parents=True, exist_ok=True)
    if (destination / name).exists() or (destination / 'paquete.json').exists():
        raise SystemExit('La carpeta de salida ya contiene un paquete. Usa una carpeta nueva.')
    files = []
    for entry in base['files']:
        f = assets / entry['name']
        if not f.exists() and f.suffix == '.txt':
            f = android / 'assets/licencias' / f.name
        if not f.is_file() or f.is_symlink() or not 1 <= f.stat().st_size <= 220_000_000:
            raise SystemExit(f'Falta un archivo válido para el motor 41 en {f}.')
        files.append(f)
    disk = sum(f.stat().st_size for f in files)
    if disk > 240_000_000:
        raise SystemExit('El paquete supera el espacio instalado permitido.')
    with tempfile.TemporaryDirectory(dir=destination) as tmp:
        target = Path(tmp) / name
        with zipfile.ZipFile(target, 'w') as archive:
            for f in files:
                entry = zipfile.ZipInfo(f.name, (2026, 12, 18, 0, 0, 0))
                entry.create_system = 3
                entry.external_attr = 0o100644 << 16
                archive.writestr(entry, f.read_bytes(), zipfile.ZIP_DEFLATED, 9)
        meta = describe(target)
        meta.update(tag=tag, files=[describe(f) for f in files], installed=disk)
        if meta['size'] >= 100_000_000:
            raise SystemExit('El ZIP debe ocupar menos de 100 MB.')
        if revision == 1:
            if meta != base:
                raise SystemExit('La v1 es inmutable. Conserva el ZIP original o crea una revisión nueva.')
            seed = (android / 'kotlin/es/alesis/lifequest/ModelSeed.kt').read_text(encoding='utf-8-sig')
            for item in [meta] + meta['files']:
                if item['sha256'] not in seed or str(item['size']) + 'L' not in seed:
                    raise SystemExit('Las huellas del paquete inicial no coinciden con ModelSeed.kt.')
        else:
            if meta['files'] == base['files']:
                raise SystemExit('Los datos siguen siendo los de la v1. No hace falta una actualización.')
            meta.update(format=1, engine=41, revision=revision)
        manifest = Path(tmp) / 'paquete.json'
        manifest.write_text(json.dumps(meta, indent=2) + '\n', encoding='utf-8')
        target.rename(destination / name)
        manifest.rename(destination / 'paquete.json')
    print(tag, name, meta['size'], meta['sha256'])


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('assets', type=Path)
    parser.add_argument('destination', type=Path)
    parser.add_argument('--revision', type=int, default=1)
    args = parser.parse_args()
    make(args.assets, args.destination, args.revision)
