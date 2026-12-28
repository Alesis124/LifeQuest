import base64, binascii, io
from datetime import datetime, timezone
from PIL import Image, ImageOps, UnidentifiedImageError

MAX_ENCODED = 4_000_000

def normalize(value):
    if value is None: return None
    if not isinstance(value, str) or len(value)>MAX_ENCODED: raise ValueError('Imagen demasiado grande')
    try:
        raw=base64.b64decode(value,validate=True)
        with Image.open(io.BytesIO(raw)) as im:
            if im.format not in ('JPEG','PNG','WEBP') or im.width*im.height>16_000_000: raise ValueError('Formato o dimensiones no admitidos')
            im=ImageOps.fit(ImageOps.exif_transpose(im).convert('RGB'),(512,512))
            out=io.BytesIO(); im.save(out,format='WEBP',quality=78)
        return base64.b64encode(out.getvalue()).decode('ascii')
    except (binascii.Error,OSError,Image.DecompressionBombError,ValueError) as e: raise ValueError('Imagen inválida o no admitida') from e

def schema(c):
    c.execute('CREATE TABLE IF NOT EXISTS avatars(uid TEXT PRIMARY KEY REFERENCES profiles(uid), avatar_base64 TEXT NOT NULL, updated_at TEXT NOT NULL)')

def write(c,uid,value):
    if value is None: c.execute('DELETE FROM avatars WHERE uid=?',(uid,)); return
    c.execute('INSERT INTO avatars VALUES(?,?,?) ON CONFLICT(uid) DO UPDATE SET avatar_base64=excluded.avatar_base64,updated_at=excluded.updated_at',(uid,value,datetime.now(timezone.utc).isoformat()))

def read(c,uid,other,allowed=False):
    """[allowed] lo decide quien llama según la privacidad de la cuenta."""
    if uid!=other and not allowed and not c.execute('SELECT 1 FROM links WHERE accepted=1 AND ((sender=? AND receiver=?) OR (sender=? AND receiver=?))',(uid,other,other,uid)).fetchone(): return None
    r=c.execute('SELECT avatar_base64,updated_at FROM avatars WHERE uid=?',(other,)).fetchone()
    return {'avatar_base64':r[0],'updated_at':r[1],'mime_type':'image/webp'} if r else {'avatar_base64':None}


def shared_avatar(c, uid, other, allowed=False):
    """The photo and ring colour, for whoever may see this account."""
    import json
    result = read(c, uid, other, allowed)
    if result is None:
        return None
    row = c.execute("SELECT state FROM profiles WHERE uid=?", (other,)).fetchone()
    if row and row[0]:
        try:
            state = json.loads(row[0])
        except (ValueError, TypeError):
            return result
        tone = state.get('avatarRing') if isinstance(state, dict) else None
        if tone in ('none', 'iris', 'blue', 'mint', 'green', 'amber', 'coral',
                    'rose', 'silver', 'white', 'black'):
            result['avatarRing'] = tone
    return result
