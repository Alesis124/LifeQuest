"""Página pública de privacidad de LifeQuest, en español y en inglés.

Cuenta lo que hace la aplicación de verdad. Si cambia lo que se guarda, quién
puede verlo o cuánto duran las copias de seguridad, hay que cambiarlo aquí.
"""

UPDATED = {'es': 'Actualizada el 29 de diciembre de 2026', 'en': 'Updated on 29 December 2026'}
ISSUES = 'https://github.com/Alesis124/LifeQuest/issues'

TEXT = {
    'es': {
        'title': 'Privacidad',
        'other': ('en', 'English'),
        'intro': 'Qué guarda LifeQuest, quién puede verlo y cómo borrarlo.',
        'sections': [
            ('Sin cuenta', [
                'Con el perfil local, tus tareas, notas y avances se quedan en el móvil y no se suben al servidor de LifeQuest.',
            ]),
            ('Qué guarda el servidor si creas una cuenta', [
                'Tu nombre de usuario, tu código de amigo y, si las pones, tu foto y tu biografía.',
                'Tus tareas y cuándo las completas, tus notas (texto, listas y dibujos), tus puntos, pases y recompensas.',
                'Versiones anteriores de esos datos, para poder juntar los cambios hechos en varios dispositivos.',
                'Tus ajustes, incluidos los calendarios que hayas elegido sincronizar.',
                'Tus amistades, solicitudes, retos, personas bloqueadas, tu racha y tus resultados de temporada.',
                'El correo y la contraseña, o el acceso con Google, los gestiona Firebase Authentication, de Google. El servidor de LifeQuest no guarda tu correo ni tu contraseña.',
                'Las fotos y los audios de las notas no se suben: están solo en tu móvil.',
                'Las notas no van cifradas de extremo a extremo: quien administra el servidor podría leerlas. No guardes en ellas contraseñas ni datos delicados.',
            ]),
            ('Qué ven las demás personas', [
                'Tu nombre de usuario lo puede encontrar quien lo escriba exacto, o tu código.',
                'Con la cuenta pública (así empieza), quien tenga cuenta en LifeQuest puede ver tu foto, biografía, puntos, niveles, tareas completadas (el número, no cuáles), racha y logros.',
                'Con la cuenta privada, eso solo lo ven tus amigos y las personas a las que tú envíes solicitud.',
                'Tus amigos ven además tu posición en la clasificación, y quien compite contigo en un reto ve cómo vas en él.',
                'Nadie ve en tu perfil tus tareas, notas ni calendario. Si bloqueas a alguien, deja de ver tu perfil.',
                'Puedes cambiarlo en la app: Ajustes, Privacidad de la cuenta.',
            ]),
            ('Calendario, cámara, micrófono y asistente', [
                'El calendario se lee en tu móvil. Al servidor llegan las tareas que crees o enlaces con él, y qué calendarios has elegido.',
                'La cámara, las imágenes y el micrófono se usan cuando tú lo pides, para escanear un código QR, poner una foto, añadir imágenes o grabar un audio.',
                'El asistente de la app para Android funciona en el propio móvil.',
            ]),
            ('Conexiones con otros servicios', [
                'Las actualizaciones de la app y los modelos del asistente se descargan de GitHub.',
                'Si conectas Google Calendar o entras con Google, se aplican además las condiciones de Google.',
                'La conexión con el servidor va cifrada (HTTPS). El servidor y los intermediarios que lo publican en internet pueden registrar la dirección IP, la hora y la petición.',
                'La app no lleva publicidad y tus datos no se venden.',
            ]),
            ('Cómo borrar tu cuenta', [
                'En la app: Ajustes, Eliminar cuenta. Se borran del servidor tu perfil, tus datos, tus versiones anteriores, tus amistades y tus retos, y también el acceso de Firebase.',
                'Las copias de seguridad diarias del servidor pueden conservar una cuenta borrada hasta 14 días; después se eliminan solas.',
                'Lo que esté en tu móvil, en tus exportaciones o en tu calendario no lo borra el servidor. Para quitarlo del móvil, borra los datos de la app o desinstálala.',
            ]),
        ],
        'contact': 'Dudas o peticiones sobre tus datos:',
        'link': 'abre una consulta en GitHub',
        'public': 'Es una página pública: no escribas en ella datos personales.',
    },
    'en': {
        'title': 'Privacy',
        'other': ('es', 'Español'),
        'intro': 'What LifeQuest stores, who can see it and how to delete it.',
        'sections': [
            ('Without an account', [
                'With the local profile, your tasks, notes and progress stay on your phone and are not uploaded to the LifeQuest server.',
            ]),
            ('What the server stores if you create an account', [
                'Your username, your friend code and, if you add them, your photo and bio.',
                'Your tasks and when you complete them, your notes (text, lists and drawings), your points, passes and rewards.',
                'Earlier versions of that data, so that changes made on several devices can be combined.',
                'Your settings, including the calendars you chose to sync.',
                'Your friendships, requests, challenges, blocked people, streak and season results.',
                'Your email and password, or Google sign-in, are handled by Firebase Authentication, by Google. The LifeQuest server does not store your email or password.',
                'Photos and audio in notes are not uploaded: they are only on your phone.',
                'Notes are not end-to-end encrypted: whoever runs the server could read them. Do not keep passwords or sensitive data in them.',
            ]),
            ('What other people see', [
                'Anyone who types your exact username or your code can find your username.',
                'With a public account (the default), anyone with a LifeQuest account can see your photo, bio, points, levels, completed tasks (how many, not which), streak and achievements.',
                'With a private account, only your friends and the people you send a request to see those.',
                'Your friends also see your position in the ranking, and someone competing with you in a challenge sees how you are doing in it.',
                'Nobody sees your tasks, notes or calendar on your profile. If you block someone, they can no longer see your profile.',
                'You can change this in the app: Settings, Account privacy.',
            ]),
            ('Calendar, camera, microphone and assistant', [
                'The calendar is read on your phone. The server receives the tasks you create or link with it, and which calendars you chose.',
                'The camera, images and microphone are used when you ask: to scan a QR code, set a photo, add images or record audio.',
                'The assistant in the Android app runs on the phone itself.',
            ]),
            ('Connections to other services', [
                'App updates and assistant models are downloaded from GitHub.',
                "If you connect Google Calendar or sign in with Google, Google's terms also apply.",
                'The connection to the server is encrypted (HTTPS). The server and the services that publish it on the internet may log the IP address, time and request.',
                'The app has no advertising and your data is not sold.',
            ]),
            ('How to delete your account', [
                'In the app: Settings, Delete account. Your profile, data, earlier versions, friendships and challenges are deleted from the server, and so is the Firebase sign-in.',
                "The server's daily backups may keep a deleted account for up to 14 days; after that they are removed automatically.",
                'The server does not delete what is on your phone, in your exports or in your calendar. To remove it from the phone, clear the app data or uninstall the app.',
            ]),
        ],
        'contact': 'Questions or requests about your data:',
        'link': 'open an issue on GitHub',
        'public': 'It is a public page: do not write personal data there.',
    },
}

