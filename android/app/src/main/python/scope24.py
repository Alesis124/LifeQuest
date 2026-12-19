"""Literal rescheduling and interval ownership. Only existing firm tasks."""
import re
from copy import deepcopy
from scoped import fold_offsets
from scope22 import simple,HEAD,unsafe_before
from scope20 import DATE,TIME,DURSLOT
from discourse_dev import add_e,remove_field
from dialogue8 import schedule

POSTPONE=re.compile(rf'\s+(?P<clock>{TIME})\s*[, ]+pero\s+(?P<done>hoy ya (?:lo|la) (?:hice|he hecho))\s*[,; ]+no (?:me )?(?:lo|la) (?:metas|pongas|apuntes) hoy\s*[,; ]+(?:deja(?:lo|la)|pon(?:lo|la)|pasa(?:lo|la)) para\s+(?P<date>{DATE})\b')
AFTER=re.compile(r'\s*(?:[.!?;]|$|,?\s*(?:luego|despues|ademas|y tambien)\b)')
CLOCK_PREFIX=re.compile(rf'\b(?:luego|despues|ademas)\s+(?P<clock>{TIME})\s+(?:tengo que|debo|necesito|quiero|me toca)\s*$')

def refine(text,proposal):
 if len(text)>12000 or text.lstrip().startswith('¿'):return proposal
 n=fold_offsets(text);p=deepcopy(proposal);tasks=p['tasks']
 for q in tasks:
  if not simple(q,text):continue
  a,b=q['source'];f=q['fields'];h=next((x for x in HEAD.finditer(n[:a]) if x.end()==a),None)
  if not h or unsafe_before(n,h.start()):continue
  m=POSTPONE.match(n[b:]);
  if not m or not AFTER.match(n[b+m.end():]) or re.match(r'\s*[,.; ]*(?:si|aunque|pero|o|no|mejor|rectifico)\b',n[b+m.end():]):continue
  if set(f)-{'date','time'} or not f.get('time') or f.get('date') or m['date'] in ('hoy','ayer'):continue
  lo,cl,ev,unc=schedule(text[b+m.start('clock'):b+m.end('clock')]);
  if cl or unc or lo.get('time')!=f['time']:continue
  lo,cl,ev,unc=schedule(text[b+m.start('date'):b+m.end('date')]);
  if cl or unc or set(lo)!={'date'}:continue
  f['date']=lo['date'];add_e(q,text,b+m.start('date'),b+m.end('date'),'date');q['completed_occurrence']={'field':'completed_occurrence','text':text[b+m.start('done'):b+m.end('done')],'source':[b+m.start('done'),b+m.end('done')]}
 # Explicit later clock must not be inherited from the beginning of an interval.
 ordered=sorted(tasks,key=lambda x:x['source'])
 for q,r in zip(ordered,ordered[1:]):
  if not simple(r,text) or q.get('state')!='firm' or not q['fields'].get('end_time'):continue
  a,b=q['source'];c,d=r['source'];m=CLOCK_PREFIX.search(n[b:c]);
  dur=re.match(rf'\s+{DURSLOT}\b',n[d:])
  if not m or not dur or re.match(r'\s*[,.; ]*(?:si|aunque|pero|o|no|mejor|rectifico)\b',n[d+dur.end():]):continue
  if set(r['fields'])!={'time','duration'} or r['fields']['time']!=q['fields'].get('time'):continue
  if not all(e['source'][1]<=b+m.start() for e in r['evidence'] if e['field']=='time'):continue
  x,y=b+m.start('clock'),b+m.end('clock');lo,cl,ev,unc=schedule(text[x:y]);
  if cl or unc or set(lo)!={'time'}:continue
  remove_field(r,'time');r['fields']['time']=lo['time'];r['evidence'].extend({**e,'source':[x+e['source'][0],x+e['source'][1]]} for e in ev)
 return p
