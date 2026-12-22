"""Versioned preview adapter for LifeQuest. No production task writes, no network.
Authentication and a read-only snapshot provider must be supplied by the host.
"""
import hashlib,json,sqlite3,threading,uuid,re,os
from copy import deepcopy
from datetime import datetime,date
from pathlib import Path
from zoneinfo import ZoneInfo
from contextlib import contextmanager,closing
from assistant17 import Assistant17
from state11 import payload,restore,digest,MAX_BYTES
from catalog9 import validate
from text_features import tokens

VERSION='14-preview.1'
MAX_TURNS=256
MAX_TEXT=16000
class IntegrationError(Exception):
 def __init__(self,status,code):self.status=status;self.code=code;super().__init__(code)

def encode(x):return json.dumps(x,ensure_ascii=False,allow_nan=False,separators=(',',':'),default=lambda y:y.isoformat() if isinstance(y,date) else (_ for _ in ()).throw(TypeError(type(y))))
def checksum(s):return hashlib.sha256(s.encode()).hexdigest()
def now_day():return datetime.now(ZoneInfo('Europe/Madrid')).date().isoformat()
def ensure_uid(uid):
 if not isinstance(uid,str) or not uid or len(uid)>256:raise IntegrationError(401,'identity_required')
 return uid

class Service:
 mobile_cards=False
 assistant_class=Assistant17
 def render_turn(self,result,text):
  from conversation37 import render,tasks_only
  result['answer']=render(result,text)
  result['tasks_only']=tasks_only(text) and result.get('kind')=='add'

 def __init__(self,path,provider,analyze=None,day=now_day):
  self.path=Path(path);self.provider=provider;self.day=day;self.lock=threading.RLock()
  if analyze is None:
   from demo_preview import Preview
   lab=Preview();analyze=lambda t:lab.proposals(t)[-1][1]
  self.analyze=analyze
  self.path.parent.mkdir(parents=True,exist_ok=True)
  # Exclusive creation; never open a production database for writing.
  try:
   fd=os.open(self.path,os.O_CREAT|os.O_EXCL|os.O_WRONLY,0o600);os.close(fd)
   created=True
  except FileExistsError:created=False
  with self.connection() as c:
   if created:
    c.execute('PRAGMA application_id=1280389428')
    c.execute('CREATE TABLE sessions (uid TEXT NOT NULL,sid TEXT NOT NULL,revision INTEGER NOT NULL,source_revision INTEGER NOT NULL,source_hash TEXT NOT NULL,content TEXT NOT NULL,checksum TEXT NOT NULL,PRIMARY KEY(uid,sid))')
    c.execute('CREATE TABLE turns (uid TEXT NOT NULL,sid TEXT NOT NULL,rid TEXT NOT NULL,request_hash TEXT NOT NULL,response TEXT NOT NULL,PRIMARY KEY(uid,sid,rid),FOREIGN KEY(uid,sid) REFERENCES sessions(uid,sid) ON DELETE CASCADE)')
   elif c.execute('PRAGMA application_id').fetchone()[0]!=1280389428:raise IntegrationError(409,'not_preview_database')
 @contextmanager
 def connection(self):
  with closing(sqlite3.connect(self.path,timeout=10)) as c:
   c.row_factory=sqlite3.Row;c.execute('PRAGMA foreign_keys=ON')
   with c:yield c
 def snapshot(self,uid):
  try:
   rev,raw=self.provider(uid)
   if type(rev)!=int or rev<0:raise ValueError('revision')
   if raw is None:raw={'quests':[],'completions':{},'moved':{},'checks':{},'notes':[],'passes':[],'claimed':[],'spent':0,'frame':'default'}
   if len(encode(raw).encode())>2_000_000:raise ValueError('size')
   if not isinstance(raw.get('completions'),dict):raise ValueError('completions')
   for k in ('moved','checks'):
    if k in raw and not isinstance(raw[k],dict):raise ValueError(k)
   base=validate(raw)
   for q in base['quests']:
    for key,limit in [('months',12),('monthDays',31)]:
     if key in q and (not isinstance(q[key],list) or any(type(x)!=int or not 1<=x<=limit for x in q[key])):raise ValueError(key)
   return rev,base,digest(base)
  except (ValueError,TypeError,AttributeError,KeyError,OverflowError) as e:raise IntegrationError(422,'invalid_catalog') from e
 def load(self,c,uid,sid):
  row=c.execute('SELECT * FROM sessions WHERE uid=? AND sid=?',(uid,sid)).fetchone()
  if not row:raise IntegrationError(404,'session_not_found')
  return row
 def hydrate(self,row,uid):
  rev,base,h=self.snapshot(uid)
  if (rev,h)!=(row['source_revision'],row['source_hash']):raise IntegrationError(409,'catalog_changed_start_new_session')
  s=row['content']
  if len(s.encode())>MAX_BYTES or checksum(s)!=row['checksum']:raise IntegrationError(409,'session_corrupt')
  try:return restore(json.loads(s),base,self.day(),self.analyze,self.assistant_class)
  except (ValueError,TypeError,KeyError) as e:raise IntegrationError(409,'session_invalid') from e
 def view(self,a,row,revision):
  from conversation37 import cards
  rows=list(a.dialogue.items.values())
  return {'api_version':VERSION,'session_id':row['sid'],'revision':revision,'catalog_revision':row['source_revision'],'simulation_only':True,'can_apply':False,'date':a.today.isoformat(),'notice':a.session_notice,'drafts':cards(rows) if self.mobile_cards else rows,'resolved_dates':a.resolved_dates(),'pending_change':{k:v for k,v in a.pending.items() if k not in ('base','journal')} if a.pending else None,'simulated_journal':a.journal,'awaiting_clarification':bool(a.wait or a.dialogue.waiting)}
 def create(self,uid):
  ensure_uid(uid);rev,base,h=self.snapshot(uid);sid=uuid.uuid4().hex;a=self.assistant_class(base,self.day(),self.analyze);s=encode(payload(a))
  with self.connection() as c:c.execute('INSERT INTO sessions VALUES(?,?,?,?,?,?,?)',(uid,sid,0,rev,h,s,checksum(s)))
  return self.view(a,{'sid':sid,'source_revision':rev},0)
 def get(self,uid,sid):
  ensure_uid(uid)
  with self.connection() as c:
   row=self.load(c,uid,sid)
   answer=self.view(self.hydrate(row,uid),row,row['revision'])
   if self.mobile_cards:
    # Keep the last visibility setting on refresh, without replaying the reply.
    last=c.execute('SELECT response FROM turns WHERE uid=? AND sid=? ORDER BY rowid DESC LIMIT 1',(uid,sid)).fetchone()
    if last and json.loads(last[0]).get('result',{}).get('tasks_only'):
     # The 0.7 app adds a chat bubble for any result object, including
     # an empty one. Return only the visible rows for this refresh.
     answer['drafts']=[q for q in answer['drafts'] if q['status'] in ('draft','confirmed')]
   return answer
 def finish_turn(self,c,uid,response):
  # Device-only changes share the turn transaction and retry ID.
  pass
 def turn(self,uid,sid,revision,rid,text):
  ensure_uid(uid)
  if type(revision)!=int or revision<0 or not isinstance(rid,str) or not re.fullmatch(r'[A-Za-z0-9_-]{8,80}',rid):raise IntegrationError(422,'invalid_request')
  if not isinstance(text,str) or not text.strip() or len(text)>MAX_TEXT:raise IntegrationError(422,'invalid_text_length')
  request_hash=digest([revision,text])
  with self.lock,self.connection() as c:
   c.execute('BEGIN IMMEDIATE');row=self.load(c,uid,sid)
   existing=c.execute('SELECT request_hash,response FROM turns WHERE uid=? AND sid=? AND rid=?',(uid,sid,rid)).fetchone()
   if existing:
    if existing['request_hash']!=request_hash:raise IntegrationError(409,'request_id_reused')
    # Return the original response only if it still refers to the same current revision and day.
    a=self.hydrate(row,uid);old=json.loads(existing['response'])
    if old['revision']!=row['revision'] or old['date']!=a.today.isoformat():raise IntegrationError(409,'request_already_processed_refresh')
    return old
   if row['revision']!=revision:raise IntegrationError(409,'session_revision_conflict')
   if revision>=MAX_TURNS:raise IntegrationError(409,'session_turn_limit')
   a=self.hydrate(row,uid)
   result=a.handle(text)
   # Verify snapshot again before recording a simulated operation.
   rev,_,h=self.snapshot(uid)
   if (rev,h)!=(row['source_revision'],row['source_hash']):raise IntegrationError(409,'catalog_changed_start_new_session')
   if self.day()!=a.today.isoformat():raise IntegrationError(409,'date_changed_retry')
   s=encode(payload(a))
   if len(s.encode())>MAX_BYTES:raise IntegrationError(413,'session_too_large')
   restore(json.loads(s),a.base,a.today.isoformat(),self.analyze,self.assistant_class)
   response=self.view(a,row,revision+1);response['result']=result
   if result.get('can_apply') is not False:raise IntegrationError(500,'unexpected_write_capability')
   self.render_turn(result,text)
   if result['kind']=='support' and not getattr(a,'_resumed38',False):
    response.update(drafts=[],resolved_dates=[],pending_change=None,simulated_journal=[])
   self.finish_turn(c,uid,response)
   serialized=encode(response)
   if len(serialized.encode())>MAX_BYTES:raise IntegrationError(413,'response_too_large')
   c.execute('UPDATE sessions SET revision=?,content=?,checksum=? WHERE uid=? AND sid=?',(revision+1,s,checksum(s),uid,sid))
   c.execute('INSERT INTO turns VALUES(?,?,?,?,?)',(uid,sid,rid,request_hash,serialized))
   return json.loads(serialized)
 def delete(self,uid,sid,revision):
  ensure_uid(uid)
  with self.connection() as c:
   c.execute('BEGIN IMMEDIATE');row=self.load(c,uid,sid)
   if type(revision)!=int or revision!=row['revision']:raise IntegrationError(409,'session_revision_conflict')
   c.execute('DELETE FROM sessions WHERE uid=? AND sid=?',(uid,sid))
  return {'deleted':True,'simulation_only':True,'can_apply':False}

