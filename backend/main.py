import os, sqlite3, json, secrets, re, time, hashlib
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo
from contextlib import contextmanager, asynccontextmanager, closing, suppress
from state_schema import validated_json
from threading import Lock
from fastapi import FastAPI, HTTPException, Header, Depends
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field
import firebase_admin
from seasonal import schema,close_seasons,level_for
from merge import merge
from fastapi.responses import HTMLResponse
from friend_page import PAGE as FRIEND_PAGE
from privacy_page import page as privacy_page
from app_links import router as app_links
import avatars
import asyncio,logging
from firebase_admin import auth
@asynccontextmanager
async def lifespan(app):
    task=asyncio.create_task(worker())
    try:yield
    finally:
        task.cancel()
        with suppress(asyncio.CancelledError):await task

app=FastAPI(title='LifeQuest API',lifespan=lifespan)
firebase_lock=Lock()
schema_lock=Lock()
app.add_middleware(CORSMiddleware,allow_origins=os.getenv('CORS_ORIGINS','https://lifequest.alesis.es').split(','),allow_methods=['GET','PUT','POST','DELETE'],allow_headers=['Authorization','Content-Type'])
DB=os.getenv('DB_PATH','lifequest.db')
@contextmanager
def db():
    with closing(sqlite3.connect(DB,timeout=10)) as c, c:
        c.row_factory=sqlite3.Row
        c.executescript('''CREATE TABLE IF NOT EXISTS profiles(uid TEXT PRIMARY KEY,name TEXT UNIQUE COLLATE NOCASE,code TEXT UNIQUE,visible INTEGER DEFAULT 0,revision INTEGER DEFAULT 0,state TEXT); CREATE TABLE IF NOT EXISTS snapshots(uid TEXT,revision INTEGER,state TEXT NOT NULL,PRIMARY KEY(uid,revision)); CREATE TABLE IF NOT EXISTS friend_aliases(code TEXT PRIMARY KEY COLLATE NOCASE,uid TEXT NOT NULL); CREATE TABLE IF NOT EXISTS links(sender TEXT,receiver TEXT,accepted INTEGER DEFAULT 0,PRIMARY KEY(sender,receiver));''')
        with schema_lock:
            # Las cuentas son públicas salvo que su dueño las haga privadas.
            if 'private' not in {r[1] for r in c.execute('PRAGMA table_info(profiles)')}:
                c.execute('ALTER TABLE profiles ADD COLUMN private INTEGER NOT NULL DEFAULT 0')
            schema(c)
            avatars.schema(c)
            c.execute('CREATE TABLE IF NOT EXISTS profile_bios(uid TEXT PRIMARY KEY REFERENCES profiles(uid) ON DELETE CASCADE, bio TEXT NOT NULL)')
            c.execute('CREATE TABLE IF NOT EXISTS challenges(id INTEGER PRIMARY KEY AUTOINCREMENT, creator TEXT NOT NULL REFERENCES profiles(uid) ON DELETE CASCADE, rival TEXT NOT NULL REFERENCES profiles(uid) ON DELETE CASCADE, kind TEXT NOT NULL, title TEXT NOT NULL, days INTEGER NOT NULL, start TEXT)')
            c.execute('CREATE TABLE IF NOT EXISTS user_settings(uid TEXT PRIMARY KEY REFERENCES profiles(uid) ON DELETE CASCADE, data TEXT NOT NULL)')
            c.execute('CREATE TABLE IF NOT EXISTS profile_cards(uid TEXT PRIMARY KEY REFERENCES profiles(uid) ON DELETE CASCADE, streak INTEGER NOT NULL, day TEXT NOT NULL)')
            c.execute('CREATE TABLE IF NOT EXISTS deleted_accounts(digest TEXT PRIMARY KEY, at REAL NOT NULL)')
            c.execute('CREATE TABLE IF NOT EXISTS blocks(blocker TEXT NOT NULL, blocked TEXT NOT NULL, PRIMARY KEY(blocker,blocked))')
            c.execute('CREATE TABLE IF NOT EXISTS notice_keys(digest TEXT PRIMARY KEY, uid TEXT NOT NULL, at REAL NOT NULL)')
        yield c

# Cuántas veces puede hacer cada persona algo: (veces, en tantos segundos).
# Frena a quien pruebe usuarios al azar o llene a otros de solicitudes.
LIMITS = {
    'lookup': ((30, 60), (600, 86400)),
    'request': ((10, 60), (40, 86400)),
    'name': ((60, 60), (1000, 86400)),
    'photo': ((240, 60), (5000, 86400)),
    'notices': ((20, 60), (600, 86400)),
}
# Solicitudes enviadas y aún sin responder que puede tener alguien a la vez.
MAX_PENDING = 50
recent = {}
limit_lock = Lock()

