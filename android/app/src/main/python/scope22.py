"""Conservative local ownership and explicit recurrence resolution.
Uses existing activity anchors and literal temporal evidence. No external model or writes.
"""
import re
from copy import deepcopy
from scoped import fold_offsets
from scope21 import EXCLUDED
from scope20 import SLOT, DURSLOT, REPEAT, WEEK, PERIOD, TIME, DATE, FIELDS
from dialogue8 import schedule
from discourse_dev import add_e, remove_field, record, infinitive
from ownership19 import DETAILS
from text_features import norm

CUE=r'(?:lo que si (?:quiero apuntar es|necesito es|quiero es)|lo unico que si es fijo es|si que tengo que|tengo que|debo|necesito|me toca|quiero|apuntame|anotame)'
HEAD=re.compile(rf'\b(?P<prefix>(?:{SLOT}\s*[, ]+){{0,4}}){CUE}\s+')
SINGLE=re.compile(SLOT)
TAIL=re.compile(rf'(?:\s*[, ]+(?:tambien\s+)?(?:{DURSLOT}|{SLOT}))*')
TRIM=re.compile(rf'\s*[, ]+(?={DURSLOT}\b|{REPEAT}\b|{TIME}\b|{PERIOD}\b|{DATE}\b)')
# A duration introducer accidentally left in the title by span segmentation.
STRANDED=re.compile(r'\s+(?:durante|que me lleva|me lleva|tardo)$')
BOUNDARY=re.compile(r'\s*(?:[.!?;\n]|$|,?\s*(?:y\s+)?(?:luego|despues|ademas|tambien tengo que|no me (?:apuntes|pongas|metas)|olvidate de|lo que si|por otra parte)\b)')
UNSAFE_BEFORE=re.compile(r'\b(?:no|ni|tampoco|quizas?|igual|podria|si|cuando|aunque|dice que|dijo que|no se si|a ver si|a lo mejor)\s*(?:\w+\s+){0,3}$')
UNSAFE_AFTER=re.compile(r'\s*[,.; ]*\b(?:pero|aunque|si|cuando|o|mejor|rectifico|perdon|no\s*,|no (?:lo|la) (?:apuntes|pongas|metas)|eso mismo|lo mismo|otra vez)\b')
REF=re.compile(rf'\s*[,.; ]+(?:(?:ah|bueno|espera)\s*[,.; ]+)*(?:que\s+)?(?:eso mismo|lo mismo|lo)\s+(?:(?:lo\s+)?(?:tengo que|debo|quiero)\s+hacer\s+|(?:lo\s+)?hago\s+|(?:lo\s+)?hare\s+|vuelvo a hacer\s+)?(?P<ref>(?:otra vez|de nuevo|una segunda vez|la segunda vez))\s+a las?\s+(?P<h1>\d{{1,2}}:[0-5]\d)(?:\s+y\s+(?P<ref2>(?:una|la) tercera vez)\s+a las?\s+(?P<h2>\d{{1,2}}:[0-5]\d))?(?:\s*[, ]+{REPEAT})?')

META_END=re.compile(r'\bno se (?:ni )?(?:como|por donde) (?:contar(?:te(?:lo|la|los|las)?|lo|la)?|explicar(?:te(?:lo|la|los|las)?|lo|la|me)?|decir(?:te(?:lo|la|los|las)?|lo|la)?|empezar)\s*$')
def unsafe_before(n,pos):
 segment=n[max(0,pos-60):pos]
 return bool(UNSAFE_BEFORE.search(segment) and not META_END.search(segment) and not re.search(r'[.!?;]\s*$',segment))

COORD=re.compile(rf'(?P<a>[a-z][a-z0-9 ]{{2,100}}?)\s+(?P<first>{DATE}\s+{TIME})\s+y\s+(?P<b>[a-z][a-z0-9 ]{{2,100}}?)\s+(?P<second>{DURSLOT})(?=\s|[.!?;]|$)')
TITLE_UNSAFE=re.compile(rf'\b(?:no|ni|tampoco|pero|aunque|si|cuando|quiza|igual|o|tengo que|debo|necesito|quiero|apunta|apuntame|luego|despues|{DATE}|{REPEAT}|{PERIOD})\b')

