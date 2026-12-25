from fastapi import FastAPI
from fastapi.testclient import TestClient

import app_links


def release(tag, *names, **extra):
    base = f'https://github.com/{app_links.REPO}/releases/download/{tag}/'
    assets = [{'name': n, 'browser_download_url': base + n} for n in names]
    return {'tag_name': tag, 'assets': assets, **extra}


def client():
    app = FastAPI()
    app.include_router(app_links.router)
    return TestClient(app, follow_redirects=False)


def test_latest_apk_picks_highest_app_version():
    found = app_links.latest_apk([
        release('ia40-datos-v1', 'modelo.apk'),
        release('v1.0.0', 'app.apk'),
        release('v1.2.0', 'app-debug.apk'),
        release('v1.1.0', 'app.apk', 'app-arm64-v8a-release.apk'),
        release('v9.0.0', 'app.apk', draft=True),
    ])
    assert found.endswith('/v1.1.0/app-arm64-v8a-release.apk')
    assert app_links.latest_apk([release('v1.0.0', 'notas.txt')]) is None


def test_download_redirects_and_survives_github_errors(monkeypatch):
    def fail():
        raise OSError('sin red')

    monkeypatch.setattr(app_links, '_fetch_releases', fail)
    monkeypatch.setitem(app_links._cache, 'until', 0.0)
    response = client().get('/descargar')
    assert response.status_code == 302
    assert response.headers['location'] == app_links.RELEASES


def test_assetlinks_served_only_when_present(monkeypatch, tmp_path):
    path = tmp_path / 'assetlinks.json'
    monkeypatch.setattr(app_links, 'ASSETLINKS', path)
    assert client().get('/.well-known/assetlinks.json').status_code == 404
    path.write_text('[]')
    response = client().get('/.well-known/assetlinks.json')
    assert response.status_code == 200
    assert response.headers['content-type'] == 'application/json'
