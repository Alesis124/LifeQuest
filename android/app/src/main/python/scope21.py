"""Conservative source-anchored repairs for explicit negation and corrections."""
import re
from copy import deepcopy
from scoped import fold_offsets
from ownership19 import DETAILS
from discourse_dev import add_e, remove_field
from scope20 import DATE, WEEK, REPEAT, DURSLOT, SLOT
from dialogue8 import schedule

EXCLUDED=re.compile(r'\s*[, ]*\b(?:tampoco\s*[,;.]?\s*(?:eso\s+)?solo si\b|no me lo (?:apuntes|pongas|metas)\b)')
CORR=re.compile(rf'\s+(?:{DATE}\s+)?a las? (?P<old>(?:[01]?\d|2[0-3]):[0-5]\d)\s*[,; ]+(?:(?:bueno|espera|perdon[a]?)\s*[,; ]+)*no\s*[,; ]+(?:(?:espera|perdon[a]?)\s*[,; ]+)*(?:mejor\s+)?a las? (?P<new>(?:[01]?\d|2[0-3]):[0-5]\d)\b')
PREFIX=re.compile(rf'(?<!\w)(?P<slots>{SLOT}(?:\s*[, ]+{SLOT}){{0,2}})\s*[, ]+(?:tengo que|debo|necesito|me toca|quiero|si que tengo que)\s+')
SUFFIX=re.compile(rf'\s*(?:[, ]*(?:tambien\s+)?(?:{SLOT}|{DURSLOT}))*')

def refine(text,proposal):
 n=fold_offsets(text);p=deepcopy(proposal);tasks=p.get('tasks',[])
 if text.lstrip().startswith('¿') or len(text)>12000:return proposal
 for q in list(tasks):
  a,b=q['source'];f=q['fields']
  if q.get('state')!='firm' or text[a:b]!=q['title'] or any(q.get(k) for k in DETAILS):continue
  if EXCLUDED.match(n[b:]) and not re.search(r'\b(?:no solo|no solamente)\b',n[max(0,a-30):a]):
   tasks.remove(q);q['state']='excluded';p.setdefault('excluded',[]).append(q);continue
  m=CORR.match(n[b:]);
  if m and set(f)<={'date','time'} and f.get('time')==[m['old'].zfill(5)]:
   tail=n[b+m.end():b+m.end()+60]
   if not re.match(r'\s*[,; ]*(?:no\b|mejor\b|perdon\b|rectifico\b|o a las)',tail):
    remove_field(q,'time');q['fields']['time']=[m['new'].zfill(5)];add_e(q,text,b+m.start('new'),b+m.end('new'),'time')
 heads=list(PREFIX.finditer(n))
 for q in tasks:
  a,b=q['source'];f=q['fields']
  if q.get('state')!='firm' or text[a:b]!=q['title'] or any(q.get(k) for k in DETAILS):continue
  h=next((x for x in reversed(heads) if x.end()==a),None)
  if not h:continue
  l=h.start();prefix=h['slots'];right=b+SUFFIX.match(n[b:]).end()
  if any(r is not q and r['source'][0]<right and l<r['source'][1] for r in tasks):continue
  if re.match(r'\s*[,; ]*(?:o\b|pero\b|aunque\b|si\b|mejor\b|rectifico\b|no\s*,|otra vez\b|eso mismo\b)',n[right:]):continue
  if re.search(r'\b(?:no|quizas?|igual|podria|si|dijo que)\s*$',n[max(0,l-25):l]):continue
  local,clear,ev,unc=schedule(text[l:b]);dates=local.get('date',[])
  if clear or unc or len(dates)>1:continue
  old=[e for e in q.get('evidence',[]) if e['field']=='date']
  if dates and f.get('date')!=dates and not any(l<=e['source'][0]<right and e['text'] not in [x['text'] for x in ev if x['field']=='date'] for e in old):
   remove_field(q,'date');q['fields']['date']=dates
   q['evidence'].extend({**e,'source':[e['source'][0]+l,e['source'][1]+l]} for e in ev if e['field']=='date')
  elif not dates and old and all(e['source'][1]<=l for e in old) and re.search(REPEAT+'|'+WEEK,prefix) and not re.search(DATE,n[b:right]):
   remove_field(q,'date')
 return p

# A daily recurrence immediately before the period of the next task must not
# overwrite the explicitly stated weekdays of the previous task.
DAILY_PREFIX=re.compile(rf'(?P<repeat>{REPEAT})\s*[, ]+(?:por la (?:manana|tarde|noche))\s*[, ]+(?:tengo que|debo|necesito|me toca|quiero)\s*$')

def recurrence_ownership(text,p):
 n=fold_offsets(text);tasks=sorted(p.get('tasks',[]),key=lambda q:q['source']);out=deepcopy(p)
 # operate on copied rows only
 tasks=sorted(out.get('tasks',[]),key=lambda q:q['source'])
 for q,r in zip(tasks,tasks[1:]):
  a,b=q['source'];c,d=r['source'];f=q['fields'];g=r['fields']
  if b>c or text[a:b]!=q['title'] or text[c:d]!=r['title'] or any(x.get('state')!='firm' or any(x.get(k) for k in DETAILS) for x in (q,r)):continue
  if not f.get('days') or g.get('days') or g.get('repeat') or not g.get('period'):continue
  m=DAILY_PREFIX.search(n[b:c]);
  if not m:continue
  x,y=b+m.start('repeat'),b+m.end('repeat')
  if not any(e['field']=='repeat' and e['source']==[x,y] for e in q.get('evidence',[])):continue
  if f.get('repeat')!=[text[x:y]] or not any(e['field']=='days' and e['source'][1]<=a for e in q.get('evidence',[])):continue
  remove_field(q,'repeat');f['repeat']=['cada semana'];g['repeat']=[text[x:y]];add_e(r,text,x,y,'repeat')
 return out
