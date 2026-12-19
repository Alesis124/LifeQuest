"""Conservative repairs for explicitly separated scopes, corrections and contrast.
No external models, no changes to persistent state. Source spans remain literal.
"""
import re
from copy import deepcopy
from scoped import fold_offsets
from scope22 import simple, set_local, HEAD, TAIL, unsafe_before
from scope20 import DATE, TIME, WEEK, REPEAT, DURSLOT
from scope21 import CORR
from dialogue8 import schedule
from discourse_dev import record, infinitive, remove_field

INDEPENDENT=re.compile(r'\s*[,.; ]+y?\s*(?:para otra cosa|por otra parte|en otra cosa)\s*[, ]+(?:sin repetir(?:la|lo)?|una sola vez)\s*[, ]+(?:quiero|necesito|tengo que|debo)\s+$')
AFTER_EXCLUSION=re.compile(rf'\bno (?:me )?lo (?:apuntes|pongas|metas)\s+(?:todavia|por ahora|de momento)\s*[,.; ]+(?P<date>{DATE})\s+si (?:que )?(?:tengo que|debo|necesito)\s+(?P<title>[a-z][a-z0-9 ]{{2,100}}?)\s+(?P<clock>{TIME})\b')
NEXT=re.compile(r'\s*(?:[.!?;]|$|,?\s+(?:igual|luego|despues|ademas|y otra cosa|esto te lo cuento|ya sabes|en fin|no te rayes|es que a veces|y bueno)\b)')
RISK=re.compile(r'\b(?:no|ni|tampoco|pero|aunque|si|cuando|quiza|igual|o|tengo que|debo|necesito|quiero|apuntame)\b')

def refine(text,proposal):
 if len(text)>12000 or text.lstrip().startswith('¿'):return proposal
 n=fold_offsets(text);p=deepcopy(proposal);tasks=p['tasks'];ordered=sorted(tasks,key=lambda x:x['source'])
 for q,r in zip(ordered,ordered[1:]):
  if not all(simple(x,text) for x in (q,r)):continue
  a,b=q['source'];c,d=r['source'];gap=n[b:c]
  # Explicit one-off transition: close previous scope before the transition.
  m=INDEPENDENT.search(gap)
  if m:
   h=next((x for x in HEAD.finditer(n[:a]) if x.end()==a),None)
   left=b+m.start();end=d+TAIL.match(n[d:]).end()
   if h and not unsafe_before(n,h.start()):
    f,cl,ev,unc=schedule(text[h.start():left])
    if not cl and not unc and set(f)=={'time','repeat'} and re.fullmatch(rf'\s+{TIME}',n[b:left]):
     g,cl2,ev2,unc2=schedule(text[d:end]);
     if not cl2 and not unc2 and 'duration' in g:
      set_local(q,f,ev,h.start())
      for k in ('time','repeat','date','days'):
       if k not in r['fields']:continue
       es=[e for e in r['evidence'] if e['field']==k]
       if k=='repeat' and not es and r['fields'].get('days'):continue
       if es and all(e['source'][1]<=left for e in es):remove_field(r,k)
  # A weekday prefix immediately after a complete duration belongs to the
  # following affirmative clause, not the preceding one-off activity.
  m=re.fullmatch(rf'\s+{DURSLOT}\s*[,.; ]+({WEEK})\s*[, ]+(?:quiero|tengo que|debo|necesito)\s+',gap)
  if m and not unsafe_before(n,b+m.start(1)):
   l=b+m.start(1);right=TAIL.match(n,d).end();local,cl,ev,unc=schedule(text[l:right]);
   if not cl and not unc and set(local)=={'days','repeat','time'} and NEXT.match(n[right:]):
    es=[e for e in q['evidence'] if e['field']=='days'];
    if es and all(l<=e['source'][0]<c for e in es) and set(q['fields'])<={'duration','days','repeat'}:
     remove_field(q,'days');remove_field(q,'repeat');set_local(r,local,ev,l)
 # Contextual discourse markers aren't scheduled activities when the whole
 # scheduling evidence belongs to a different explicit instruction.
 for q in list(tasks):
  if not simple(q,text):continue
  a,b=q['source'];f=q['fields'];m=re.match(r'\s+lo (?:importante|esencial|prioritario)\s+',n[b:])
  if n[a:b] in ('distinguir','separar','identificar') and m and re.search(r'\b(?:te explico|te cuento|hay varios asuntos)\b',n[:a]) and set(f)<={'days','repeat'} and f.get('days'):
   es=[e for e in q['evidence'] if e['field']=='days'];
   if es and all(any(r is not q and r['source'][0]>b and any(z['field']=='days' and z['source']==e['source'] for z in r['evidence']) for r in tasks) for e in es):tasks.remove(q)
  # Keep only the literal local date and corrected clock, never a date from
  # introductory narrative. Require the exact explicit self-correction.
  m=CORR.match(n[b:]);
  if m and set(f)<={'date','time'} and f.get('time')==[m['new'].zfill(5)]:
   segment=n[b:b+m.start('old')];local,cl,ev,unc=schedule(text[b:b+m.start('old')]);dates=local.get('date',[])
   if not cl and not unc and len(dates)==1 and len(f.get('date',[]))>1 and not re.search(r'\b(?:o|si|aunque)\b',segment):
    remove_field(q,'date');f['date']=dates;q['evidence'].extend({**e,'source':[b+e['source'][0],b+e['source'][1]]} for e in ev if e['field']=='date')
 # Recover an explicitly affirmed activity after a completed exclusion, only
 # with independent neural support and no competing interpretation of its span.
 for m in AFTER_EXCLUSION.finditer(n):
  a,b=m.span('title');right=m.end();left=m.start('date')
  if not infinitive(n[a:b]) or RISK.search(n[a:b]) or not NEXT.match(n[right:]) or re.search(r'^\s*[,.; ]*(?:pero|aunque|si|cuando|o|no|mejor|rectifico)\b',n[right:]):continue
  if re.search(r'\b(?:dijo|dice|escribio|ejemplo|imagina|supongamos|si te digo)\b',n[max(0,m.start()-120):m.start()]):continue
  if any(r['source'][0]<b and a<r['source'][1] for k in ('tasks','pending','excluded','habits','preferences','modifications') for r in p.get(k,[])):continue
  prior=[r for r in p.get('pending',[]) if r['source'][1]<=m.start() and re.fullmatch(r'\s*[,.; ]*',n[r['source'][1]:m.start()])]
  if not prior:continue
  raw=p.get('raw',[]);full=[e for e in raw if e['start']==a and e['end']==b and e['state']=='firm' and e['score']>=.5];partial=[e for e in raw if e['start']==a and a<e['end']<b and e['state']=='firm' and e['score']>=.55]
  if not full or not partial:continue
  local,cl,ev,unc=schedule(text[left:right]);
  if cl or unc or set(local)!={'date','time'}:continue
  q=record(text,a,b,'firm',source_rule='explicit_affirmation_after_exclusion23');set_local(q,local,ev,left);tasks.append(q)
  for r in prior:
   for k in ('date','time'):
    es=[e for e in r['evidence'] if e['field']==k]
    if es and all(left<=e['source'][0]<right for e in es):remove_field(r,k)
 tasks.sort(key=lambda q:q['source'][0]);return p
