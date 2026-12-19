"""Development-only scope corrections, with source evidence and no persistence.
No new weights. Avoid moving temporal values across an explicit speech-act boundary.
"""
import re,copy
from reference_next import apply as prior,safe_source,attach,inf
from discourse_next import sent_bounds,times_in,set_field,source_start,CUE,STOP
from discourse_dev import rows,record,add_e,remove_field,move,clean_range,overlaps,KEYS
from scoped import fold_offsets
from engine_v2 import temporal_fields,value
from text_features import norm

# A coordinating conjunction plus a date immediately before an explicit instruction.
BOUNDARY=re.compile(r'\b(?:y|pero|ademas|luego|despues)\s+(?P<date>(?:pasado )?manana|hoy|el (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))\s+(?:yo\s+)?(?:tengo que|debo|necesito|quiero|apunta|anota)\s+(?P<verb>[a-z]+)\b')
DEPEND=re.compile(r'\b(?:eso |todo |lo cual )?depende (?:de|del)\s+[^.!?;]+')

def apply(t,base):
 p=prior(t,base);n=fold_offsets(t);ts=temporal_fields(t)
 # Transfer only the explicitly preposed date, never neighboring times.
 for m in BOUNDARY.finditer(n):
  a,b=m.span('date');v=m.start('verb');l,u=sent_bounds(n,a,v)
  matches=[r for r in p['tasks'] if r['source'][0]==v]
  if len(matches)!=1:continue
  q=matches[0];vals=q['fields'].get('date',[])
  if vals and any(norm(x)!=n[a:b] for x in vals) and not all(e['source'][1]<=a for e in q['evidence'] if e['field']=='date' and norm(e['text'])!=n[a:b]):continue
  # Do not silently overwrite a contradictory date after the second verb.
  other=[e for e in times_in(ts,q['source'][1],u) if e['type']=='DATE' and norm(e['text'])!=n[a:b]]
  if other:continue
  set_field(q,t,'date',t[a:b],a,b)
  for k in ('time','duration','period','end_time','time_window'):
   ev=[e for e in q['evidence'] if e['field']==k]
   if ev and all(e['source'][1]<=m.start() for e in ev) and any(e in r['evidence'] for r in p['tasks'] if r is not q for e in ev):remove_field(q,k)
  for r in p['tasks']:
   if r is q or not l<=r['source'][0]<m.start():continue
   es=[e for e in r['evidence'] if e['field']=='date' and e['source']==[a,b]]
   if es:
    r['evidence']=[e for e in r['evidence'] if e not in es];kept=[e['text'] for e in r['evidence'] if e['field']=='date']
    if kept:r['fields']['date']=kept
    else:r['fields'].pop('date',None)
   x,y=r['source']
   if m.start()<y<=a:
    x,y=clean_range(t,x,m.start());r['source']=[x,y];r['title']=r['text']=t[x:y]
 # Explicit dependency following alternative days: keep the obligation, not a calendar choice.
 for r in list(p['tasks'])+list(p['pending']):
  a,b=r['source'];l,u=sent_bounds(n,a,b);tail=n[b:u];dep=DEPEND.search(tail)
  if not dep and re.search(r'\bno me han confirmado\b',tail) and re.match(r'\s*[.!?]\s*no (?:lo|la) agendes todavia\b',n[u:]):dep=re.search(r'\bno me han confirmado\b[^.!?;]+',tail)
  if not dep or not re.search(r'\bo\s+(?:el |la |este |esta )?(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo|manana|hoy)\b',tail[:dep.start()]):continue
  if re.search(r'\b(?:tengo que|debo|necesito|quiero|apunta)\b',tail[:dep.start()]):continue
  # Expand a truncated object only if another neural anchor covers the object.
  stop=STOP.search(n,b,l+len(n[l:u]));end=stop.start() if stop else b
  x,y=clean_range(t,a,end)
  if y>b and len(n[x:y].split())<=12 and re.match(r'\s+(?:el|la|los|las|un|una)\b',n[b:y]) and any(e['start']>=b and e['start']<y and e['end']>=y-1 and e['score']>=.55 and e['state'] in ('firm','possible','conditional','habit') for e in p.get('raw',[])):
   r['source']=[x,y];r['title']=r['text']=t[x:y]
  move(p,r,'pending','conditional');x,y=clean_range(t,b+dep.start(),b+dep.end());r['condition']=t[x:y];r['condition_source']=[x,y];add_e(r,t,x,y,'condition')
  r['schedule_unresolved']=True;r['tentative_schedule']=copy.deepcopy(r['fields'])
  # The date alternatives are preserved as evidence, not asserted as selected dates.
  for e in times_in(ts,b,b+dep.start()):
   if e['type']=='DATE':add_e(r,t,e['start'],e['end'],'date_option')
  for k in ('date','days','repeat','time','period','end_time','time_window'):remove_field(r,k)
 # Negation of a duration is not negation of the activity. Require explicit affirmation in next sentence.
 for m in re.finditer(r'\bno (?:le )?(?:pongas|asignes|fijes) duracion a lo de\s+([a-z]+)\b',n):
  a=m.start(1);l,u=sent_bounds(n,a,m.end());verb=m.group(1)
  if not inf(verb):continue
  stop=STOP.search(n,m.end(),u);b=stop.start() if stop else u;a,b=clean_range(t,a,b)
  if not 2<=len(n[a:b].split())<=10:continue
  follow=re.match(r'\s*[.!?]\s*sí\s+(?:quiero|necesito|debo|tengo que)\s+(?:hacerlo|hacerla)\b',t[u:],re.I)
  if not follow:continue
  x=u+follow.end();y=sent_bounds(n,x,x)[1]
  if re.search(r'\b(?:pero|aunque|igual|quizas?|no se si|o)\b',n[x:y]):continue
  evs=times_in(ts,x,y)
  if not any(e['type'] in ('TIME','DATE') for e in evs):continue
  anchored=[e for e in p.get('raw',[]) if a<=e['start']<b and e['score']>=.65]
  if not anchored:continue
  existing=[r for r in rows(p) if overlaps(a,b,r)]
  if len(existing)>1:continue
  if existing:
   r=existing[0];r['source']=[a,b];r['title']=r['text']=t[a:b];move(p,r,'tasks','firm')
  else:
   r=record(t,a,b,'firm',source_rule='duration_negation_not_action');p['tasks'].append(r)
  remove_field(r,'duration');attach(t,r,evs,('DATE','TIME','PERIOD'));add_e(r,t,m.start(),a,'duration_exclusion');add_e(r,t,u+1,x,'intent')
 # An explicit affirmation plus a ban on setting a date is not a cancellation.
 for m in CUE.finditer(n):
  a=m.start('verb');l,u=sent_bounds(n,a,m.end());tail=n[m.end():u]
  if not inf(m.group('verb')) or not re.search(r',\s*(?:eso seguro|eso si|sin falta|si o si)\b',tail):continue
  if re.search(r'\b(?:no|igual|quizas?)\s*$',n[l:m.start()]):continue
  if not re.search(r'\bno (?:se|tengo claro) (?:todavia )?(?:que dia|cuando)\b',tail):continue
  if not re.match(r'\s*[.!?]\s*no (?:le )?(?:pongas|asignes|fijes) fecha\b',n[u:]):continue
  stop=STOP.search(n,m.end(),u);b=stop.start() if stop else u;a,b=clean_range(t,a,b)
  if not safe_source(t,p,a,b,('firm',),.70):continue
  matches=[r for r in rows(p) if overlaps(a,b,r)]
  if len(matches)>1:continue
  if matches:
   r=matches[0];r['source']=[a,b];r['title']=r['text']=t[a:b];move(p,r,'tasks','firm')
  else:
   r=record(t,a,b,'firm',source_rule='confirmed_without_date');p['tasks'].append(r)
  remove_field(r,'date');r['schedule_unresolved']=True;add_e(r,t,m.start(),a,'intent')
 # Resolve a neural modification within the current proposal only on a unique exact title.
 for mod in list(p['modifications']):
  a,b=mod['source'];l,u=sent_bounds(n,a,b)
  if not re.search(r'\blo de\s*$',n[l:a]) or not re.match(r'\s+mejor\s+a las\b',n[b:u]):continue
  targets=[r for r in p['tasks'] if r['source'][1]<a and norm(r['title'])==norm(mod['title'])]
  ev=[e for e in mod['evidence'] if e['field']=='time']
  if len(targets)!=1 or len(ev)!=1 or len(mod['fields'].get('time',[]))!=1:continue
  r=targets[0];r.setdefault('discarded_schedule_fields',{})['time']=copy.deepcopy(r['fields'].get('time',[]));set_field(r,t,'time',mod['fields']['time'][0],*ev[0]['source']);add_e(r,t,a,b,'reference');p['modifications'].remove(mod)
 # Expand the duration vocabulary only for explicit, immediately trailing duration clauses.
 numbers={'diez':10,'veinte':20,'treinta':30,'cuarenta':40,'cincuenta':50,'sesenta':60,'setenta':70,'ochenta':80,'noventa':90}
 for r in p['tasks']:
  a,b=r['source'];l,u=sent_bounds(n,a,b)
  m=re.match(r'\s+durante\s+('+'|'.join(numbers)+r')\s+minutos\b',n[b:u])
  if not m or r['fields'].get('duration'):continue
  x,y=b+m.start(1),b+m.end();set_field(r,t,'duration',numbers[m.group(1)],x,y)
 # Explicit aggregate scope across exactly two activities in the immediately preceding sentence.
 for m in re.finditer(r'\b(?:las dos cosas|ambas cosas|las dos tareas|ambas tareas)\s+(?P<date>(?:pasado )?manana|hoy|el (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))\b',n):
  a,b=m.span('date');l,u=sent_bounds(n,m.start(),m.end());prev_end=l-1
  if prev_end<0 or re.search(r'\b(?:no|pero|aunque|igual|quizas?)\b',n[l:m.start()]):continue
  prev_l,_=sent_bounds(n,prev_end,prev_end)
  candidates=[r for r in p['tasks'] if prev_l<=r['source'][0]<prev_end]
  if len(candidates)!=2:continue
  # Only fill missing dates or reaffirm equivalent dates; no silent override of a different date.
  if any(any(norm(d)!=n[a:b] for d in r['fields'].get('date',[])) for r in candidates):continue
  for r in candidates:set_field(r,t,'date',t[a:b],a,b)
 # Topicalized nominal obligation: require a definite object, emphatic confirmation, and explicit
 # instruction not to schedule; preserve a pending action without a made-up verbal form.
 for m in re.finditer(r'(?:(?<=^)|(?<=[.!?;]))\s*(?P<obj>(?:la|el|las|los)\s+[a-z][a-z ]{2,65}?)\s+(?:la|lo|las|los)\s+tengo que hacer si o si\b',n):
  a,b=m.span('obj');l,u=sent_bounds(n,a,b)
  if not re.match(r'\s*[.!?]\s*no (?:la|lo|las|los) (?:programes|agendes) todavia\b',n[u:]):continue
  if any(overlaps(a,b,r) for r in rows(p)):continue
  if not any(a<=e['start']<b and e['score']>=.7 and e['state'] in ('firm','possible','modify') for e in p.get('raw',[])):continue
  r=record(t,a,b,'possible',source_rule='confirmed_nominal_unscheduled');r['schedule_unresolved']=True;r['commitment']='confirmed';add_e(r,t,b,m.end(),'intent');p['pending'].append(r)
 # Directly adjacent explicit daypart resolves a written or spoken 12-hour time.
 # Do not resolve alternatives, rejected times or non-adjacent context.
 for r in p['tasks']+p['habits']:
  v=r['fields'].get('time',[]);ev=[e for e in r['evidence'] if e['field']=='time']
  if len(v)!=1 or len(ev)!=1 or not re.fullmatch(r'\d{2}:\d{2}',v[0]):continue
  a,b=ev[0]['source'];l,u=sent_bounds(n,a,b);m=re.match(r'\s+(?:de la|por la|del)\s+(tarde|noche|manana|mediodia|madrugada)\b',n[b:u])
  if not m:continue
  if re.search(r'\b(?:o|no|perdon|rectifico|mejor|pero no)\b',n[b+m.end():u]):continue
  h=int(v[0][:2]);period=m.group(1)
  if period in ('tarde','noche') and 1<=h<=11:r['fields']['time']=[f'{h+12:02d}'+v[0][2:]]
  elif h==12 and period in ('noche','madrugada'):r['fields']['time']=['00'+v[0][2:]]
  else:continue
  add_e(r,t,b+m.start(1),b+m.end(1),'time_disambiguation')
 for k in KEYS:p[k].sort(key=source_start)
 p['can_apply']=False
 return p
