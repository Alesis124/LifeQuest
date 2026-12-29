"""Copia coherente de la base de datos, ya comprobada, por la salida estándar."""
import os
import sqlite3
import sys
import tempfile
from contextlib import closing
from pathlib import Path


def snapshot(source, target):
    """Copia [source] en [target] sin parar el servidor y revisa el resultado."""
    with closing(sqlite3.connect(Path(source).resolve().as_uri() + '?mode=ro', uri=True)) as origin:
        with closing(sqlite3.connect(target)) as copy:
            origin.backup(copy)
            if copy.execute('PRAGMA integrity_check').fetchone()[0] != 'ok':
                raise SystemExit('La copia de la base de datos está dañada.')


def main():
    with tempfile.TemporaryDirectory() as folder:
        target = Path(folder) / 'copia.db'
        snapshot(os.getenv('DB_PATH', 'lifequest.db'), target)
        sys.stdout.buffer.write(target.read_bytes())


if __name__ == '__main__':
    main()
