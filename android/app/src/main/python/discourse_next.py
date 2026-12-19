"""Development experiment: explicit speech-act and temporal scope.
Uses 0.4.2 neural proposals and the previous discourse layer. No model changes.
All recovery requires a neural anchor plus an explicit local construction.
"""
import re,copy
from discourse_dev import apply as previous,rows,record,add_e,remove_field,move,clean_range,overlaps,KEYS,infinitive
from scoped import fold_offsets
from engine_v2 import temporal_fields,value
from text_features import norm

CUE=re.compile(r'\b(?:lo que si (?:tengo que hacer es|necesito(?: hacer)? es|quiero hacer es)|(?:y )?(?:ponme|apuntame|anotame|apunta|anota)(?:\s+que\s+tengo que)?|(?:lo unico que necesito apuntar es|(?:solo )?quiero que (?:me )?(?:apuntes|anotes|recuerdes)|yo me encargo de)|tengo que|debo|necesito|quiero|yo (?:solo )?voy a)\s+(?P<verb>[a-z]+)\b')
STOP=re.compile(r'[,;.!?]|\b(?:a las|sobre las|desde las|hasta las|para el (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)|el (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)|hoy|manana|pasado manana|despues de|antes de|por la (?:manana|tarde|noche)|durante|todos los|cada dia|a diario|salvo|excepto|segun|porque|aunque|pero|si|y (?:luego|despues|tengo que|quiero|debo))\b')
NEG=re.compile(r'\b(?:no|tampoco|ni)\s+(?:me\s+)?$')
THIRD=re.compile(r'\b(?:mi (?:hermano|hermana|padre|madre|amigo|amiga|compañero|companero|companera|vecino|vecina|jefe|jefa)|el cliente|ella|el)\b[^.!?;]{0,40}$')
CONDITION=re.compile(r'\b(?:cuando|en cuanto|una vez que)\s+[^,;.!?]{2,80},\s*$')
UNCERTAIN=re.compile(r'\b(?:igual|quizas?|a lo mejor|no se si|no tengo claro|podria|posiblemente|tal vez)\b')
DAY=r'lunes|martes|miercoles|jueves|viernes|sabado|domingo'

def sent_bounds(n,a,b):
 return max(n.rfind(c,0,a) for c in '.!?;')+1, min([i for c in '.!?;' if (i:=n.find(c,b))>=0]+[len(n)])
def times_in(ts,a,b):return [e for e in ts if a<=e['start'] and e['end']<=b]
def set_field(r,t,k,v,a,b):
 remove_field(r,k);r['fields'][k]=[v];add_e(r,t,a,b,k)
