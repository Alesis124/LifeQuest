"""Página pública para los enlaces «Añádeme en LifeQuest».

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
a,button{display:block;box-sizing:border-box;width:100%;margin-top:12px;padding:14px;border-radius:14px;border:1px solid #7c5cff;font:inherit;font-weight:700;text-decoration:none;background:transparent;color:inherit;cursor:pointer}
a.main{background:#7c5cff;color:#fff}
code{display:block;margin:16px 0;font-size:22px;letter-spacing:2px;word-break:break-all}
[hidden]{display:none}
</style></head><body><main>
<h1>LifeQuest</h1>
<p id="text">Te han invitado a ser su amigo.</p>
<code id="code" hidden></code>
<a id="open" class="main" hidden>Abrir en LifeQuest</a>
<a href="https://github.com/Alesis124/LifeQuest/releases/latest">Descargar LifeQuest para Android</a>
<button id="copy" hidden>Copiar código</button>
<p>Si acabas de instalarla, vuelve a tocar este enlace.</p>
</main><script>
(function () {
  var value = '';
  try { value = decodeURIComponent(location.hash.slice(1)); } catch (e) {}
  var isCode = /^[A-Za-z0-9]{10,12}$/.test(value);
  var isCard = value.length <= 2200 && /^LQ2\\.[A-Za-z0-9+\\/=_.-]+$/.test(value);
  if (!isCode && !isCard) {
    document.getElementById('text').textContent = 'Este enlace de amistad no está completo. Pide que te lo envíen otra vez.';
    return;
  }
  var open = document.getElementById('open');
  open.href = 'intent://amigo/' + encodeURIComponent(value) +
    '#Intent;scheme=lifequest;package=es.alesis.lifequest;end';
  open.hidden = false;
  if (isCode) {
    var code = document.getElementById('code');
    code.textContent = value.toUpperCase().replace(/(.{4})(?=.)/g, '$1 ');
    code.hidden = false;
    var copy = document.getElementById('copy');
    copy.hidden = false;
    copy.onclick = function () {
      navigator.clipboard.writeText(value).then(function () { copy.textContent = 'Código copiado'; });
    };
  }
})();
</script></body></html>
"""