def limit(uid, kind):
    """Cuenta un intento; con demasiados, responde 429. Vive en memoria: el
    servidor es un solo proceso y al reiniciarlo se empieza de cero."""
    now = time.monotonic()
    key = (DB, kind, uid)
    with limit_lock:
        stamps = [t for t in recent.get(key, []) if now - t < 86400]
        for amount, window in LIMITS[kind]:
            hits = [t for t in stamps if now - t < window]
            if len(hits) >= amount:
                recent[key] = stamps
                wait = int(window - (now - hits[0])) + 1
                raise HTTPException(429, 'Too many requests', headers={'Retry-After': str(wait)})
        stamps.append(now)
        recent[key] = stamps

def bridged_code(old):
    # L0 is reserved, since 0 never occurs in the current generator.
    return 'L0'+old.upper() if re.fullmatch(r'[0-9a-f]{10}',old,re.I) else None

def available_code(c,code):
    return not c.execute('SELECT uid FROM profiles WHERE code=? COLLATE NOCASE OR name=? COLLATE NOCASE UNION ALL SELECT uid FROM friend_aliases WHERE code=?',(code,code,code)).fetchone()

def friend_code(c):
    alphabet='ABCDEFGHJKLMNPQRSTUVWXYZ23456789'
    for _ in range(32):
        code=''.join(secrets.choice(alphabet) for _ in range(12))
        if not any(x.isdigit() for x in code) or not any(x.isalpha() for x in code):
            continue
        if available_code(c,code):
            return code
    raise HTTPException(503,'Retry creating your profile')

def verified_token(authorization):
    if not authorization.startswith('Bearer '):raise HTTPException(401,'Authentication required')
    try:
        ensure_firebase()
        return auth.verify_id_token(authorization[7:],check_revoked=True)
    except Exception:raise HTTPException(401,'Invalid Firebase session')

def digest(uid):
    return hashlib.sha256(uid.encode('utf8')).hexdigest()

def identity(authorization:str=Header(default='')):
    uid=verified_token(authorization)['uid']
    with db() as c:
        if not c.execute('SELECT 1 FROM profiles WHERE uid=?',(uid,)).fetchone():
            c.execute('BEGIN IMMEDIATE')
            # Una petición rezagada no debe resucitar una cuenta borrada.
            if c.execute('SELECT 1 FROM deleted_accounts WHERE digest=?',(digest(uid),)).fetchone():
                raise HTTPException(401,'Account deleted')
            c.execute('INSERT OR IGNORE INTO profiles(uid,name,code) VALUES(?,?,?)',(uid,'user_'+secrets.token_hex(6),friend_code(c)))
    return uid
# Borrar la cuenta exige haber escrito la contraseña (o elegido Google) hace poco.
RECENT_LOGIN_SECONDS = 600

def fresh_identity(authorization:str=Header(default='')):
    token=verified_token(authorization)
    if time.time()-token.get('auth_time',0) > RECENT_LOGIN_SECONDS:
        raise HTTPException(403,'Recent login required')
    return token['uid']

class Name(BaseModel):name:str=Field(min_length=3,max_length=64)
class ProfileChange(Name):
    # Missing means "do not change". The empty string clears the bio.
    bio: str | None = Field(default=None, max_length=160)

class Visibility(BaseModel):visible:bool
class Privacy(BaseModel):private:bool=Field(strict=True)
class Settings(BaseModel):settings:dict
class NewChallenge(BaseModel):
    name:str=Field(max_length=64)
    kind:str
    title:str=Field(default='',max_length=80)
    days:int
class Snapshot(BaseModel):
    only_empty:bool=False
    revision:int=Field(ge=0,strict=True)
    state:dict

def validate_state(data):
    try:return validated_json(data)
    except OverflowError:raise HTTPException(413,'Snapshot too large') from None
    except (ValueError,TypeError,KeyError,RecursionError):raise HTTPException(422,'Invalid state') from None
@app.get('/amigo',response_class=HTMLResponse)
def friend_invitation():return FRIEND_PAGE
@app.get('/privacidad',response_class=HTMLResponse)
def privacy_policy(lang:str|None=None,accept_language:str|None=Header(default=None)):
    return privacy_page(lang,accept_language)
