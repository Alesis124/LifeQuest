"""Opt-in standalone SQLite laboratory session. CAS revisions, atomic transactions.
Never writes the real LifeQuest catalog or contacts its backend.
"""
import json,sqlite3,os,hashlib,re
from contextlib import contextmanager,closing
from pathlib import Path
from copy import deepcopy
from datetime import date
from catalog9 import validate,valid_day
from dialogue_state8 import _snapshot,_index,MAX_BYTES
from assistant11 import Assistant11
FORMAT='lifequest-lab-session-11'
class SessionConflict(ValueError):pass

def digest(x):return hashlib.sha256(json.dumps(x,ensure_ascii=False,sort_keys=True,separators=(',',':'),allow_nan=False).encode()).hexdigest()
def payload(a):
 d=a.dialogue
 return {'format':FORMAT,'expression_prompt':getattr(a,'expression_prompt',None),'support_active':bool(getattr(a,'_support28',False)),'task_view':bool(getattr(d,'task_view',False)),'base_hash':digest(a.base),'today':a.today.isoformat(),'journal':a.journal,'pending':a.pending,'wait':a.wait,'focus':a.focus,'route':a.route,'dialogue':{'snapshot':d.snapshot(),'turn':d.turn,'turns':d.turns,'history':d.history,'waiting':d.waiting},'turn_days':a.turn_days}

def check_event(e,base):
 if not isinstance(e,dict) or e.get('id') not in {q['id'] for q in base['quests']} or e.get('scope') not in ('future','occurrence') or not valid_day(e.get('effective')):raise ValueError('Evento inválido')
 p=e.get('patch');allowed={'time','weekdays','start'} if e['scope']=='future' else {'time','skip'}
 if not isinstance(p,dict) or not p or set(p)-allowed:raise ValueError('Parche inválido')
 if 'time' in p and (not isinstance(p['time'],str) or p['time'] and not re.fullmatch(r'(?:[01]\d|2[0-3]):[0-5]\d',p['time'])):raise ValueError('Hora inválida')
 if 'weekdays' in p and (not isinstance(p['weekdays'],list) or not p['weekdays'] or any(type(i)!=int or not 1<=i<=7 for i in p['weekdays'])):raise ValueError('Días inválidos')
 if 'start' in p and not valid_day(p['start']):raise ValueError('Fecha inválida')
 if 'skip' in p and p['skip'] is not True:raise ValueError('Excepción inválida')

def restore(raw,base,today,analyze,assistant_cls=Assistant11):
 if raw.get('format')!=FORMAT or digest(base)!=raw.get('base_hash'):raise SessionConflict('El catálogo no coincide con la sesión. No se han importado cambios.')
 a=assistant_cls(base,today,analyze);old=raw['today'];date.fromisoformat(old)
 if a.today.isoformat()<old:raise ValueError('No se puede retroceder la fecha de sesión.')
 j=raw['journal'];
 if not isinstance(j,list):raise ValueError('Diario inválido')
 for e in j:check_event(e,a.base)
 a.journal=deepcopy(j);p=raw['pending'];w=raw['wait'];ids={q['id'] for q in a.base['quests']}
 if p is not None:
  check_event(p,a.base)
  if p['base']!=a.base or p['journal']!=j:raise ValueError('Propuesta obsoleta en sesión')
 if w is not None and (not isinstance(w,dict) or w.get('kind') not in ('namespace','target','scope','date','time') or w.get('id',None) is not None and w['id'] not in ids or any(i not in ids for i in w.get('ids',[]))):raise ValueError('Aclaración inválida')
 if raw['route'] not in ('draft','catalog') or raw['focus'] is not None and raw['focus'] not in ids:raise ValueError('Ruta inválida')
 a.route=raw['route'];a.focus=raw['focus'];a.pending=deepcopy(p);a.wait=deepcopy(w)
 if a.wait and isinstance(a.wait.get('when'),str):a.wait['when']=date.fromisoformat(a.wait['when'])
 # Preserve the safety gate across HTTP requests without storing the sensitive message.
 for flag in ('support_active','task_view'):
  if type(raw.get(flag,False)) is not bool:raise ValueError('Indicador de sesión inválido')
 if hasattr(a,'expression_prompt') and old==today and not raw.get('support_active'):
  prompt=raw.get('expression_prompt')
  if prompt is not None and (not isinstance(prompt,dict) or prompt.get('phase') not in ('ask','confirm') or not isinstance(prompt.get('alias'),str)):raise ValueError('Expresión inválida')
  a.expression_prompt=deepcopy(prompt)
 a._support28=raw.get('support_active',False)
 a.dialogue.task_view=raw.get('task_view',False)
 d=raw['dialogue'];s=_snapshot(d['snapshot']);turn=d['turn'];turns=_index(d['turns']);hist=[_snapshot(x) for x in d['history']];days=_index(raw['turn_days']);waiting=d['waiting']
 if type(turn)!=int or turn<0 or set(turns)!=set(range(1,turn+1)) or set(days)!=set(turns) or any(not isinstance(x,str) for x in turns.values()) or any(not valid_day(x) for x in days.values()):raise ValueError('Historial de sesión inválido')
 for snap in [s]+hist:
  for x in snap['items'].values():
   if x.get('origin_turn') not in turns or x.get('last_turn') not in turns or any(c.get('turn') not in turns for c in x['changes']):raise ValueError('Referencia de mensaje inválida')
 if waiting is not None and (not isinstance(waiting,dict) or waiting.get('act') not in ('edit','cancel','restore','confirm') or any(i not in s['items'] for i in waiting.get('ids',[]))):raise ValueError('Aclaración de borrador inválida')
 a.dialogue.items=s['items'];a.dialogue.focus=s['focus'];a.dialogue.next_id=s['next_id'];a.dialogue.turn=turn;a.dialogue.turns=turns;a.dialogue.history=hist;a.dialogue.waiting=waiting;a.turn_days=days
 if old!=today:
  a.pending=None;a.wait=None;a.dialogue.waiting=None
  a.session_notice='Día nuevo: las propuestas de modificación y aclaraciones anteriores deben volver a solicitarse. Las fechas relativas del borrador conservan su mensaje y día de origen; no se reinterpretan automáticamente.'
 return a

