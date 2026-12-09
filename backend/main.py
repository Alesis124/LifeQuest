import os, sqlite3, json, secrets, re
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo
from contextlib import contextmanager
from fastapi import FastAPI, HTTPException, Header, Depends
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field
import firebase_admin
from seasonal import schema,close_seasons,pending
from merge import merge
import avatars
from firebase_admin import messaging
import asyncio,logging
from firebase_admin import auth
app=FastAPI(title='LifeQuest API')
app.add_middleware(CORSMiddleware,allow_origins=os.getenv('CORS_ORIGINS','https://lifequest.alesis.es').split(','),allow_methods=['GET','PUT','POST'],allow_headers=['Authorization','Content-Type'])
DB=os.getenv('DB_PATH','lifequest.db')
@contextmanager
def db():
    with sqlite3.connect(DB,timeout=10) as c:
        c.row_factory=sqlite3.Row
        c.executescript('''CREATE TABLE IF NOT EXISTS profiles(uid TEXT PRIMARY KEY,name TEXT UNIQUE COLLATE NOCASE,code TEXT UNIQUE,visible INTEGER DEFAULT 0,revision INTEGER DEFAULT 0,state TEXT); CREATE TABLE IF NOT EXISTS snapshots(uid TEXT,revision INTEGER,state TEXT NOT NULL,PRIMARY KEY(uid,revision)); CREATE TABLE IF NOT EXISTS links(sender TEXT,receiver TEXT,accepted INTEGER DEFAULT 0,PRIMARY KEY(sender,receiver));''')
        schema(c)
        avatars.schema(c)
        yield c

def identity(authorization:str=Header(default='')):
    if not authorization.startswith('Bearer '):raise HTTPException(401,'Authentication required')
    try:
        ensure_firebase()
        token=auth.verify_id_token(authorization[7:],check_revoked=True)
    except Exception:raise HTTPException(401,'Invalid Firebase session')
    uid=token['uid']
    with db() as c:
        c.execute('INSERT OR IGNORE INTO profiles(uid,name,code) VALUES(?,?,?)',(uid,'user_'+secrets.token_hex(6),secrets.token_hex(5).upper()))
    return uid
class Name(BaseModel):name:str=Field(min_length=3,max_length=64)
class Visibility(BaseModel):visible:bool
class Snapshot(BaseModel):revision:int=Field(ge=0);state:dict
@app.get('/health')
def health():return {'status':'ok'}
@app.get('/profile')
def profile(uid=Depends(identity)):
    with db() as c:return dict(c.execute('SELECT name,code,visible FROM profiles WHERE uid=?',(uid,)).fetchone())
@app.put('/profile')
def rename(v:Name,uid=Depends(identity)):
    if not re.fullmatch(r'[A-Za-z0-9_]{3,32}',v.name):raise HTTPException(422,'Invalid username')
    with db() as c:
        try:c.execute('UPDATE profiles SET name=? WHERE uid=?',(v.name,uid))
        except sqlite3.IntegrityError:raise HTTPException(409,'Name taken')
    return {'ok':True}
@app.put('/visibility')
def visibility(v:Visibility,uid=Depends(identity)):
    with db() as c:c.execute('UPDATE profiles SET visible=? WHERE uid=?',(int(v.visible),uid))
    return {'ok':True}
@app.get('/state')
def state(uid=Depends(identity)):
    with db() as c:
        r=c.execute('SELECT revision,state FROM profiles WHERE uid=?',(uid,)).fetchone()
        return {'revision':r['revision'],'state':json.loads(r['state']) if r['state'] else None}