def source_start(r):return r['source'][0]
def apply(text,base):
 p=previous(text,base);n=fold_offsets(text);ts=temporal_fields(text)
 # Recover only an explicit first-person instruction with a corresponding neural anchor.
 # Long object alternatives remain a single action. Preserve span, not a generated title.
 for m in CUE.finditer(n):
  a=m.start('verb');v=m.group('verb');l,u=sent_bounds(n,m.start(),a)
  if v in ('apuntar','anotar','hacer','dejar','distinguir','recordar','organizarme','explicar','contar') or not infinitive(v) or NEG.search(n[max(l,m.start()-22):m.start()]):continue
  left=n[l:m.start()];tail=n[m.end():u]
  if re.search(r'\bmi (?:hermano|hermana|padre|madre|amigo|amiga|companero|companera|vecino|vecina|jefe|jefa|pareja)\s+(?:(?:normalmente|tambien|hoy|manana|siempre)\s+)*$',left) and not CONDITION.search(left) and not re.search(r'\b(?:yo|a mi)\b',left):continue
  if UNCERTAIN.search(left) and not re.search(r'\blo que si\b',m.group()):continue
  # Do not promote reported wishes or uncertain alternatives.
  if re.search(r'\b(?:no se si|no tengo claro si|a ver si|en teoria|me dijo que)\b',left):continue
  if re.search(r'\b(?:no se si|no tengo claro si|no lo des por seguro|no he decidido|no esta confirmado)\b',tail) and not re.search(r'\bno se (?:si|cuando)\b[^.!?;]{0,40}\b(?:hora|dia|fecha|llegara)\b',tail):continue
  cond=CONDITION.search(left)
  stop=STOP.search(n,m.end(),u);b=stop.start() if stop else u
  a,b=clean_range(text,a,b)
  if not 1<=len(n[a:b].split())<=16:continue
  direct=bool(re.search(r'\b(?:quiero que (?:me )?(?:apuntes|anotes|recuerdes)|yo me encargo de)\b',m.group()))
  raw=[x for x in p.get('raw',[]) if a<=x['start']<b and x['state'] in ('firm','habit','conditional','possible') and x['score']>=.55]
  if direct and re.search(r'\b(?:no lo apuntes|no me lo apuntes|no lo agendes|no lo programes)\b',tail):continue
  if direct and not raw:
   anchored=[x for x in p.get('raw',[]) if x['start']==a and x['end']>=b-2 and x['score']>=.70]
   if len(anchored)>=2:raw=anchored
  if not raw:continue
  existing=[r for r in rows(p) if overlaps(a,b,r)]
  # Only repair absent or obviously truncated action, not override a resolved full proposal.
  matching=[r for r in existing if r['source'][0]==a and r['state']=='firm']
  if matching and matching[0]['source'][1]>=b:continue
  if existing and any(r['state'] in ('excluded','done','context','conditional','possible') for r in existing) and not cond and not direct and not re.match(r'(?:lo que si|ponme|apuntame|anotame|apunta|anota|yo )',m.group()):continue
  if len(existing)>1:continue
  if existing and existing[0]['source'][0]!=a:continue
  # The same action may have multiple recurrence instances with reference offsets; do not replace them.
  if any(r.get('referent_source') or r.get('reference') for r in existing):continue
  if not existing and not cond and not re.search(r'\b(?:lo que si|lo unico que|ponme|apuntame|anotame|apunta|anota|apuntes|anotes|yo)\b',m.group()) and not any(e['type'] in ('TIME','DATE','DURATION','REPEAT','DAYS') for e in times_in(ts,l,u)) and not (re.search(r'\bo\s+(?:el|la|los|las|un|una)\b',n[a:b]) and re.match(r'\s*[.!?]\s*(?:es|sera|seria)\s+',n[u:])):continue
  # Restrict promotion to strong positive cues or neural firm vote; no bare generic verb.
  if not cond and not any(x['state']=='firm' for x in raw) and not m.group().startswith('yo ') and not direct:continue
  if len(n[a:b].split())==1 and not re.search(r'(?:arlos|erlos|irlos|arla|erla|irla|arlo|erlo|irlo)$',v):continue
  if existing:
   r=existing[0];old_end=r['source'][1]
   if old_end>b:continue
   if r['state'] not in ('firm','habit','unresolved','possible','conditional') and not (direct and r['state']=='excluded' and len([x for x in raw if x['start']==a and x['end']>=b-2 and x['score']>=.70])>=2):continue
   r['title']=r['text']=text[a:b];r['source']=[a,b]
  else:
   r=record(text,a,b,'conditional' if cond else 'firm',source_rule='explicit_anchored_speech_act');p['pending' if cond else 'tasks'].append(r)
  add_e(r,text,m.start(),a,'intent')
  if cond:
   move(p,r,'pending','conditional');x,y=l+cond.start(),l+cond.end();y-=1 if n[y-1]==' ' else 0
   r['condition']=text[x:y].rstrip(', ');r['condition_source']=[x,x+len(r['condition'])];add_e(r,text,*r['condition_source'],'condition')
  elif r['state']!='firm':move(p,r,'tasks','firm')
  # Temporal values only in same sentence and before next activity/contrast.
  end=min([q['source'][0] for q in rows(p) if q is not r and b<=q['source'][0]<u]+[u]);gap=n[b:end]
  blocker=re.search(r'\b(?:salvo|excepto|pero|aunque|porque|no quiero|no hace falta|segun|y despues|y luego)\b',gap)
  end=b+blocker.start() if blocker else end
  pre_start=max([q['source'][1] for q in rows(p) if q is not r and l<=q['source'][1]<=m.start()]+[l]);pre_events=times_in(ts,pre_start,m.start())
  if re.search(r'\b(?:porque|aunque|pero|si|no|cuando|en cuanto)\b',n[pre_start:m.start()]):pre_events=[]
  for e in pre_events+times_in(ts,b,end):
   k=e['type'].lower();val=value(e)
   if k in ('time','date','period','duration','repeat','days') and val is not None and not r['fields'].get(k):set_field(r,text,k,val,e['start'],e['end'])
  # An alternative object followed by a directly anaphoric schedule in the next sentence.
  if re.search(r'\bo\s+(?:el|la|los|las|un|una)\b',n[a:b]) and not r['fields'].get('time'):
   mm=re.match(r'\s*[.!?]\s*(?:es|sera|seria)\s+',n[u:]);
   if mm:
    end2=sent_bounds(n,u+mm.end(),u+mm.end())[1]
    for e in times_in(ts,u+mm.end(),end2):
     if e['type'] in ('DATE','TIME'):set_field(r,text,e['type'].lower(),value(e),e['start'],e['end'])
 # Local scope after candidate extraction, even if the candidate was already complete.
 for r in list(p['tasks']):
  a,b=r['source'];l,u=sent_bounds(n,a,b);f=r['fields'];tail=n[b:u];left=n[l:a]
  cond=CONDITION.search(left[:max(0,len(left)-len(re.search(r'\b(?:quiero|necesito|tengo que|debo)\s*$',left).group()) if re.search(r'\b(?:quiero|necesito|tengo que|debo)\s*$',left) else len(left))])
  if cond and r['state']=='firm':
   move(p,r,'pending','conditional');x,y=l+cond.start(),l+cond.end();r['condition']=text[x:y].rstrip(', ');r['condition_source']=[x,x+len(r['condition'])];add_e(r,text,*r['condition_source'],'condition')
  # Explicit alternative times with no chosen time: retain alternatives, clear the fixed schedule.
  if re.search(r'\bo\s+a las\b',tail) and re.search(r'\b(?:no fijes|no pongas|sin fijar|no quiero fijar)\b',n[b:min(len(n),u+120)]):
   r['tentative_schedule']=copy.deepcopy(f);r['schedule_unresolved']=True
   for k in ('time','period','end_time','time_window'):remove_field(r,k)
  # Explicit midnight, with direct source evidence. Do not change noon.
  if f.get('time')==['12:00']:
   e=next((x for x in r['evidence'] if x['field']=='time'),None)
   if e and re.match(r'\s*(?:de la noche|,?\s*(?:justo )?a medianoche)\b',n[e['source'][1]:u]):f['time']=['00:00']
  # An exception is not the base recurrence date.
  if f.get('repeat'):
   mm=re.search(r'\b(?:salvo|excepto|menos)\s+(el (?:'+DAY+r'))\b',tail)
   if mm:
    x,y=b+mm.start(1),b+mm.end(1);r['exception_dates']=[text[x:y]];add_e(r,text,x,y,'exception_dates')
    if f.get('date') and all(norm(z)==norm(text[x:y]) for z in f['date']):remove_field(r,'date')
  # Explicit duration correction in a directly following sentence, only one prior task.
  nxt=re.match(r'\s*[.!?]\s*(?:pensaba tardar|creia que tardaria|calcule|habia pensado reservar)\b[^.!?;]{0,90}\b(?:pero\s+no|no,|rectifico)[, ]+mejor\s+(?:reserva|pon|dejalo en|tardare)\s+',n[u:])
  if nxt:
   x=u+nxt.end();y=sent_bounds(n,x,x)[1]
   ds=[e for e in times_in(ts,x,y) if e['type']=='DURATION']
   if ds:set_field(r,text,'duration',value(ds[0]),ds[0]['start'],ds[0]['end'])
  # 'una hora' in a negative request for no exact clock time is not a duration.
  for ev in list(r['evidence']):
   if ev['field']=='duration' and re.search(r'\b(?:inventes|tenga|pongas|fijes)\s*$',n[max(0,ev['source'][0]-30):ev['source'][0]]) and re.search(r'\bno\b',n[max(0,ev['source'][0]-65):ev['source'][0]]):remove_field(r,'duration')
 # Distinguish an explicitly named third-person subject from the speaker. Do not delete the activity.
 for r in list(p['tasks']):
  a,b=r['source'];l,u=sent_bounds(n,a,b);pre=n[l:a]
  m=re.search(r'\b(?:mi (?:hermano|hermana|padre|madre|amigo|amiga|companero|companera|vecino|vecina|jefe|jefa|pareja)|el cliente|ella)\s+(?:(?:normalmente|tambien|hoy|manana|siempre)\s+)*(?:tiene que|necesita|quiere|debe|va a)\s*$',pre)
  if m and not re.search(r'\b(?:yo|a mi)\b',pre[m.start():]):
   move(p,r,'pending','possible');r['actor']='third_person';r['not_user_task']=True;add_e(r,text,l+m.start(),a,'actor')
 # Strong anaphoric commitment can be firm even without an appointment date.
 for r in list(p['pending']):
  if r['state']!='possible' or r.get('not_user_task'):continue
  a,b=r['source'];l,u=sent_bounds(n,a,b);tail=n[b:u];pre=n[l:a]
  if re.search(r'\blo de\s*$',pre) and re.match(r'\s+lo (?:tengo que|debo) hacer\s+(?:si o si|seguro|sin falta)\b',tail):
   move(p,r,'tasks','firm');r['schedule_unresolved']=True
 # A pending action can be a firm commitment with an unresolved date, if the user
 # explicitly asks not to choose the date and supplies a first-person obligation.
 for r in list(p['pending']):
  if r['state']!='possible' or r.get('not_user_task') or len(r['fields'].get('date',[]))<2:continue
  a,b=r['source'];l,u=sent_bounds(n,a,b);pre=n[l:a];tail=n[b:u];later=n[u:min(len(n),u+80)]
  if not re.search(r'\b(?:tengo que|debo|necesito)\s*$',pre) or re.search(UNCERTAIN,pre) or re.search(r'\bno\s+(?:tengo que|debo|necesito)\s*$',pre):continue
  if not re.search(r'\bo\s+(?:el\s+)?(?:'+DAY+r')\b',tail):continue
  if not re.match(r'\s*[.!?]\s*no\s+(?:fijes|pongas|elijas|asignes)\s+(?:ningun|un|el)\s+(?:dia|fecha)\b',later):continue
  r['tentative_schedule']=copy.deepcopy(r['fields']);r['schedule_unresolved']=True;remove_field(r,'date');move(p,r,'tasks','firm')
 # A weekday correction with 'same time' keeps the original hour.
 for r in p['tasks']:
  a,b=r['source'];l,u=sent_bounds(n,a,b);f=r['fields'];tail=n[b:u]
  if len(f.get('date',[]))>1 and f.get('time'):
   m=re.search(r'\b(?:perdon(?:a)?|rectifico|mejor|no, mejor)[, ]+(el (?:'+DAY+r'))\s+a esa misma hora\b',tail)
   if m:set_field(r,text,'date',text[b+m.start(1):b+m.end(1)],b+m.start(1),b+m.end(1))
 for k in KEYS:p[k].sort(key=source_start)
 p['can_apply']=False
 return p