class MobileService37(Service):
 """Presentation layer for the pre-existing LifeQuest 0.7 Flutter client."""
 mobile_cards=True

 def view(self,a,row,revision):
  result=super().view(a,row,revision)
  result['engine_version']=37
  if revision==0 and not result.get('notice'):
   result['notice']='Conectado a LifeQuest AI 37 en tu PC.'
  return result


from assistant38 import Assistant38

class MobileService38(Service):
 """Filter on the PC so Flutter 0.7 can keep undecided items in tasks view."""
 assistant_class=Assistant38

 def view(self,a,row,revision):
  from conversation38 import cards
  result=super().view(a,row,revision)
  result['engine_version']=38
  if revision==0 and not result.get('notice'):
   result['notice']='Conectado a LifeQuest AI 38 en tu PC.'
  if getattr(a,'_support28',False):
   result.update(drafts=[],resolved_dates=[],pending_change=None,simulated_journal=[])
  else:
   result['drafts']=cards(result['drafts'],a.dialogue.task_view)
   result['awaiting_clarification'] |= any(r['status']=='pending' and r['details'].get('clock_choices') is not None for r in result['drafts'])
  return result

 def render_turn(self,result,text):
  from conversation38 import render
  result['answer']=render(result,text)
  # 0.7's legacy flag removes every pending row, even when it is a task.
  result['tasks_only']=False

from assistant39 import Assistant39

class MobileService39(MobileService38):
 """Spanish dictation for the same local-only client and schema."""
 assistant_class=Assistant39

 def view(self,a,row,revision):
  result=super().view(a,row,revision)
  result['engine_version']=39
  if revision==0 and result.get('notice')=='Conectado a LifeQuest AI 38 en tu PC.':
   result['notice']='Conectado a LifeQuest AI 39 en tu PC.'
  return result
