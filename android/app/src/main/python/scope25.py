"""Reset local scope for explicit independent assertions following hypothetical activities."""
import re
from copy import deepcopy
from scoped import fold_offsets
from scope20 import DATE,TIME
from discourse_dev import record,infinitive,remove_field,move,add_e
from scope22 import set_local
from dialogue8 import schedule
ASSERT=re.compile(rf'\b(?:lo unico que (?:si )?es (?:fijo|seguro)|lo que si (?:esta confirmado|es seguro|es fijo)|lo que (?:si )?tengo confirmado)\s+es\s+(?P<title>[a-z][a-z0-9 ]{{2,110}}?)\s+(?P<slot>{DATE}\s+{TIME})\b')
CONTEXT=re.compile(r'\b(?:si me da tiempo|si puedo|si tengo tiempo|cuando me (?:llegue|confirmen|avisen)|depende de|hasta entonces|no (?:lo|la) des por seguro|quiza|tal vez)\b')
RISK=re.compile(r'\b(?:no|ni|tampoco|pero|aunque|si|cuando|quiza|igual|o|tengo que|debo|necesito|quiero|apuntame|en caso de|a menos que)\b')
REPORTED=re.compile(r'\b(?:dijo|dice|escribio|ejemplo|imagina|supongamos|si te digo|no es verdad|no es cierto|pregunto|pregunta|no quiero que)\b')
BOUNDARY=re.compile(r'\s*(?:$|[.!;\n]|,?\s*(?:lo de|luego|despues|ademas|y otra cosa|por otra parte)\b)')
TAIL_RISK=re.compile(r'^\s*[,.; !]*\b(?:si|cuando|aunque|pero|o|no|salvo|excepto|a menos|en caso|mejor|rectifico)\b')
KEYS=('tasks','pending','excluded','habits','preferences','modifications')
def refine(text,proposal):
 if len(text)>12000 or re.search(r'[¿?"«»“”]',text):return proposal
 n=fold_offsets(text);p=deepcopy(proposal)
 for m in ASSERT.finditer(n):
  a,b=m.span('title');s,e=m.span('slot');before=n[:m.start()];after=n[e:]
  if not CONTEXT.search(before) or REPORTED.search(before) or not infinitive(n[a:b]) or RISK.search(n[a:b]):continue
  if re.search(r'\b(?:no|si|cuando|aunque|quiza|igual|dudo que|no se si|a menos que)\s*(?:\w+\s+){0,2}$',before):continue
  # The condition is in the same clause, after the clock. Keep it pending,
  # even if a strong assertion preceded it; do not make a firm draft.
  cond=re.match(r'\s*,?\s*(?P<condition>(?:si|cuando|siempre que|a menos que|con tal de que|en caso de que)\s+[^.!?;\n]{2,130})',after)
  if cond:
   for r in list(p['tasks']):
    if r['source']==[a,b] and r.get('state')=='firm':
     x,y=e+cond.start('condition'),e+cond.end('condition');move(p,r,'pending','conditional');r['condition']={'text':text[x:y],'source':[x,y]}
   continue
  if not BOUNDARY.match(after) or TAIL_RISK.match(after):continue
  local,clear,ev,unc=schedule(text[s:e]);
  if clear or unc or set(local)!={'date','time'}:continue
  raw=[x for x in p.get('raw',[]) if a<=x['start']<x['end']<=b]
  firm=any(x['state']=='firm' and x['start']==a and x['score']>=.55 for x in raw) and any(x['state']=='firm' and x['end']==b and x['score']>=.55 for x in raw)
  # Explicit one-date confirmation can disambiguate a habit classification.
  # Require strong lexical evidence at the infinitive, no competing uncertain classification.
  habit=any(x['state']=='habit' and x['start']==a and x['score']>=.85 for x in raw) and not any(x['state'] in ('possible','conditional','excluded','done','modify') and x['score']>=.5 for x in raw)
  if not (firm or habit):continue
  overlaps=[(k,r) for k in KEYS for r in p.get(k,[]) if r['source'][0]<b and a<r['source'][1]]
  if any((k!='tasks' or r.get('state')!='firm') and not (k=='habits' and habit and r.get('state')=='habit') or r['source'][0]!=a or r['source'][1]>b or set(r['fields'])-{'date','time'} for k,r in overlaps) or len(overlaps)>1:continue
  q=record(text,a,b,'firm',source_rule='independent_assertion25');set_local(q,local,ev,s)
  if overlaps:
   k,old=overlaps[0]
   if k=='tasks' and old['source']==[a,b] and old['fields']==local:continue
   p[k].remove(old)
  p['tasks'].append(q)
  for k in KEYS:
   for r in p.get(k,[]):
    if r is q:continue
    for f in ('date','time'):
     es=[x for x in r.get('evidence',[]) if x['field']==f]
     if es and all(s<=x['source'][0]<e for x in es):remove_field(r,f)
 p['tasks'].sort(key=lambda r:r['source'][0]);return p
