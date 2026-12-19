"""Development-only referent and ownership layer. Consumes neural-grounded proposals.
Never writes or resolves a non-unique referent silently. Not a trained neural layer.
"""
import re,copy
from discourse_next import apply as prior,sent_bounds,times_in,set_field,source_start,CUE,STOP,DAY
from discourse_dev import rows,record,add_e,remove_field,move,clean_range,overlaps,KEYS,infinitive
from scoped import fold_offsets
from engine_v2 import temporal_fields,value
from text_features import norm

def inf(w):return infinitive(w) or bool(re.fullmatch(r'[a-z]{2,}(?:ar|er|ir)(?:le|les|melo|selo)',w))

def safe_source(t,p,a,b,states=('firm',),threshold=.65):
 return [e for e in p.get('raw',[]) if e['state'] in states and e['score']>=threshold and a<=e['start']<b and e['end']<=b+6]

def record_activity(t,p,a,b,state='firm',rule='reference_scope'):
 if any(overlaps(a,b,r) for r in rows(p)):return None
 r=record(t,a,b,state,source_rule=rule);p['tasks' if state=='firm' else 'pending'].append(r);return r

def attach(t,r,es,allowed=('DATE','TIME','PERIOD','REPEAT','DAYS','DURATION')):
 for e in es:
  if e['type'] not in allowed:continue
  k=e['type'].lower();v=value(e)
  if v is not None and not r['fields'].get(k):set_field(r,t,k,v,e['start'],e['end'])