app.include_router(app_links)
@app.get('/health')
def health():return {'status':'ok'}
@app.get('/profile')
def profile(uid=Depends(identity)):
    with db() as c:
        get='SELECT name,code,private FROM profiles WHERE uid=?'
        row=c.execute(get,(uid,)).fetchone()
        if len(row['code'])!=12:
            c.execute('BEGIN IMMEDIATE')
            row=c.execute(get,(uid,)).fetchone()
            if len(row['code'])!=12:
                c.execute('INSERT INTO friend_aliases(code,uid) VALUES(?,?)',(row['code'],uid))
                public=bridged_code(row['code'])
                if not public or not available_code(c,public):
                    public=friend_code(c)
                c.execute('UPDATE profiles SET code=? WHERE uid=?',(public,uid))
                row=c.execute(get,(uid,)).fetchone()
        about=c.execute('SELECT bio FROM profile_bios WHERE uid=?',(uid,)).fetchone()
        private=bool(row['private'])
        # 'visible' lo siguen leyendo las versiones anteriores de la app.
        return {'name':row['name'],'code':row['code'],'private':private,'visible':not private,'bio':about[0] if about else ''}
def name_problem(c, name, uid):
    if not re.fullmatch(r'[A-Za-z0-9_]{3,32}',name) or re.fullmatch(r'user_[0-9a-f]{12}',name,re.I):
        return 'invalid'
    if re.fullmatch(r'L0[0-9a-f]{10}',name,re.I):
        return 'taken'
    if c.execute('SELECT 1 FROM profiles WHERE (name=? COLLATE NOCASE OR code=? COLLATE NOCASE) AND uid<>? UNION ALL SELECT 1 FROM friend_aliases WHERE code=? AND uid<>?',(name,name,uid,name,uid)).fetchone():
        return 'taken'
    return None

@app.get('/username/{name}')
def username(name:str,uid=Depends(identity)):
    limit(uid,'name')
    with db() as c:
        problem = name_problem(c, name, uid)
    return {'valid': problem != 'invalid', 'available': problem is None}

@app.get('/settings')
def read_settings(uid=Depends(identity)):
    with db() as c:
        row = c.execute('SELECT data FROM user_settings WHERE uid=?',(uid,)).fetchone()
    return {'settings': json.loads(row[0]) if row else {}}

@app.put('/settings')
def write_settings(v:Settings,uid=Depends(identity)):
    """Preferencias de la app que deben sobrevivir a una reinstalación."""
    try:
        data = json.dumps(v.settings,ensure_ascii=False,allow_nan=False,separators=(',',':'))
        size = len(data.encode('utf8'))
    except (ValueError,RecursionError):
        raise HTTPException(422,'Invalid settings')
    if size > 100_000:
        raise HTTPException(413,'Settings too large')
    with db() as c:
        c.execute('INSERT INTO user_settings(uid,data) VALUES(?,?) ON CONFLICT(uid) DO UPDATE SET data=excluded.data',(uid,data))
    return {'ok':True}

@app.put('/profile')
def rename(v:ProfileChange, uid=Depends(identity)):
    bio = getattr(v, 'bio', None)
    if bio is not None:
        bio = bio.replace('\r\n','\n').replace('\r','\n').strip()
        if re.search(r'[\x00-\x09\x0b-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]',bio):
            raise HTTPException(422,'Invalid biography')
    with db() as c:
        c.execute('BEGIN IMMEDIATE')
        current = c.execute('SELECT name FROM profiles WHERE uid=?',(uid,)).fetchone()
        if not current:
            raise HTTPException(404,'Profile unavailable')
        if current[0] != v.name:
            problem = name_problem(c, v.name, uid)
            if problem == 'invalid':
                raise HTTPException(422,'Invalid username')
            if problem == 'taken':
                raise HTTPException(409,'Name taken')
            try:
                c.execute('UPDATE profiles SET name=? WHERE uid=?',(v.name,uid))
            except sqlite3.IntegrityError:
                raise HTTPException(409,'Name taken')
        if bio:
            c.execute('INSERT INTO profile_bios(uid,bio) VALUES(?,?) ON CONFLICT(uid) DO UPDATE SET bio=excluded.bio',(uid,bio))
        elif bio == '':
            c.execute('DELETE FROM profile_bios WHERE uid=?',(uid,))
    return {'ok':True}
def set_private(uid,private):
    with db() as c:c.execute('UPDATE profiles SET private=?,visible=? WHERE uid=?',(int(private),int(not private),uid))
    return {'ok':True}
@app.put('/privacy')
def privacy(v:Privacy,uid=Depends(identity)):
    return set_private(uid,v.private)
@app.put('/visibility')
def visibility(v:Visibility,uid=Depends(identity)):
    """El interruptor de las versiones anteriores de la app."""
    return set_private(uid,not v.visible)
@app.get('/state')
def state(uid=Depends(identity)):
    with db() as c:
        r=c.execute('SELECT revision,state FROM profiles WHERE uid=?',(uid,)).fetchone()
        return {'revision':r['revision'],'state':json.loads(r['state']) if r['state'] else None}
