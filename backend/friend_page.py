"""Página pública para los enlaces «Añádeme en LifeQuest».

Con la app instalada, Android abre el enlace directamente en ella. Esta página es
lo que se ve si no está instalada (o si Android aún no ha verificado el enlace).
El código o la tarjeta viajan tras la almohadilla, así que el navegador no los
envía al servidor: la página los lee y abre la aplicación con ellos.
"""

PAGE = """<!doctype html>
<html lang="es"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="no-referrer">
<title>Añadir amigo · LifeQuest</title>
<style>
:root{color-scheme:light dark}
body{margin:0;min-height:100vh;display:grid;place-items:center;font:16px/1.5 system-ui,sans-serif;background:Canvas;color:CanvasText}
main{box-sizing:border-box;width:100%;max-width:420px;padding:28px;text-align:center}
h1{font-size:26px;line-height:1.25;margin:8px 0}
.brand{color:#7c5cff;font-weight:800;letter-spacing:1px;margin:0}
a,button{display:block;box-sizing:border-box;width:100%;margin-top:12px;padding:15px;border-radius:14px;border:1px solid #7c5cff;font:inherit;font-weight:700;text-decoration:none;background:transparent;color:inherit;cursor:pointer}
.main{background:#7c5cff;color:#fff}
code{display:block;margin:16px 0;font-size:22px;letter-spacing:2px;word-break:break-all}
small{display:block;margin-top:18px;opacity:.7}
[hidden]{display:none}
</style></head><body><main>
<p class="brand">LifeQuest</p>
<h1 id="title">Te han invitado a ser su amigo</h1>
<p id="text">Abre la invitación en la app.</p>
<a id="open" class="main" hidden>Abrir en LifeQuest</a>
<p id="ask">¿No la tienes? ¿Quieres descargarla?</p>
<a id="download" href="/descargar">Descargar LifeQuest para Android</a>
<code id="code" hidden></code>
<button id="copy" hidden>Copiar código</button>
<small id="after">Después de instalarla, vuelve a tocar el enlace que te enviaron.</small>
</main><script>
(function () {
  function el(id) { return document.getElementById(id); }
  var value = '';
  try { value = decodeURIComponent(location.hash.slice(1)); } catch (e) {}
  var isCode = /^[A-Za-z0-9]{10,12}$/.test(value);
  var isCard = value.length <= 2200 && /^LQ2\\.[A-Za-z0-9+\\/=_.-]+$/.test(value);
  if (!isCode && !isCard) {
    el('text').textContent = 'Este enlace de amistad no está completo. Pide que te lo envíen otra vez.';
    el('ask').textContent = '¿Quieres descargar LifeQuest?';
    el('download').className = 'main';
    return;
  }
  var open = el('open');
  // Si la app no está, el navegador vuelve a esta página con ?sin_app=1.
  var back = location.origin + location.pathname + '?sin_app=1' + location.hash;
  open.href = 'intent://amigo/' + encodeURIComponent(value) +
    '#Intent;scheme=lifequest;package=es.alesis.lifequest;S.browser_fallback_url=' +
    encodeURIComponent(back) + ';end';
  open.hidden = false;
  if (/[?&]sin_app=1/.test(location.search)) {
    el('title').textContent = 'No tienes LifeQuest. ¿Quieres descargarla?';
    el('text').textContent = 'Descárgala, instálala y vuelve a tocar el enlace para añadir a tu amigo.';
    el('download').className = 'main';
    el('ask').hidden = true;
    // Por si sí la tiene y el navegador no la ha encontrado.
    open.className = '';
    open.textContent = 'Ya la tengo: abrir';
    el('download').after(open);
    el('after').hidden = true;
  }
  if (!/Android/i.test(navigator.userAgent)) {
    open.hidden = true;
    el('ask').hidden = true;
    el('text').textContent = 'LifeQuest es para Android: abre este enlace desde el móvil.';
  }
  if (isCode) {
    var code = el('code');
    code.textContent = value.toUpperCase().replace(/(.{4})(?=.)/g, '$1 ');
    code.hidden = false;
    var copy = el('copy');
    copy.hidden = false;
    copy.onclick = function () {
      navigator.clipboard.writeText(value).then(function () { copy.textContent = 'Código copiado'; });
    };
  }
})();
</script></body></html>
"""