@app.put('/state')
def save(v:Snapshot,uid=Depends(identity)):
    data=json.dumps(v.state,ensure_ascii=False)
    if len(data.encode())>2_000_000:raise HTTPException(413,'Snapshot too large')
    if not isinstance(v.state.get('completions'),dict) or not isinstance(v.state.get('quests'),list):raise HTTPException(422,'Invalid state')
    with db() as c:
        c.execute('BEGIN IMMEDIATE')
        current=c.execute('SELECT revision,state FROM profiles WHERE uid=?',(uid,)).fetchone()
        rev=current['revision']; current_state=json.loads(current['state']) if current['state'] else {'quests':[],'completions':{},'moved':{},'checks':{},'notes':[],'passes':[],'claimed':[],'spent':0,'frame':'default'}
        if v.revision!=rev:
            base=c.execute('SELECT state FROM snapshots WHERE uid=? AND revision=?',(uid,v.revision)).fetchone()
            if not base:raise HTTPException(409,'Base revision unavailable; local changes preserved')
            try:result=merge(json.loads(base['state']),v.state,current_state)
            except (ValueError,TypeError,KeyError) as e:raise HTTPException(409,str(e))
        else:result=v.state
        data=json.dumps(result,ensure_ascii=False)
        c.execute('INSERT OR IGNORE INTO snapshots VALUES(?,?,?)',(uid,rev,json.dumps(current_state)))
        c.execute('UPDATE profiles SET state=?,revision=? WHERE uid=?',(data,rev+1,uid))
        c.execute('INSERT INTO snapshots VALUES(?,?,?)',(uid,rev+1,data))
    return {'revision':rev+1,'state':result}

def target(c,name,uid):
    r=c.execute('SELECT uid FROM profiles WHERE name=? COLLATE NOCASE OR code=? COLLATE NOCASE',(name,name)).fetchone()
    if not r or r['uid']==uid:raise HTTPException(404,'User not found')
    return r['uid']
@app.post('/friends/request')
def request(v:Name,uid=Depends(identity)):
    with db() as c:
        other=target(c,v.name,uid)
        if c.execute('SELECT 1 FROM links WHERE sender=? AND receiver=?',(other,uid)).fetchone():raise HTTPException(409,'Incoming request exists')
        c.execute('INSERT OR IGNORE INTO links VALUES(?,?,0)',(uid,other))
    return {'ok':True}
@app.post('/friends/accept')
def accept(v:Name,uid=Depends(identity)):
    with db() as c:
        other=target(c,v.name,uid)
        if not c.execute('UPDATE links SET accepted=1 WHERE sender=? AND receiver=?',(other,uid)).rowcount:raise HTTPException(404,'Request not found')
    return {'ok':True}
@app.post('/friends/remove')
def remove(v:Name,uid=Depends(identity)):
    with db() as c:
        other=target(c,v.name,uid);c.execute('DELETE FROM links WHERE (sender=? AND receiver=?) OR (sender=? AND receiver=?)',(uid,other,other,uid))
    return {'ok':True}
@app.get('/friends')
def friends(uid=Depends(identity)):
    with db() as c:return [dict(r) for r in c.execute('SELECT p.name,l.accepted,l.sender=? AS outgoing FROM links l JOIN profiles p ON p.uid=CASE WHEN l.sender=? THEN l.receiver ELSE l.sender END WHERE l.sender=? OR l.receiver=?',(uid,uid,uid,uid))]
def season_start(d):
    return date(d.year-1,12,1) if d.month<3 else date(d.year,12 if d.month==12 else 3 if d.month<6 else 6 if d.month<9 else 9,1)
