"""Lo que necesitan los enlaces de la app: la autorización para que Android los
abra directamente en LifeQuest y la descarga del último APK."""

import json
import re
import time
import urllib.request
from pathlib import Path

from fastapi import APIRouter, HTTPException
from fastapi.responses import FileResponse, RedirectResponse

router = APIRouter()

# Huellas de las claves con las que se firma el APK. Lo genera Aplicar.ps1.
ASSETLINKS = Path(__file__).with_name('assetlinks.json')
REPO = 'Alesis124/LifeQuest'
RELEASES = f'https://github.com/{REPO}/releases/latest'
_TAG = re.compile(r'^v?(\d+)\.(\d+)\.(\d+)(?:[+\-](\d+))?$')
_cache = {'until': 0.0, 'url': RELEASES}


@router.get('/.well-known/assetlinks.json')
def assetlinks():
    if not ASSETLINKS.is_file():
        raise HTTPException(404, 'Falta assetlinks.json')
    return FileResponse(ASSETLINKS, media_type='application/json')


def latest_apk(releases):
    """URL del APK de la versión más alta, o None. Ignora las publicaciones que
    no son de la app (datos de la IA), los borradores y las pruebas."""
    best = None
    for release in releases:
        if release.get('draft') or release.get('prerelease'):
            continue
        tag = _TAG.match(str(release.get('tag_name')))
        if not tag:
            continue
        apks = []
        for asset in release.get('assets') or []:
            name = str(asset.get('name')).lower()
            url = str(asset.get('browser_download_url'))
            if (name.endswith('.apk') and not re.search('demo|prueba|debug', name)
                    and url.startswith(f'https://github.com/{REPO}/')):
                apks.append((name, url))
        if not apks:
            continue
        version = tuple(int(part or 0) for part in tag.groups())
        url = next((u for n, u in apks if 'arm64' in n), apks[0][1])
        if best is None or version > best[0]:
            best = (version, url)
    return best[1] if best else None


def _fetch_releases():
    request = urllib.request.Request(
        f'https://api.github.com/repos/{REPO}/releases?per_page=30',
        headers={'Accept': 'application/vnd.github+json', 'User-Agent': 'LifeQuest'},
    )
    with urllib.request.urlopen(request, timeout=5) as response:
        return json.load(response)


@router.get('/descargar')
def download():
    if time.monotonic() >= _cache['until']:
        try:
            url, keep = latest_apk(_fetch_releases()) or RELEASES, 600
        except Exception:
            # GitHub no responde: la página de publicaciones sirve igualmente.
            url, keep = RELEASES, 60
        _cache.update(url=url, until=time.monotonic() + keep)
    return RedirectResponse(_cache['url'], status_code=302)