@app.put('/state')
def save(v:Snapshot,uid=Depends(identity)):
    validate_state(v.state)
    with db() as c:
        c.execute('BEGIN IMMEDIATE')
        current=c.execute('SELECT revision,state FROM profiles WHERE uid=?',(uid,)).fetchone()
        rev=current['revision']; current_state=json.loads(current['state']) if current['state'] else {'quests':[],'completions':{},'moved':{},'checks':{},'notes':[],'passes':[],'claimed':[],'spent':0,'frame':'default'}
        if v.only_empty and (v.revision or rev or current['state'] is not None):raise HTTPException(409,'Account is not empty')
        if v.revision>rev:raise HTTPException(409,'Server revision is older')
        if v.state==current_state:return {'revision':rev,'state':current_state}
        if v.revision!=rev:
            base=c.execute('SELECT state FROM snapshots WHERE uid=? AND revision=?',(uid,v.revision)).fetchone()
            if not base:raise HTTPException(409,'Base revision unavailable; local changes preserved')
            try:result=merge(json.loads(base['state']),v.state,current_state)
            except (ValueError,TypeError,KeyError) as e:raise HTTPException(409,str(e))
        else:result=v.state
        if result==current_state:return {'revision':rev,'state':current_state}
        data=validate_state(result)
        c.execute('INSERT OR IGNORE INTO snapshots VALUES(?,?,?)',(uid,rev,json.dumps(current_state)))
        c.execute('UPDATE profiles SET state=?,revision=? WHERE uid=?',(data,rev+1,uid))
        c.execute('INSERT INTO snapshots VALUES(?,?,?)',(uid,rev+1,data))
    return {'revision':rev+1,'state':result}

def target(c,name,uid):
    compact=re.sub(r'[-\s]', '', name)
    bridged=re.fullmatch(r'L0([0-9a-f]{10})',compact,re.I)
    # Both pre-migration profiles and earlier aliases can still be invited.
    candidates=[compact]
    if bridged:candidates.append(bridged[1])
    matches=set()
    for key in candidates:
        matches.update(row['uid'] for row in c.execute('SELECT uid FROM profiles WHERE code=? COLLATE NOCASE UNION ALL SELECT p.uid FROM friend_aliases a JOIN profiles p ON p.uid=a.uid WHERE a.code=?',(key,key)))
    matches.update(row['uid'] for row in c.execute('SELECT uid FROM profiles WHERE name=? COLLATE NOCASE',(name,)))
    if len(matches)!=1 or uid in matches:raise HTTPException(404,'User not found')
    other=next(iter(matches))
    # Para quien ha sido bloqueado, esa persona no existe.
    if blocks(c,other,uid):raise HTTPException(404,'User not found')
    return other
def blocks(c,blocker,blocked):
    return c.execute('SELECT 1 FROM blocks WHERE blocker=? AND blocked=?',(blocker,blocked)).fetchone() is not None
@app.post('/friends/request')
def request(v:Name,uid=Depends(identity)):
    limit(uid,'request')
    with db() as c:
        c.execute('BEGIN IMMEDIATE')
        other=target(c,v.name,uid)
        if blocks(c,uid,other):raise HTTPException(409,'User blocked')
        pending=c.execute('SELECT count(*) FROM links WHERE sender=? AND accepted=0 AND receiver<>?',(uid,other)).fetchone()[0]
        if pending>=MAX_PENDING:raise HTTPException(409,'Too many pending requests')
        if c.execute('SELECT 1 FROM links WHERE sender=? AND receiver=?',(other,uid)).fetchone():raise HTTPException(409,'Incoming request exists')
        c.execute('INSERT OR IGNORE INTO links VALUES(?,?,0)',(uid,other))
    return {'ok':True}
@app.post('/friends/accept')
def accept(v:Name,uid=Depends(identity)):
    limit(uid,'lookup')
    with db() as c:
        other=target(c,v.name,uid)
        if not c.execute('UPDATE links SET accepted=1 WHERE sender=? AND receiver=?',(other,uid)).rowcount:raise HTTPException(404,'Request not found')
    return {'ok':True}
@app.post('/friends/remove')
def remove(v:Name,uid=Depends(identity)):
    limit(uid,'lookup')
    with db() as c:
        other=target(c,v.name,uid);c.execute('DELETE FROM links WHERE (sender=? AND receiver=?) OR (sender=? AND receiver=?)',(uid,other,other,uid))
    return {'ok':True}