def recover_coord(text,n,p,heads):
 # Recover only coordinated concrete infinitives under an unambiguous positive
 # cue. Require literal schedule boundaries and firm neural evidence for both.
 for h in heads:
  if h['prefix']:continue
  # An explicit contrast may follow a completed description of a habit, even
  # when voice transcription omitted punctuation. Do not waive conditional guards
  # for a bare conditional preface or a quoted instruction.
  contrast=re.match(r'lo que si (?:necesito es|quiero es|quiero apuntar es)\s*$',h.group())
  pre=n[max(0,h.start()-240):h.start()]
  completed_habit=bool(re.search(r'\b(?:eso|esto)\s+(?:es\s+)?(?:lo que\s+)?(?:suelo|acostumbro a)\s+\w+(?:\s+\w+){0,8}\s*$',pre))
  prior_rejection=bool(re.search(r'\b(?:no quiero que me (?:apuntes|pongas|metas)|no me (?:apuntes|pongas|metas)|ni tampoco)\b',pre))
  if unsafe_before(n,h.start()) and not (contrast and completed_habit and prior_rejection):continue
  m=COORD.match(n,h.end())
  if not m:continue
  if re.match(r'\s*[,.; ]*(?:pero|aunque|si|cuando|o|mejor|rectifico|no (?:lo|la) (?:apuntes|pongas|metas))\b',n[m.end():]):continue
  if not re.match(r'\s*(?:[.!?;]|$|,?\s*(?:y\s+)?(?:olvidate de|no me (?:apuntes|pongas)|luego|despues|ademas)\b)',n[m.end():]):continue
  specs=[]
  for title,slot in [('a','first'),('b','second')]:
   a,b=m.span(title);x,y=m.span(slot)
   if not infinitive(n[a:b]) or TITLE_UNSAFE.search(n[a:b]) or not 2<=len(n[a:b].split())<=12:break
   local,clear,ev,unc=schedule(text[x:y])
   if clear or unc or set(local)!=({'date','time'} if title=='a' else {'duration'}):break
   raw=[e for e in p.get('raw',[]) if e['start']==a and e['end']<=b and e['state']=='firm' and e['score']>=.85]
   if not raw:break
   # Don't overturn an explicit negative/conditional or third-person interpretation.
   if any(r['source'][0]<b and a<r['source'][1] for k in ('excluded','pending','habits','modifications','preferences') for r in p.get(k,[])):break
   old=[r for r in p['tasks'] if r['source'][0]<b and a<r['source'][1]]
   if len(old)>1 or any(r['source'][0]!=a or r['source'][1]>y or not simple(r,text) for r in old):break
   specs.append((a,b,x,local,ev,old))
  if len(specs)!=2 or not any(s[-1] for s in specs):continue
  for a,b,x,local,ev,old in specs:
   if old:q=old[0];q.update(source=[a,b],title=text[a:b],text=text[a:b])
   else:q=record(text,a,b,'firm',source_rule='explicit_coordinated_neural22');p['tasks'].append(q)
   set_local(q,local,ev,x)

def simple(q,t):
 a,b=q['source'];return q.get('state')=='firm' and t[a:b]==q['title'] and not any(q.get(k) for k in DETAILS) and not set(q['fields'])-FIELDS

def set_local(q,fields,ev,offset):
 q['fields']=fields;q['evidence']=[e for e in q.get('evidence',[]) if e['field'] not in FIELDS]+[{**e,'source':[e['source'][0]+offset,e['source'][1]+offset]} for e in ev]
 q['source_rule_scope']='local_clause22'