def apply(t,base):
 p=prior(t,base);n=fold_offsets(t);ts=temporal_fields(t)
 # Named third-person actor, including an optional given name, or indirect 'a X le toca'.
 for r in list(p['tasks']):
  a,b=r['source'];l,u=sent_bounds(n,a,b);pre=n[l:a]
  m=re.search(r'\b(?:mi (?:hermano|hermana|padre|madre|amigo|amiga|companero|companera|vecino|vecina|jefe|jefa|pareja)(?:\s+[a-z]{2,20})?|el cliente|ella)\s+(?:(?:normalmente|tambien|hoy|manana|siempre)\s+)*(?:tiene que|necesita|quiere|debe|va a)\s*$',pre)
  m2=re.search(r'\ba mi (?:hermano|hermana|padre|madre|amigo|amiga|companero|companera|vecino|vecina|pareja)(?:\s+[a-z]{2,20})?\s+le toca\s*$',pre)
  m=m or m2
  if not m or re.search(r'\byo\b',pre[m.start():]):continue
  move(p,r,'pending','possible');r['actor']='third_person';r['not_user_task']=True;add_e(r,t,l+m.start(),a,'actor')
  # The actor boundary also separates the other person's temporal evidence.
  for q in p['tasks']:
   x,y=q['source'];gap=n[b:x]
   if x<=b or not re.search(r'\by yo\b',gap) or re.search(r'[.!?;]',gap):continue
   cut=b+re.search(r'\by yo\b',gap).start()
   for e in list(q['evidence']):
    if e['field'] in ('date','time','days','repeat','period','duration') and a<=e['source'][0]<cut:
     k=e['field'];q['evidence'].remove(e);vals=q['fields'].get(k,[])
     ev2=[z for z in q['evidence'] if z['field']==k]
     if not ev2:q['fields'].pop(k,None)
     elif k in ('date','days','period','repeat'):q['fields'][k]=[z['text'] for z in ev2]
 # Positive obligation after explicit contrast. Here 'sí' is accented in source, not conditional 'si'.
 for r in list(p['pending']):
  if r['state']!='possible' or r.get('not_user_task') or r.get('condition'):continue
  a,b=r['source'];l,u=sent_bounds(n,a,b);pre=t[l:a];tail=n[b:u]
  if re.search(r'\bsí\s+(?:tengo que|debo|necesito|quiero)\s*$',pre,re.I) and not re.search(r'\b(?:no se si|igual|a lo mejor|quizas?)\b',norm(pre)):
   if safe_source(t,p,a,b,('firm','possible'),.80):move(p,r,'tasks','firm')
 # Recover concrete 'hacer X' (not a meta-instruction) and clitic infinitives after explicit obligation.
 for m in re.finditer(r'\b(?:tengo que|debo|necesito|apuntame|apunta|quiero)\s+(hacer|[a-z]{1,}(?:arle|erle|irle|arles|erles|irles))\b',n):
  a=m.start(1);v=m.group(1);l,u=sent_bounds(n,m.start(),a);pre=n[l:m.start()];tail=n[m.end():u]
  if re.search(r'\b(?:no|tampoco|ni)\s*$',pre) or re.search(r'\b(?:porque|no se si|a ver si|igual|a lo mejor|quizas?|en teoria)\b',pre):continue
  if v=='hacer' and not re.match(r'\s+(?:un[ao]?s?|el|la|los|las)\s+[a-z]+',tail):continue
  stop=STOP.search(n,m.end(),u);b=stop.start() if stop else u;a,b=clean_range(t,a,b)
  if not 2<=len(n[a:b].split())<=12 or not safe_source(t,p,a,b,('firm',),.75):continue
  if re.search(r'\b(?:no lo des por seguro|no he decidido|no lo apuntes|no lo agendes)\b',n[b:u]):continue
  r=record_activity(t,p,a,b,rule='concrete_obligation');
  if not r:continue
  add_e(r,t,m.start(),a,'intent')
  end=min([q['source'][0] for q in rows(p) if q is not r and b<=q['source'][0]<u]+[u]);attach(t,r,times_in(ts,l,m.start())+times_in(ts,b,end))
  # Directly adjacent midnight marker, not a later mention.
  for e in r['evidence']:
   if e['field']=='time' and r['fields'].get('time')==['12:00'] and re.match(r'\s*de la noche\b',n[e['source'][1]:u]):r['fields']['time']=['00:00']
 # Recover a pending obligation with explicit anaphoric confirmation in the same sentence.
 for m in re.finditer(r'\btengo pendiente\s+([a-z]+)\b',n):
  a=m.start(1);l,u=sent_bounds(n,m.start(),a);v=m.group(1)
  if not inf(v) or not re.search(r'\beso lo (?:tengo que|debo) hacer\s+(?:si o si|sin falta|seguro)\b',n[m.end():u]):continue
  stop=STOP.search(n,m.end(),u);b=stop.start() if stop else u;a,b=clean_range(t,a,b)
  if not safe_source(t,p,a,b,('firm','possible'),.80):continue
  r=record_activity(t,p,a,b,rule='pending_confirmed');
  if r:r['schedule_unresolved']=True;add_e(r,t,m.start(),a,'intent')
 # Coordination following a recovered explicit obligation. Anchor must be in the same sentence and
 # no separate actor/negative/conditional language may intervene. Do not copy the time or duration.
 for m in re.finditer(r'\by\s+(?:luego|despues)\s+([a-z]+)\b',n):
  a=m.start(1);v=m.group(1);l,u=sent_bounds(n,m.start(),a)
  if not inf(v):continue
  parent=[q for q in p['tasks'] if l<=q['source'][0]<m.start() and q['source'][1]<=m.start()]
  if not parent:continue
  q=max(parent,key=source_start);gap=n[q['source'][1]:m.start()]
  if re.search(r'\b(?:pero|aunque|no quiero|no me|igual|quizas?|si|o)\b',gap):continue
  if not re.search(r'\b(?:tengo que|debo|necesito|quiero|apunta|apuntame)\b',n[l:q['source'][0]]):continue
  stop=STOP.search(n,m.end(),u);b=stop.start() if stop else u;a,b=clean_range(t,a,b)
  if not 1<=len(n[a:b].split())<=12 or not safe_source(t,p,a,b,('firm',),.75):continue
  r=record_activity(t,p,a,b,rule='coordinated_obligation');
  if not r:continue
  attach(t,r,times_in(ts,b,u));r['relative_to']={'kind':'after','source':q['source'],'text':q['title']}
  if q['fields'].get('repeat') and not r['fields'].get('repeat'):
   r['fields']['repeat']=copy.deepcopy(q['fields']['repeat']);r['inherited_repeat_source']=q['source']
   for e in q['evidence']:
    if e['field']=='repeat':r['evidence'].append(copy.deepcopy(e))
 # Immediate cross-sentence correction with a single previous owner. Preserve discarded schedule.
 for r in list(p['tasks']):
  a,b=r['source'];l,u=sent_bounds(n,a,b)
  if len([q for q in p['tasks'] if l<=q['source'][0]<u])!=1:continue
  m=re.match(r'\s*[.!?]\s*(?:bueno,?\s*)?(?:cambio de planes|no,?\s*espera|perdon(?:a)?|rectifico|mejor)[, ]+',n[u:])
  if not m:continue
  x=u+m.end();y=sent_bounds(n,x,x)[1];seg=n[x:y]
  if re.search(r'\b(?:tengo que|debo|quiero|necesito|apunta|tambien|ademas|o)\b',seg):continue
  evs=times_in(ts,x,y);changes=[e for e in evs if e['type'] in ('DATE','TIME')]
  if len(changes)!=1:continue
  e=changes[0];k=e['type'].lower();old=r['fields'].get(k)
  if not old:continue
  r.setdefault('discarded_schedule_fields',{})[k]=copy.deepcopy(old);set_field(r,t,k,value(e),e['start'],e['end'])
 # Explicit named reference: only unique matching earlier activity; do not attach to nearest unrelated verb.
 for m in re.finditer(r'\blo (?:del|de la|de los|de las)\s+([a-z][a-z ]{1,50}?)\s+(?:cambialo|cambiala|pasalo|pasala|muevelo|muevela)\s+a\s+',n):
  ref=m.group(1).strip();end=sent_bounds(n,m.end(),m.end())[1]
  candidates=[r for r in p['tasks'] if r['source'][1]<=m.start() and re.search(r'\b'+re.escape(ref)+r'\b',norm(r['title']))]
  if len(candidates)!=1:continue
  r=candidates[0];evs=[e for e in times_in(ts,m.end(),end) if e['type'] in ('TIME','DATE')]
  if len(evs)!=1:continue
  e=evs[0];k=e['type'].lower();r.setdefault('discarded_schedule_fields',{})[k]=copy.deepcopy(r['fields'].get(k,[]));set_field(r,t,k,value(e),e['start'],e['end']);add_e(r,t,m.start(),m.end(),'reference')
  for q in rows(p):
   if q is r:continue
   for ev in list(q['evidence']):
    if ev['field']==k and ev['source']==[e['start'],e['end']]:remove_field(q,k)
 # A singular 'del viernes' adjacent to a time is a one-off date, not a weekly set.
 for r in p['tasks']:
  if r['fields'].get('repeat') or len(r['fields'].get('days',[]))!=1 or r['fields'].get('date'):continue
  for ev in list(r['evidence']):
   a,b=ev['source']
   if ev['field']=='days' and norm(ev['text']) in DAY.split('|') and re.search(r'\bdel\s*$',n[max(0,a-8):a]):
    remove_field(r,'days');set_field(r,t,'date',ev['text'],a,b);break
 # Do not mistake absence of appointment time for one hour of duration.
 for r in rows(p):
  for e in list(r['evidence']):
   if e['field']!='duration':continue
   a,b=e['source'];l,u=sent_bounds(n,a,b)
   if re.search(r'\b(?:no|todavia no)\s+(?:me han dado|me han confirmado|tengo|sabemos|se)\s*$',n[l:a]) or (re.search(r'\ba\s*$',n[max(l,a-8):a]) and re.match(r'\s+(?:concreta|exacta|fija|determinada)\b',n[b:u])):remove_field(r,'duration')
 for r in p['tasks']:
  a,b=r['source'];m=re.search(r'\by eso me (?:llevara|lleva|tomara|toma)\b',n[a:b])
  if m and r['fields'].get('duration'):
   x,y=clean_range(t,a,a+m.start());r['source']=[x,y];r['title']=r['text']=t[x:y]
 for k in KEYS:p[k].sort(key=source_start)
 p['can_apply']=False
 return p