@app.post('/blocks')
def block(v:Name,uid=Depends(identity)):
    """Corta la amistad, las solicitudes y los retos, y deja de existir para
    la otra persona."""
    limit(uid,'lookup')
    with db() as c:
        c.execute('BEGIN IMMEDIATE')
        other=target(c,v.name,uid)
        c.execute('INSERT OR IGNORE INTO blocks VALUES(?,?)',(uid,other))
        c.execute('DELETE FROM links WHERE (sender=? AND receiver=?) OR (sender=? AND receiver=?)',(uid,other,other,uid))
        c.execute('DELETE FROM challenges WHERE (creator=? AND rival=?) OR (creator=? AND rival=?)',(uid,other,other,uid))
    return {'ok':True}
@app.get('/blocks')
def blocked_people(uid=Depends(identity)):
    with db() as c:
        return [{'name':r['name']} for r in c.execute('SELECT p.name FROM blocks b JOIN profiles p ON p.uid=b.blocked WHERE b.blocker=? ORDER BY p.name COLLATE NOCASE',(uid,))]
@app.post('/blocks/remove')
def unblock(v:Name,uid=Depends(identity)):
    # Se busca entre los propios bloqueados: vale aunque la otra persona
    # también te haya bloqueado.
    with db() as c:
        c.execute('DELETE FROM blocks WHERE blocker=? AND blocked IN (SELECT uid FROM profiles WHERE name=? COLLATE NOCASE)',(uid,v.name))
    return {'ok':True}

@app.post('/notices/key')
def create_notice_key(uid=Depends(identity)):
    """Una clave que solo sirve para consultar avisos. La usa Android con la
    app cerrada, sin tener que guardar la sesión."""
    limit(uid,'lookup')
    key=secrets.token_urlsafe(32)
    with db() as c:
        c.execute('BEGIN IMMEDIATE')
        c.execute('INSERT INTO notice_keys VALUES(?,?,?)',(digest(key),uid,time.time()))
        # Un puñado de móviles por persona; las claves más viejas caducan.
        c.execute('DELETE FROM notice_keys WHERE uid=? AND digest NOT IN (SELECT digest FROM notice_keys WHERE uid=? ORDER BY at DESC,rowid DESC LIMIT 5)',(uid,uid))
    return {'key':key}
class NoticeKey(BaseModel):key:str=Field(min_length=20,max_length=100)
@app.post('/notices/key/remove')
def remove_notice_key(v:NoticeKey,uid=Depends(identity)):
    with db() as c:c.execute('DELETE FROM notice_keys WHERE digest=? AND uid=?',(digest(v.key),uid))
    return {'ok':True}
@app.get('/notices')
def notices(authorization:str=Header(default='')):
    if not authorization.startswith('Notice '):raise HTTPException(401,'Authentication required')
    with db() as c:
        row=c.execute('SELECT uid FROM notice_keys WHERE digest=?',(digest(authorization[7:]),)).fetchone()
        if not row:raise HTTPException(401,'Unknown key')
        uid=row['uid']
        limit(uid,'notices')
        def names(sql):
            return [r['name'] for r in c.execute(sql,(uid,))]
        waiting=names('SELECT p.name FROM links l JOIN profiles p ON p.uid=l.sender WHERE l.receiver=? AND l.accepted=0 ORDER BY p.name')
        accepted=names('SELECT p.name FROM links l JOIN profiles p ON p.uid=l.receiver WHERE l.sender=? AND l.accepted=1 ORDER BY p.name')
        duels=[dict(r) for r in c.execute('''SELECT h.id,p.name,h.kind,h.title,h.days FROM challenges h JOIN profiles p ON p.uid=h.creator
            WHERE h.rival=? AND h.start IS NULL AND EXISTS (SELECT 1 FROM links l WHERE l.accepted=1 AND ((l.sender=h.creator AND l.receiver=h.rival) OR (l.sender=h.rival AND l.receiver=h.creator)))
            ORDER BY h.id''',(uid,))]
    return {'requests':waiting,'accepted':accepted,'challenges':duels}

@app.get('/friends')
def friends(uid=Depends(identity)):
    with db() as c:
        rows = c.execute('''SELECT p.name,l.accepted,l.sender=? AS outgoing,b.bio
            FROM links l JOIN profiles p ON p.uid=CASE WHEN l.sender=? THEN l.receiver ELSE l.sender END
            LEFT JOIN profile_bios b ON l.accepted=1 AND b.uid=p.uid
            WHERE l.sender=? OR l.receiver=?''',(uid,uid,uid,uid))
        return [{k:v for k,v in dict(r).items() if v is not None} for r in rows]
def season_start(d):
    return date(d.year-1,12,1) if d.month<3 else date(d.year,12 if d.month==12 else 3 if d.month<6 else 6 if d.month<9 else 9,1)
