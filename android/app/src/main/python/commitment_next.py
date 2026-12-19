"""Conservative separation of task commitment from schedule uncertainty."""
import re,copy
from correction_next_v3 import apply as prior
from discourse_next import sent_bounds,source_start,STOP
from discourse_dev import rows,record,add_e,remove_field,move,clean_range,overlaps,KEYS
from reference_next import inf
from scoped import fold_offsets
from text_features import norm

def apply(t,base):
 p=prior(t,base);n=fold_offsets(t)
 # If the user expressly forbids selecting an hour, and the only uncertainty is which
 # of two explicit hours, keep a firm unscheduled task. Do not treat it as a cancellation.
 for r in list(p['pending'])+list(p['tasks']):
  if r['state'] not in ('possible','firm') or r.get('condition') or r.get('not_user_task'):continue
  a,b=r['source'];l,u=sent_bounds(n,a,b);f=r['fields'];pre=n[l:a];tail=n[b:u]
  if not re.search(r'\b(?:tengo que|debo|necesito|quiero)\s*$',pre) or re.search(r'\b(?:no|igual|quizas?|a lo mejor|tal vez)\b',pre):continue
  m=re.match(r'\s*[.!?;]\s*no (?:me |le )?(?:fijes|pongas|asignes|elijas) (?:ninguna |una |la )?hora\b',n[u:])
  if not m:continue
  if not (len(f.get('time',[]))==2 or len(f.get('time',[]))==1 and len(f.get('period',[]))>=2):continue
  if not re.search(r'\bo\s+(?:a las|de la)\b',tail):continue
  # only uncertainty tied to scheduling, not prerequisites or whether the activity will occur
  if re.search(r'\b(?:si puedo|si consigo|si me|depende de si|no se si|no puedo|no he decidido|no lo des por seguro|no lo agendes)\b',tail):continue
  if not re.search(r'\b(?:a que hora|el turno|el horario|la hora|cuando abren|cuando cierran)\b',tail):continue
  r['tentative_schedule']=copy.deepcopy(f);r['schedule_unresolved']=True
  for e in list(r['evidence']):
   if e['field'] in ('time','period'):add_e(r,t,*e['source'],e['field']+'_option')
  for k in ('time','period','end_time','time_window'):remove_field(r,k)
  if r['state']!='firm':move(p,r,'tasks','firm')
  add_e(r,t,u+1,u+m.end(),'schedule_exclusion')
 # Recover a truncated object for a positively reaffirmed concession, if neural spans
 # provide contiguous coverage of the object and it is not another activity.
 for r in p['tasks']:
  a,b=r['source'];l,u=sent_bounds(n,a,b)
  if not re.search(r'\baunque no (?:sepa|sepamos)\b',n[b:u]) or not re.match(r'\s*[.!?]\s*eso si (?:es seguro|es fijo|lo hare)\s*(?:[.!?;]|$)',n[u:]):continue
  if len(n[a:b].split())!=1:continue
  stop=STOP.search(n,b,u);end=stop.start() if stop else u;x,y=clean_range(t,b,end)
  if not re.fullmatch(r'(?:el|la|los|las|un|una)\s+[a-z][a-z ]{1,60}',n[x:y]):continue
  if not any(x<=e['start']<y and e['end']>=y-1 and e['end']<=y+1 and e['state'] in ('firm','possible') and e['score']>=.65 for e in p.get('raw',[])):continue
  if any(overlaps(x,y,q) for q in rows(p) if q is not r):continue
  r['source']=[a,y];r['title']=r['text']=t[a:y]
 # An exact-span neural exclusion can be wrong when a first-person obligation is
 # immediately confirmed. Require the explicit positive pattern, no negative instruction.
 for m in re.finditer(r'\btengo pendiente (?:lo de\s+)?([a-z]+)\b',n):
  a=m.start(1);l,u=sent_bounds(n,a,m.end());tail=n[m.end():u]
  if not inf(m.group(1)) or not re.search(r'\beso lo (?:tengo que|debo) hacer\s+(?:seguro|sin falta|si o si)\b',tail):continue
  if re.search(r'\b(?:no|igual|quizas?|a lo mejor|tal vez)\s*$',n[l:m.start()]):continue
  if re.search(r'\b(?:no lo (?:apuntes|agendes|programes|des por hecho)|no me lo (?:apuntes|metas)|no se si)\b',tail):continue
  stop=STOP.search(n,m.end(),u);b=stop.start() if stop else u;a,b=clean_range(t,a,b)
  targets=[q for q in p['excluded'] if q['source']==[a,b]]
  if len(targets)!=1 or any(overlaps(a,b,q) for q in rows(p) if q is not targets[0]):continue
  if not any(a<=e['start']<b and e['state'] in ('modify','firm','possible') and e['score']>=.50 for e in p.get('raw',[])):continue
  r=targets[0];move(p,r,'tasks','firm');r['schedule_unresolved']=True;add_e(r,t,m.start(),a,'intent')
 for k in KEYS:p[k].sort(key=source_start)
 p['can_apply']=False
 return p
