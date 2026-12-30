import privacy_page


def test_language_follows_the_link_then_the_browser():
    assert privacy_page.language(None, None) == 'es'
    assert privacy_page.language(None, 'es-ES,es;q=0.9,en;q=0.8') == 'es'
    assert privacy_page.language(None, 'en-GB,en;q=0.9') == 'en'
    assert privacy_page.language(None, 'fr-FR') == 'en'
    assert privacy_page.language('es', 'en-GB') == 'es'
    assert privacy_page.language('xx', 'en') == 'en'


def test_both_languages_say_the_same_things():
    es, en = (privacy_page.TEXT[x]['sections'] for x in ('es', 'en'))
    assert [len(items) for _, items in es] == [len(items) for _, items in en]
    assert '14 días' in privacy_page.page('es') and '14 days' in privacy_page.page('en')
    assert 'lang="en"' in privacy_page.page('en')


def test_the_page_is_public(monkeypatch, tmp_path):
    monkeypatch.setenv('DB_PATH', str(tmp_path / 'privacy.db'))
    from fastapi.testclient import TestClient
    import main
    answer = TestClient(main.app).get('/privacidad', headers={'Accept-Language': 'en'})
    assert answer.status_code == 200
    assert answer.headers['content-type'].startswith('text/html')
    assert 'Delete account' in answer.text