def scores(raw,today,period):
    state=json.loads(raw or '{}'); totals={}
    for key,v in state.get('completions',{}).items():
        try:
            d=date.fromisoformat(v['date']);xp=v['xp']
            if key.rsplit('@',1)[-1]!=d.isoformat() or type(xp)!=int or xp not in (10,25,50,100) or d>today:continue
            totals[d]=min(1000,totals.get(d,0)+xp)
        except (ValueError,TypeError,KeyError,AttributeError):continue
    start={'day':today,'week':today-timedelta(days=today.weekday()),'month':today.replace(day=1),'season':season_start(today)}[period]
    return {'xp':sum(v for d,v in totals.items() if d>=start),'level':1+sum(totals.values())//250,'season_level':1+sum(v for d,v in totals.items() if d>=season_start(today))//250,'streak':0}
@app.get('/ranking')
def ranking(period:str='day',uid=Depends(identity)):
    if period not in ('day','week','month','season'):raise HTTPException(422,'Invalid period')
    today=datetime.now(ZoneInfo('Europe/Madrid')).date()
    with db() as c:
        rows=c.execute('SELECT name,state FROM profiles WHERE uid=? OR (visible=1 AND uid IN (SELECT CASE WHEN sender=? THEN receiver ELSE sender END FROM links WHERE accepted=1 AND (sender=? OR receiver=?)))',(uid,uid,uid,uid)).fetchall()
    return sorted([{'name':r['name'],**scores(r['state'],today,period)} for r in rows],key=lambda x:(-x['xp'],x['name']))


def ensure_firebase():
    if not firebase_admin._apps:firebase_admin.initialize_app(options={'projectId':os.environ['FIREBASE_PROJECT_ID']})
class Device(BaseModel):
    token:str=Field(min_length=10,max_length=4096)
    platform:str='android'
@app.post('/devices')
def register_device(v:Device,uid=Depends(identity)):
    with db() as c:c.execute('INSERT OR REPLACE INTO devices VALUES(?,?,?)',(v.token,uid,v.platform))
    return {'ok':True}
@app.post('/devices/remove')
def remove_device(v:Device,uid=Depends(identity)):
    with db() as c:c.execute('DELETE FROM devices WHERE token=? AND uid=?',(v.token,uid))
    return {'ok':True}
@app.get('/seasons/history')
def season_history(uid=Depends(identity)):
    with db() as c:
        return [dict(r) for r in c.execute('SELECT s.id,s.name,s.start,s.end,r.xp,r.level,r.rank,r.friend_position FROM season_results r JOIN seasons s ON s.id=r.season_id WHERE r.uid=? ORDER BY s.start DESC',(uid,))]

def tick():
    now=datetime.now(ZoneInfo('Europe/Madrid'));day=now.date();hour=now.strftime('%H:%M')
    with db() as c:
        close_seasons(c,day)
        if os.getenv('PUSH_ENABLED','false').lower()!='true':return
        ensure_firebase()
        for p in c.execute('SELECT d.uid,d.token,p.state FROM devices d JOIN profiles p ON p.uid=d.uid').fetchall():
            tasks=pending(json.loads(p['state'] or '{}'),day)
            events=[('quest:'+q['id']+':'+day.isoformat(),'Tienes una misión pendiente.') for q in tasks if q.get('time') and q['time']<=hour]
            if tasks and hour>='22:30':events.append(('summary:'+day.isoformat(),'Consulta tus objetivos pendientes.'))
            for key,body in events:
                if c.execute('SELECT 1 FROM notifications WHERE uid=? AND event_key=? AND token=?',(p['uid'],key,p['token'])).fetchone():continue
                try:
                    messaging.send(messaging.Message(token=p['token'],notification=messaging.Notification(title='LifeQuest',body=body),data={'screen':'today','event_key':key},android=messaging.AndroidConfig(priority='high')))
                    c.execute('INSERT OR IGNORE INTO notifications VALUES(?,?,?,?)',(p['uid'],key,p['token'],now.isoformat()))
                except messaging.UnregisteredError:c.execute('DELETE FROM devices WHERE token=?',(p['token'],));break
                except Exception:logging.exception('Push delivery failed');break
async def worker():
    while True:
        try:await asyncio.to_thread(tick)
        except Exception:logging.exception('Scheduled job failed')
        await asyncio.sleep(30)
@app.on_event('startup')
async def start_worker():app.state.worker=asyncio.create_task(worker())
@app.on_event('shutdown')
async def stop_worker():app.state.worker.cancel()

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
    with db() as c:
        r=c.execute('SELECT uid FROM profiles WHERE name=? COLLATE NOCASE',(name,)).fetchone()
        if not r: raise HTTPException(404,'Avatar unavailable')
        result=avatars.read(c,uid,r['uid'])
        if result is None: raise HTTPException(404,'Avatar unavailable')
        return result