def refine(text,proposal):
 if not text.strip() or len(text)>12000 or text.lstrip().startswith('¿'):return proposal
 n=fold_offsets(text);p=deepcopy(proposal);tasks=p.get('tasks',[])
 # The negative marker may be inside the recognized span instead of after it.
 # Only a complete postposed exclusion is moved, not a vague 'tampoco'.
 for q in list(tasks):
  if not simple(q,text):continue
  a,b=q['source'];m=re.search(r'\s+tampoco\s*$',n[a:b])
  if not m:continue
  end=a+m.start()
  if not EXCLUDED.match(n[end:]) or re.search(r'\b(?:no solo|no solamente)\b',n[max(0,a-40):a]):continue
  q.update(source=[a,end],title=text[a:end],text=text[a:end],state='excluded');tasks.remove(q);p.setdefault('excluded',[]).append(q)
 heads=list(HEAD.finditer(n));recover_coord(text,n,p,heads);ordered=sorted(tasks,key=lambda q:q['source']);regions=[]
 for q in ordered:
  if not simple(q,text):continue
  a,b=q['source'];h=next((x for x in reversed(heads) if x.end()==a),None)
  if h is None:continue
  l=h.start();prefix=h['prefix'];slots=list(SINGLE.finditer(prefix));prev=next((r for r in reversed(ordered) if r is not q and r['source'][1]<=l and simple(r,text)),None)
  # In unpunctuated speech, a clock immediately after the previous title is
  # its suffix, not a prefix of the following recurring instruction.
  if prev and slots and len(slots)>1 and re.fullmatch(r'\s*',n[prev['source'][1]:l]):
   first,second=slots[0].group(),slots[1].group()
   prevhead=next((x for x in reversed(heads) if x.end()==prev['source'][0]),None)
   split_clock=re.fullmatch(TIME,first) and re.fullmatch(rf'(?:{REPEAT}|{WEEK}|{PERIOD})',second)
   split_daily=re.fullmatch(REPEAT,first) and re.fullmatch(PERIOD,second) and prevhead and re.search(TIME,prevhead['prefix']) and not re.search(rf'(?:{REPEAT}|{WEEK})',prevhead['prefix'])
   if split_clock or split_daily:l+=slots[1].start();prefix=n[l:h.start()+len(h['prefix'])]
  if unsafe_before(n,l):continue
  # Never reinterpret a recurring title with an embedded alternative or condition.
  tr=TRIM.search(n[a:b]);stranded=STRANDED.search(n[a:b]);end=a+tr.start() if tr else a+stranded.start() if stranded else b
  if end<=a or not n[a:end].strip() or re.search(r'\b(?:si|cuando|aunque|o)\b',n[a:end]):continue
  regions.append((q,a,b,l,prefix,end))
 # Determine right edges using subsequent explicit prefixes, including unpunctuated ones.
 for q,a,b,l,prefix,end in regions:
  rights=[l2 for r,a2,b2,l2,pr,e2 in regions if r is not q and a2>a and l2>=end]
  limit=min(rights+[len(n)]);m=TAIL.match(n,end,limit);right=m.end()
  if right< b and end==b:continue
  tail=n[right:limit]
  if right<limit and not BOUNDARY.match(tail) and not (rights and re.fullmatch(r'\s*[, ]*(?:(?:y\s+)?tambien|y)\s*',tail)):continue
  if UNSAFE_AFTER.match(n[right:]):continue
  if any(r is not q and r['source'][0]<right and l<r['source'][1] and not (r['source'][0]==a and r.get('reference')) for r in tasks):continue
  local,clear,ev,unc=schedule(text[l:right]);f=q['fields']
  if not local or clear or unc or set(local)-FIELDS:continue
  if not (prefix or set(local)&{'duration','repeat','days','period'}):
   # Independent dated instruction may lose only duplicated evidence from an
   # earlier independently scheduled clause, never an unsupported field.
   extras=set(f)-set(local)
   if set(local)!={'date','time'} or not extras or not extras<={'duration','repeat','period','days'}:continue
   if not all(any(r is not q and r['source'][1]<=l and any(z['field']==e['field'] and z['source']==e['source'] for z in r.get('evidence',[])) for r in tasks) for e in q.get('evidence',[]) if e['field'] in extras):continue
  # A local clause with a date but no explicit repeat cannot erase a legitimate
  # inherited recurrence unless its evidence belongs to another independent task.
  if any(k not in local and not [e for e in q.get('evidence',[]) if e['field']==k] and not (k=='repeat' and f.get('days')) for k in f):continue
  if any(k not in local and any(l<=e['source'][0]<right for e in q.get('evidence',[]) if e['field']==k) for k in f):continue
  set_local(q,local,ev,l)
  if end!=b:q.update(source=[a,end],title=text[a:end],text=text[a:end])
 # For adjacent independent clauses with an explicitly owned slot, remove
 # duplicate foreign evidence only when the receiving clause has no such slot.
 for q,a,b,l,prefix,end in regions:
  if q not in tasks or not simple(q,text):continue
  a,b=q['source'];rights=[l2 for r,a2,b2,l2,pr,e2 in regions if r is not q and a2>a and l2>=b];limit=min(rights+[len(n)])
  right=TAIL.match(n,b,limit).end();local,cl,ev,unc=schedule(text[l:right]);f=q['fields']
  if cl or unc or not local or not (prefix or set(local)=={'date','time'}):continue
  if UNSAFE_AFTER.match(n[right:]):continue
  if right<limit and not BOUNDARY.match(n[right:limit]) and not (rights and re.fullmatch(r'\s*[, ]*(?:(?:y\s+)?tambien|y)\s*',n[right:limit])):continue
  for k in set(f)-set(local):
   if k not in ('time','duration','period','repeat','date','days'):continue
   es=[e for e in q.get('evidence',[]) if e['field']==k]
   if not es or not all(not l<=e['source'][0]<right for e in es):continue
   if all(any(r is not q and r['source'][1]<=l and r['fields'].get(k) and any(z['field']==k and z['source']==e['source'] for z in r.get('evidence',[])) for r in tasks) for e in es):remove_field(q,k)
 # Coordinated activities with separate literal date/clock and duration.
 # Only split already firm activities; a time cannot migrate to the duration clause.
 for q,r in zip(sorted(tasks,key=lambda x:x['source']),sorted(tasks,key=lambda x:x['source'])[1:]):
  if not all(simple(x,text) for x in (q,r)):continue
  a,b=q['source'];c,d=r['source'];gap=n[b:c]
  if not re.fullmatch(rf'\s+{DATE}\s+{TIME}\s+y\s+',gap):continue
  trimmed=STRANDED.search(n[c:d]);end=c+trimmed.start() if trimmed else d
  dur= re.match(rf'\s+{DURSLOT}\b',n[end:])
  if not dur:continue
  f,cl,ev,unc=schedule(text[b:c]);g,gcl,gev,gunc=schedule(text[end:end+dur.end()])
  if cl or unc or gcl or gunc or set(f)!={'date','time'} or set(g)!={'duration'}:continue
  if set(q['fields'])-{'date','time'} or set(r['fields'])-{'date','time','duration'}:continue
  if any(e['field'] in ('date','time') and not b<=e['source'][0]<c for x in (q,r) for e in x.get('evidence',[])):continue
  set_local(q,f,ev,b);set_local(r,g,gev,end)
  if trimmed:r.update(source=[c,end],title=text[c:end],text=text[c:end])
 # Explicit recurrence references with a unique, already firm antecedent.
 for q in list(tasks):
  if not simple(q,text):continue
  a,b=q['source'];first=TAIL.match(n,b);right=first.end();m=REF.match(n,right)
  if not m:continue
  if UNSAFE_AFTER.match(n[m.end():]) or not BOUNDARY.match(n[m.end():]):continue
  # The first clause must itself contain one recurrence and one clock.
  h=next((x for x in reversed(heads) if x.end()==a),None)
  if not h or unsafe_before(n,h.start()):continue
  f,clear,ev,unc=schedule(text[h.start():right]);
  if clear or unc or set(f)-{'repeat','time'} or not f.get('repeat') or len(f.get('time',[]))!=1:continue
  hs=[m['h1'].zfill(5)]+([m['h2'].zfill(5)] if m['h2'] else [])
  if any(int(v[:2])>23 for v in hs) or len(set(hs+[f['time'][0]]))!=len(hs)+1:continue
  siblings=[r for r in tasks if r is not q and r.get('referent_source') and r['referent_source'][0]==a and a<r['referent_source'][1]<=b and right<=r['source'][0]<m.end()]
  if any(r['source'][0]<m.end() and b<r['source'][1] and r is not q and r not in siblings for r in tasks):continue
  if any(r['source'][0]<m.end() and b<r['source'][1] and r.get('state') not in ('reference',) for k in ('excluded','pending','habits','modifications') for r in p.get(k,[])):continue
  # Existing rows may be incomplete or duplicate. Rebuild only this explicit chain.
  set_local(q,f,ev,h.start())
  # Remove fields leaking from the reference chain to the next independent task,
  # only when every evidence span is within the chain and the next clause has its own date.
  for other in tasks:
   if not simple(other,text) or other['source'][0]<=m.end():continue
   oa,ob=other['source'];oh=next((x for x in reversed(heads) if x.end()==oa),None)
   if not oh or not re.fullmatch(r'\s*[,.; ]*\s*(?:luego|despues|ademas)\s*',n[m.end():oh.start()]):continue
   local,cl,oe,un=schedule(text[oh.start():TAIL.match(n,ob).end()])
   if cl or un or not local.get('date'):continue
   for k in ('time','repeat'):
    es=[e for e in other.get('evidence',[]) if e['field']==k]
    if k not in local and es and all(right<=e['source'][0]<m.end() for e in es):remove_field(other,k)
  for r in siblings:tasks.remove(r)
  repeat_ev=[e for e in q['evidence'] if e['field']=='repeat']
  for rk,hk,v in zip(('ref','ref2'),('h1','h2'),hs):
   r=deepcopy(q);r['source']=list(m.span(rk));r['referent_source']=[a,b];r['reference']=text[m.start(rk):m.end(rk)];r['fields']['time']=[v];r['evidence']=deepcopy(repeat_ev);add_e(r,text,*m.span(hk),'time');tasks.append(r)
 tasks.sort(key=lambda q:q['source'][0]);return p