STYLE = (
    ':root{color-scheme:light dark}'
    'body{margin:0;font:16px/1.6 system-ui,sans-serif;background:Canvas;color:CanvasText}'
    'main{box-sizing:border-box;max-width:680px;margin:0 auto;padding:28px 22px 56px}'
    'h1{font-size:28px;line-height:1.25;margin:8px 0}h2{font-size:19px;line-height:1.35;margin:28px 0 8px}'
    'ul{margin:0;padding-left:20px}li{margin:6px 0}'
    '.brand{color:#7c5cff;font-weight:800;letter-spacing:1px;margin:0}'
    'a{color:#7c5cff}small{display:block;margin-top:28px;opacity:.7}'
)


def language(wanted, accept):
    """`?lang=` manda; si no, el idioma del navegador; sin pistas, español."""
    if wanted in TEXT:
        return wanted
    first = (accept or '').split(',')[0].strip().lower()
    return 'en' if first and not first.startswith(('es', '*')) else 'es'


def page(wanted=None, accept=None):
    lang = language(wanted, accept)
    text = TEXT[lang]
    sections = ''.join(
        f'<h2>{title}</h2><ul>' + ''.join(f'<li>{item}</li>' for item in items) + '</ul>'
        for title, items in text['sections'])
    other, label = text['other']
    return (
        f'<!doctype html><html lang="{lang}"><head><meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width,initial-scale=1">'
        '<meta name="referrer" content="no-referrer">'
        f'<title>{text["title"]} · LifeQuest</title><style>{STYLE}</style></head><body><main>'
        f'<p class="brand">LifeQuest</p><h1>{text["title"]}</h1>'
        f'<p><a href="/privacidad?lang={other}" hreflang="{other}">{label}</a></p>'
        f'<p>{text["intro"]}</p>{sections}'
        f'<p>{text["contact"]} <a href="{ISSUES}" rel="noreferrer">{text["link"]}</a>. {text["public"]}</p>'
        f'<small>{UPDATED[lang]}</small></main></body></html>')