def daily_xp(state,today):
    """XP válidos por día (con su tope) y cuántas tareas se han completado."""
    totals={}; count=0
    for key,v in state.get('completions',{}).items():
        try:
            d=date.fromisoformat(v['date']);xp=v['xp']
            if key.rsplit('@',1)[-1]!=d.isoformat() or type(xp)!=int or xp not in (10,25,50,100) or d>today:continue
            totals[d]=min(1000,totals.get(d,0)+xp)
            count+=1
        except (ValueError,TypeError,KeyError,AttributeError):continue
    return totals,count
def period_start(today,period):
    return {'day':today,'week':today-timedelta(days=today.weekday()),'month':today.replace(day=1),'season':season_start(today)}[period]
def scores(raw,today,period):
    totals,_=daily_xp(json.loads(raw or '{}'),today)
    start=period_start(today,period)
    return {'xp':sum(v for d,v in totals.items() if d>=start),'level':level_for(sum(totals.values())),'season_level':level_for(sum(v for d,v in totals.items() if d>=season_start(today)),season=True),'streak':0}
@app.get('/ranking')
def ranking(period:str='day',uid=Depends(identity)):
    if period not in ('day','week','month','season'):raise HTTPException(422,'Invalid period')
    today=datetime.now(ZoneInfo('Europe/Madrid')).date()
    with db() as c:
        rows=c.execute('SELECT name,state FROM profiles WHERE uid=? OR uid IN (SELECT CASE WHEN sender=? THEN receiver ELSE sender END FROM links WHERE accepted=1 AND (sender=? OR receiver=?))',(uid,uid,uid,uid)).fetchall()
    return sorted([{'name':r['name'],**scores(r['state'],today,period)} for r in rows],key=lambda x:(-x['xp'],x['name']))


def today_madrid():
    return datetime.now(ZoneInfo('Europe/Madrid')).date()

def challenge_score(raw, challenge, first, last):
    """XP ganada entre dos fechas, o días en que se cumplió el hábito."""
    state = json.loads(raw or '{}')
    totals = {}
    habit = f"reto-f{challenge['id']}@"
    for key,v in state.get('completions',{}).items():
        try:
            day = date.fromisoformat(v['date']); xp = v['xp']
            if not first <= day <= last or key.rsplit('@',1)[-1] != day.isoformat():
                continue
            if challenge['kind'] == 'habit':
                if key.startswith(habit): totals[day] = 1
            elif type(xp) == int and xp in (10,25,50,100):
                totals[day] = min(1000, totals.get(day,0) + xp)
        except (ValueError,TypeError,KeyError,AttributeError):
            continue
    return sum(totals.values())

def friends_of_each_other(c, a, b):
    return c.execute('SELECT 1 FROM links WHERE accepted=1 AND ((sender=? AND receiver=?) OR (sender=? AND receiver=?))',(a,b,b,a)).fetchone() is not None

@app.get('/challenges')
def challenges(uid=Depends(identity)):
    today = today_madrid()
    out = []
    with db() as c:
        for row in c.execute('SELECT * FROM challenges WHERE creator=? OR rival=? ORDER BY id DESC',(uid,uid)).fetchall():
            other = row['rival'] if row['creator'] == uid else row['creator']
            # Si dejáis de ser amigos, el reto deja de verse y de compartir nada.
            if not friends_of_each_other(c, uid, other):
                continue
            people = {p['uid']:p for p in c.execute('SELECT uid,name,state FROM profiles WHERE uid IN (?,?)',(uid,other))}
            item = {'id':row['id'],'kind':row['kind'],'title':row['title'],'days':row['days'],
                    'name':people[other]['name'],'incoming':row['rival'] == uid,
                    'accepted':row['start'] is not None,'mine':0,'theirs':0,'over':False}
            if row['start']:
                first = date.fromisoformat(row['start'])
                last = first + timedelta(days=row['days'] - 1)
                item.update(start=first.isoformat(), end=last.isoformat(), over=today > last,
                            left=max(0,(last - today).days + 1),
                            mine=challenge_score(people[uid]['state'], row, first, last),
                            theirs=challenge_score(people[other]['state'], row, first, last))
            out.append(item)
    return out

@app.post('/challenges')
def create_challenge(v:NewChallenge, uid=Depends(identity)):
    title = ' '.join(v.title.split())
    if v.kind not in ('xp','habit') or not 1 <= v.days <= 30 or (v.kind == 'habit' and not title):
        raise HTTPException(422,'Invalid challenge')
    limit(uid,'lookup')
    with db() as c:
        c.execute('BEGIN IMMEDIATE')
        other = target(c, v.name, uid)
        if not friends_of_each_other(c, uid, other):
            raise HTTPException(403,'Not friends')
        # Entre dos personas, como mucho cinco retos sin terminar.
        open_now = 0
        for row in c.execute('SELECT start,days FROM challenges WHERE (creator=? AND rival=?) OR (creator=? AND rival=?)',(uid,other,other,uid)):
            if not row['start'] or date.fromisoformat(row['start']) + timedelta(days=row['days']) > today_madrid():
                open_now += 1
        if open_now >= 5:
            raise HTTPException(409,'Too many challenges')
        c.execute('INSERT INTO challenges(creator,rival,kind,title,days) VALUES(?,?,?,?,?)',(uid,other,v.kind,title if v.kind == 'habit' else '',v.days))
    return {'ok':True}

