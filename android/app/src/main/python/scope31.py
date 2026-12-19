"""Conservative recovery of explicitly bounded, otherwise missing activities.
Firm coordination requires exact independent date/time slots and strong neural
span evidence. Tentative standalone clauses remain tentative, never firm.
"""
import re
from copy import deepcopy
from scoped import fold_offsets
from scope20 import DATE,TIME
from discourse_dev import record,infinitive,overlaps,KEYS
from dialogue8 import schedule
from ownership19 import DETAILS

PAIR=re.compile(rf'\s*(?:tengo que|debo|necesito)\s+(?P<a>[a-z][a-z ]{{2,90}}?)\s+(?P<sa>{DATE}\s+{TIME})\s+y\s+(?P<b>[a-z][a-z ]{{2,90}}?)\s+(?P<sb>{DATE}\s+{TIME})\s*[.!]?\s*')
BLOCK=re.compile(r'\b(?:no|ni|tampoco|pero|aunque|si|cuando|quiza|igual|o|tengo|debo|necesito|quiero|otro|otra|mejor|rectifico|perdon|despues|luego|hoy|manana|ayer)\b')
# Common first-person/subjunctive forms, only inside an explicit uncertainty clause.
# Ambiguous subject or coordination is deliberately not recovered.
VERBS='vaya pase visite revise prepare lea escriba estudie repase limpie ordene compre recoja lleve llame haga ponga guarde envie entregue riegue cocine salga entre busque termine empiece acabe pruebe mire consulte imprima pinte arregle cambie monte lave'.split()
MAYBE=re.compile(r'\s*(?:quiza[s]?|tal vez|a lo mejor)\s+(?P<act>(?:'+ '|'.join(VERBS)+r')\s+[a-z0-9][a-z0-9 ,]{1,100}?)(?:\s+(?P<condition>(?:si|cuando|en cuanto)\s+[a-z0-9][a-z0-9 ,]{1,100}))?\s*')
MAYBE_BLOCK=re.compile(r'\b(?:no|ni|tampoco|pero|aunque|o|y|ella|el mismo|ellos|ellas|usted|ustedes|nosotros|vosotros|alguien|dijo|dice|quizas?|igual|tal vez|hoy|manana|ayer|deberia|mejor)\b')

def allrows(p):return [r for k in KEYS for r in p.get(k,[])]
def recover_pair(text,n,p):
 m=PAIR.fullmatch(n)
 if not m:return
 specs=[]
 for name,slot in [('a','sa'),('b','sb')]:
  a,b=m.span(name);x,y=m.span(slot)
  if not infinitive(n[a:b]) or BLOCK.search(n[a:b]):return
  f,clear,ev,unc=schedule(text[x:y]);
  if clear or unc or set(f)!={'date','time'}:return
  touching=[r for r in allrows(p) if overlaps(a,y,r)]
  if len(touching)>1:return
  if touching:
   r=touching[0]
   if r not in p['tasks'] or r['source']!=[a,b] or r.get('state')!='firm' or r.get('fields')!=f or any(r.get(k) for k in DETAILS):return
  else:
   if not any(e.get('state')=='firm' and e.get('score',0)>=.95 and e.get('start')==a and e.get('end')==b for e in p.get('raw',[])):return
  specs.append((a,b,x,f,ev,touching))
 if not any(s[-1] for s in specs):return
 for a,b,x,f,ev,old in specs:
  if old:continue
  q=record(text,a,b,'firm',f,'explicit_dated_coordination31');q['evidence']=[{**e,'source':[e['source'][0]+x,e['source'][1]+x]} for e in ev];p['tasks'].append(q)
 p['tasks'].sort(key=lambda r:r['source'])

def recover_pending(text,n,p):
 # Only separately punctuated clauses, not subordinate clauses of previous orders.
 for s in re.finditer(r'[^.!?;\n]+',n):
  m=MAYBE.fullmatch(s.group())
  if not m:continue
  a,b=(s.start()+v for v in m.span('act'))
  act=n[a:b]
  if MAYBE_BLOCK.search(act) or re.search(r'\b(?:a las|sobre las|cada|todos los|por la|durante)\b',act):continue
  # Do not silently duplicate, override or reclassify any existing row in the clause.
  if any(overlaps(s.start(),s.end(),r) for r in allrows(p)):continue
  # A preceding reported-speech sentence can supply a third-person subject.
  previous=n[:s.start()].rstrip(' .;\n')
  if re.search(r'\b(?:dijo|dice|comento|cuenta|cree|piensa|segun|ella|ellos|ellas|usted)\b[^.!?;]*$',previous):continue
  q=record(text,a,b,'conditional' if m['condition'] else 'possible',source_rule='explicit_tentative_clause31')
  if m['condition']:
   x,y=(s.start()+v for v in m.span('condition'))
   q.update(condition=text[x:y],condition_source=[x,y])
  p.setdefault('pending',[]).append(q)
 p['pending'].sort(key=lambda r:r['source'])

def refine(text,proposal):
 if not text or len(text)>12000 or re.search(r'[¿?"«»“”]',text):return proposal
 n=fold_offsets(text);p=deepcopy(proposal)
 recover_pair(text,n,p);recover_pending(text,n,p)
 return p