@contextmanager
def connection(*args,**kwargs):
 with closing(sqlite3.connect(*args,**kwargs)) as db:
  with db:yield db

class Store:
 def __init__(self,path,assistant_cls=Assistant11):
  self.assistant_cls=assistant_cls
  self.path=Path(path);self.revision=None
  # Existing files must already be an explicitly identified lab database.
  if self.path.exists():
   with connection(self.path.resolve().as_uri()+'?mode=ro',uri=True) as db:
    if db.execute('PRAGMA application_id').fetchone()[0]!=0x4c513131:raise ValueError('No es una base de sesiones del laboratorio')
  else:
   self.path.parent.mkdir(parents=True,exist_ok=True)
   fd=os.open(self.path,os.O_CREAT|os.O_EXCL|os.O_WRONLY,0o600);os.close(fd)
   with connection(self.path) as db:
    db.execute('PRAGMA application_id=1280389425') # 0x4c513131
    db.execute('CREATE TABLE session (id INTEGER PRIMARY KEY CHECK(id=1), revision INTEGER NOT NULL, content TEXT NOT NULL, checksum TEXT NOT NULL)')
 def load(self,base,today,analyze):
  with connection(self.path) as db:r=db.execute('SELECT revision,content,checksum FROM session WHERE id=1').fetchone()
  if not r:self.revision=0;return self.assistant_cls(base,today,analyze)
  rev,content,h=r
  if len(content.encode())>MAX_BYTES or hashlib.sha256(content.encode()).hexdigest()!=h:raise ValueError('Sesión dañada o demasiado grande')
  a=restore(json.loads(content),base,today,analyze,self.assistant_cls);self.revision=rev;return a
 def save(self,a):
  if self.revision is None:raise ValueError('Abre la sesión antes de guardarla')
  content=json.dumps(payload(a),ensure_ascii=False,separators=(',',':'),allow_nan=False,default=lambda x:x.isoformat() if isinstance(x,date) else (_ for _ in ()).throw(TypeError(type(x))))
  if len(content.encode())>MAX_BYTES:raise ValueError('Sesión demasiado grande')
  # Validate the exact serialized representation before committing it.
  restore(json.loads(content),a.base,a.today.isoformat(),a.dialogue.analyze,self.assistant_cls)
  with connection(self.path,timeout=5) as db:
   db.execute('BEGIN IMMEDIATE');r=db.execute('SELECT revision FROM session WHERE id=1').fetchone();actual=r[0] if r else 0
   if actual!=self.revision:raise SessionConflict('Otra sesión guardó cambios; no se sobrescribe')
   rev=actual+1;db.execute('INSERT INTO session VALUES(1,?,?,?) ON CONFLICT(id) DO UPDATE SET revision=excluded.revision,content=excluded.content,checksum=excluded.checksum',(rev,content,hashlib.sha256(content.encode()).hexdigest()))
  self.revision=rev