@app.post('/challenges/{challenge}/accept')
def accept_challenge(challenge:int, uid=Depends(identity)):
    with db() as c:
        c.execute('BEGIN IMMEDIATE')
        row = c.execute('SELECT creator FROM challenges WHERE id=? AND rival=? AND start IS NULL',(challenge,uid)).fetchone()
        if not row or not friends_of_each_other(c, uid, row['creator']):
            raise HTTPException(404,'Challenge not found')
        c.execute('UPDATE challenges SET start=? WHERE id=?',(today_madrid().isoformat(),challenge))
    return {'ok':True}

@app.post('/challenges/{challenge}/remove')
def remove_challenge(challenge:int, uid=Depends(identity)):
    with db() as c:
        if not c.execute('DELETE FROM challenges WHERE id=? AND (creator=? OR rival=?)',(challenge,uid,uid)).rowcount:
            raise HTTPException(404,'Challenge not found')
    return {'ok':True}

def shown_badges(state):
    """Los logros que la persona enseña en su perfil, sin inventar ninguno."""
    box=state.get('showcase')
    if not isinstance(box,dict) or box.get('hideAchievements') is True:
        return {'earned':[],'pinned':None}
    def ids(value):
        return [x for x in value if isinstance(x,str) and 0<len(x)<=32][:64] if isinstance(value,list) else None
    return {'earned':ids(box.get('earned')) or [],'pinned':ids(box.get('pinned'))}

def relation(c,viewer,owner):
    if viewer==owner:return 'self'
    if blocks(c,viewer,owner):return 'blocked'
    row=c.execute('SELECT sender,accepted FROM links WHERE (sender=? AND receiver=?) OR (sender=? AND receiver=?) ORDER BY accepted DESC',(viewer,owner,owner,viewer)).fetchone()
    if not row:return 'none'
    if row['accepted']:return 'friend'
    return 'outgoing' if row['sender']==viewer else 'incoming'

def can_see(c,viewer,owner):
    """Una cuenta pública la ve cualquiera. Una privada, sus amigos y las
    personas a las que ella misma ha pedido amistad."""
    if viewer==owner:return True
    if blocks(c,viewer,owner) or blocks(c,owner,viewer):return False
    if relation(c,viewer,owner) in ('friend','incoming'):return True
    row=c.execute('SELECT private FROM profiles WHERE uid=?',(owner,)).fetchone()
    return bool(row) and not row['private']

@app.get('/people/{name}')
def person_profile(name:str,uid=Depends(identity)):
    """El perfil de otra persona, buscada por su usuario o su código exactos."""
    limit(uid,'lookup')
    with db() as c:
        other=target(c,name,uid)
        row=c.execute('SELECT name,private,state FROM profiles WHERE uid=?',(other,)).fetchone()
        item={'name':row['name'],'private':bool(row['private']),'relation':relation(c,uid,other),'open':can_see(c,uid,other)}
        if not item['open']:
            return item
        about=c.execute('SELECT bio FROM profile_bios WHERE uid=?',(other,)).fetchone()
        card=c.execute('SELECT streak,day FROM profile_cards WHERE uid=?',(other,)).fetchone()
        try:
            state=json.loads(row['state'] or '{}')
        except ValueError:
            state={}
    today=today_madrid()
    totals,count=daily_xp(state,today)
    def since(period):
        first=period_start(today,period)
        return sum(v for d,v in totals.items() if d>=first)
    total=sum(totals.values())
    item.update(bio=about[0] if about else '',xp=total,level=level_for(total),
                season_xp=since('season'),season_level=level_for(since('season'),season=True),
                week_xp=since('week'),completed=count,badges=shown_badges(state))
    if card:
        item.update(streak=card['streak'],streak_day=card['day'])
    return item

class Card(BaseModel):
    streak:int=Field(ge=0,le=3660,strict=True)

@app.put('/card')
def save_card(v:Card,uid=Depends(identity)):
    """La racha la calcula la app (con sus protectores); aquí solo se guarda."""
    with db() as c:
        c.execute('INSERT INTO profile_cards(uid,streak,day) VALUES(?,?,?) ON CONFLICT(uid) DO UPDATE SET streak=excluded.streak,day=excluded.day',(uid,v.streak,today_madrid().isoformat()))
    return {'ok':True}

# Tablas con datos de una persona y la columna (o columnas) que la señalan.
PERSONAL_TABLES = (
    ('snapshots',('uid',)), ('friend_aliases',('uid',)), ('links',('sender','receiver')),
    ('challenges',('creator','rival')), ('avatars',('uid',)), ('profile_bios',('uid',)),
    ('profile_cards',('uid',)), ('user_settings',('uid',)), ('devices',('uid',)),
    ('notifications',('uid',)), ('season_results',('uid',)), ('season_awards',('uid',)),
    ('blocks',('blocker','blocked')), ('notice_keys',('uid',)),
    ('profiles',('uid',)),
)

def erase_sign_in(uid):
    """Quita el acceso en Firebase. False si tiene que hacerlo la app."""
    try:
        ensure_firebase()
        auth.delete_user(uid)
        return True
    except auth.UserNotFoundError:
        return True
    except Exception:
        logging.exception('Could not delete the Firebase user')
        return False

@app.delete('/account')
def delete_account(uid=Depends(fresh_identity)):
    with db() as c:
        c.execute('BEGIN IMMEDIATE')
        for table,columns in PERSONAL_TABLES:
            where=' OR '.join(f'{column}=?' for column in columns)
            c.execute(f'DELETE FROM {table} WHERE {where}',(uid,)*len(columns))
    signed_off=erase_sign_in(uid)
    if signed_off:
        # Basta con recordarlo mientras pueda quedar algún token sin caducar.
        with db() as c:
            c.execute('DELETE FROM deleted_accounts WHERE at<?',(time.time()-86400,))
            c.execute('INSERT OR REPLACE INTO deleted_accounts VALUES(?,?)',(digest(uid),time.time()))
    return {'ok':True,'auth_deleted':signed_off}

def ensure_firebase():
    with firebase_lock:
        if not firebase_admin._apps:firebase_admin.initialize_app(options={'projectId':os.environ['FIREBASE_PROJECT_ID']})
class Device(BaseModel):
    token:str=Field(min_length=10,max_length=4096)
    platform:str='android'
@app.post('/devices')
def register_device(v:Device,uid=Depends(identity)):
    # Legacy clients may still ask to register. Accept token removal only.
    raise HTTPException(410,'Use local reminders')
@app.post('/devices/remove')
def remove_device(v:Device,uid=Depends(identity)):
    with db() as c:c.execute('DELETE FROM devices WHERE token=? AND uid=?',(v.token,uid))
    return {'ok':True}
@app.get('/seasons/history')
def season_history(uid=Depends(identity)):
    with db() as c:
        return [dict(r) for r in c.execute('SELECT s.id,s.name,s.start,s.end,r.xp,r.level,r.rank,r.friend_position FROM season_results r JOIN seasons s ON s.id=r.season_id WHERE r.uid=? ORDER BY s.start DESC',(uid,))]

def tick():
    day = datetime.now(ZoneInfo('Europe/Madrid')).date()
    with db() as c:
        close_seasons(c,day)

async def worker():
    while True:
        try:await asyncio.to_thread(tick)
        except Exception:logging.exception('Scheduled job failed')
        await asyncio.sleep(30)
@app.get('/seasons/awards')
def awards(uid=Depends(identity)):
    with db() as c:return [dict(r) for r in c.execute('SELECT season_id,rank,year FROM season_awards WHERE uid=? ORDER BY season_id',(uid,))]

class AvatarInput(BaseModel):
    avatar_base64: str | None = Field(default=None,max_length=4_000_000)
@app.put('/avatar')
def update_avatar(v:AvatarInput,uid=Depends(identity)):
    try: value=avatars.normalize(v.avatar_base64)
    except ValueError as e: raise HTTPException(422,str(e))
    with db() as c: avatars.write(c,uid,value)
    return {'ok':True}
@app.get('/avatar')
def own_avatar(uid=Depends(identity)):
    with db() as c: return avatars.read(c,uid,uid)
@app.get('/avatar/{name}')
def friend_avatar(name:str,uid=Depends(identity)):
    limit(uid,'photo')
    with db() as c:
        r=c.execute('SELECT uid FROM profiles WHERE name=? COLLATE NOCASE',(name,)).fetchone()
        if not r: raise HTTPException(404,'Avatar unavailable')
        result=avatars.shared_avatar(c,uid,r['uid'],can_see(c,uid,r['uid']))
        if result is None: raise HTTPException(404,'Avatar unavailable')
        return result


# LIFEQUEST AI PREVIEW 16
if os.getenv('LIFEQUEST_AI_PREVIEW','0') == '1':
    from ai_mount import install_ai
    install_ai(app, DB, ensure_firebase, auth.verify_id_token)
