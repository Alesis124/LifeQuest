"""Local, evidence-preserving proposal repair. Own neural outputs only; no external model.
The original selector remains available for comparison. Rules do not write tasks.
"""
import copy,re
from text_features import norm,tokens
from scoped import recover,propose,crop,NEG,MAYBE,FIRM,fold_offsets
from engine_v2 import temporal_fields,value
from planner import overlaps
from hybrid import same

KEYS=('tasks','habits','pending','preferences','excluded','modifications')

def local_anchors(text,raws,verifier):
 es=recover(text,raws,verifier)
 # A complete lexical activity can contain a repetition marker without being a bare anaphor.
 for raw in raws:
  for e in raw:
   if e['state'] not in ('firm','habit') or e['score']<.70:continue
   if not re.search(r'\b(?:otra vez|de nuevo)\s+(?:al|a la|a los|a las|el|la|los|las|un|una)\s+\w+',norm(e['text'])):continue
   if not any(overlaps(e,x) for x in es):es.append(dict(e))
 return sorted(es,key=lambda x:x['start'])

def matches(x,y):
 a,b=x['source'];c,d=y['source'];return a<d and c<b

def all_records(p):return [r for k in KEYS for r in p[k]]

def distinct_times(r):return len(set(r['fields'].get('time',[])))

def notes(p,msg):p['review'].append(msg)

def strip_field(r,field,keep):
 f=r['fields'];f[field]=[v for v in f.get(field,[]) if v in keep]
 if not f[field]:f.pop(field,None)


def repair_local(text,p,raws,base=None):
 p=copy.deepcopy(p);n=fold_offsets(text)
 # Date and hour of an exceptional wake-up are not the reaffirmed usual wake-up time.
 for r in p['preferences']:
  a,b=r['source'];f=r['fields'];after=n[b:]
  if len(f.get('time',[]))>1:
   marker=re.search(r'\b(?:pero )?en general\b|\b(?:mi horario habitual|como siempre|normalmente)\b',after[:100])
   if marker:
    cut=b+marker.start();early=[e for e in r['evidence'] if e['field']=='time' and e['source'][0]<cut]
    if len(early)==1:
     v=value({'type':'TIME','text':early[0]['text']});strip_field(r,'time',[v]);r['evidence']=[e for e in r['evidence'] if e['field']!='time' or e['source'][0]<cut]
 # An explicit correction of a habitual time is marked, not persisted.
 for prev,cur in zip(p['preferences'],p['preferences'][1:]):
  a,b=prev['source'];c,d=cur['source'];gap=n[b:c];f=cur['fields']
  if re.search(r'\b(?:despert|levant)',norm(prev['title'])) and re.search(r'\b(?:despert|levant)',norm(cur['title'])) and f.get('time') and not f.get('date') and re.search(r'\b(?:no|perdon|rectifico)\b',gap[-90:]):
   if not re.search(r'\bhoy\b',gap[-90:]):notes(p,'Posible corrección de la hora habitual: '+f['time'][0]+'; revisar antes de guardar.');cur['corrects_source']=prev['source']
 # Recover habitual candidates as firm only when an explicit task framing supports them.
 for r in list(p['habits']):
  a,b=r['source'];left,right=crop(text,a,b);prefix=n[left:a];suffix=n[b:right];f=r['fields'];votes=sum(any(e['state']=='firm' and e['score']>=.70 and e['start']<b and a<e['end'] for e in raw) for raw in raws)
  local_task=bool(re.search(r'\b(?:es (?:algo )?una tarea|una tarea (?:simple|diaria|semanal))\b',suffix[:100]))
  explicit=bool(re.search(FIRM,prefix))
  # A list resumed after a clear discourse reset can contain infinitives without repeating "tengo que".
  supported=bool(base and any(matches(r,q) for q in base['tasks']))
  resumed=bool(p['tasks'] and (votes>=2 or supported) and re.search(r'\b(?:en plan|luego|ademas|tambien)\b',n[max(0,a-100):a]) and (f.get('days') or f.get('repeat') or f.get('period')))
  if (local_task or explicit or resumed) and not re.search(NEG+'|'+MAYBE,prefix+suffix):
   p['habits'].remove(r);r['state']='firm';p['tasks'].append(r);notes(p,'Actividad recuperada de la lectura contextual: '+r['title'])
 # Explicit dependency and alternatives are not firm commitments. Keep the condition as source text.
 for r in list(p['pending']):
  a,b=r['source'];right=next((m.start()+b for m in re.finditer(r'[.!?;]',text[b:])),len(text));seg=n[b:right]
  m=re.search(r'\b(?:en cuanto|cuando|si)\s+(?:me\s+)?(?:llegue|lleguen|tenga|tengan|manden|envien|confirmen|contesten|reciba|escampa)\b[^,.;!?]{0,80}',seg)
  if not m and r['state']=='possible':
   # A repeated noun phrase can supply an explicit condition in a later sentence.
   words=[w for w in re.findall(r'\b[a-z]{5,}\b',norm(r['title'])) if w not in ('antes','despues','momento','hacer','tener','quiero','sobre','cuando','equipo')]
   if words:
    tail=n[b:];late=re.search(r'\b(?:lo del|lo de la|lo de los|lo de las)\s+(?:'+ '|'.join(map(re.escape,words))+r')\s+(en cuanto\s+(?:tenga|tengan|me llegue|me manden|reciba)\b[^,.;!?]{0,80})',tail)
    if late:
     start=b+late.start(1);end=b+late.end(1);r['state']='conditional';r['condition']=text[start:end].strip();r['condition_source']=[start,end]
  if m and r['state']=='possible':
   start=b+m.start();end=b+m.end();r['state']='conditional';r['condition']=text[start:end].strip();r['condition_source']=[start,end]
 # Recurrence inheritance only for coordinated, immediately following actions, never duration or exact hour.
 ordered=sorted(p['tasks'],key=lambda x:x['source'][0]);
 for prev,r in zip(ordered,ordered[1:]):
  if prev.get('reference') or r.get('reference'):continue
  a,b=prev['source'];c,d=r['source'];gap=n[b:c];f=r['fields'];pf=prev['fields']
  if len(gap)>90 or re.search(r'[.!?;]|\b(?:pero|aunque|manana|jueves|viernes|sabado|domingo|lunes|martes|miercoles|sin repetir)\b',gap):continue
  if re.search(r'\by(?: luego| despues)?$',gap.strip()) and not f.get('date') and not f.get('repeat') and not f.get('days') and pf.get('repeat'):
   f['repeat']=list(pf['repeat']);r['inherited_repeat_source']=prev['source'];notes(p,'Frecuencia compartida inferida: '+r['title'])
   if pf.get('period') and not f.get('period') and not f.get('time'):f['period']=list(pf['period'])
 # Preserve meal-hour ambiguity: suggest an interpretation only if another nearby explicitly
 # contextualized lunch time corroborates the same literal hour. Do not silently rewrite.
 for r in p['tasks']:
  f=r['fields'];a,b=r['source'];times=f.get('time',[])
  if len(times)!=1 or f.get('period') or not (1<=int(times[0][:2])<=6):continue
  if not re.search(r'\b(?:comida|almuerzo|comer|almorzar)\b',norm(r['title'])):continue
  h=times[0];pm=f'{int(h[:2])+12:02d}'+h[2:]
  prior=[q for q in p['tasks'] if q['source'][0]<a and a-q['source'][0]<350 and any(re.search(r'comer|mediodia|almuerzo',norm(x)) for x in q['fields'].get('period',[])) and pm in q['fields'].get('time',[])+q['fields'].get('time_window',[])]
  if prior:
   r['suggested_time']=pm;notes(p,'Hora probablemente '+pm+' por el contexto de comida; literal '+h+': '+r['title'])
 # Preserve vague possible actions as doubts only if a meaningful object is present.
 p['pending']=[r for r in p['pending'] if r['state']=='reference' or not (norm(r['title']) in ('ir','hacer','pasar','poner','buscar','mirar','ver','esperar') or re.match(r'^como (?:avanza|va|vaya)\b',norm(r['title'])))]
 # Avoid keeping stale alerts for removed duplicate times. Preserve all remaining uncertainty.
 p['review']=[s for s in p['review'] if not (s.startswith('Varias horas sin resolver: ') and any(s.endswith(r['title']) and distinct_times(r)<=1 for r in all_records(p)))]
 p['tasks'].sort(key=lambda r:r['source'][0]);p['review']=list(dict.fromkeys(p['review']));p['can_apply']=False
 return p


def choose(text,base,scoped):
 """Use local plan if it resolves actual evidence conflicts or recovers activities in
 complex natural dictation. Conservative on short inputs and ordinary structured cases."""
 n=norm(text);size=len(tokens(text));base_tasks=base['tasks'];local_tasks=scoped['tasks']
 if size<95:return base,'selector'
 conflicts=sum(distinct_times(r)>1 for r in base_tasks+base['preferences'])
 resolved=sum(distinct_times(r)>1 for r in local_tasks+scoped['preferences'])
 additions=[r for r in local_tasks if not any(matches(r,q) for q in base_tasks)]
 losses=[r for r in base_tasks if not any(matches(r,q) for q in local_tasks)]
 # New tasks with nearby explicit retrospective exclusion are not safe to promote.
 for r in additions:
  a,b=r['source'];after=norm(text[b:b+110]);before=norm(text[max(0,a-100):a]);after=re.split(r'[.!?;]|\b(?:luego|ademas|por otra parte|lo que si|en plan)\b',after,maxsplit=1)[0]
  if re.search(r'\b(?:no es (?:una )?tarea|no es faena|no (?:me )?(?:lo |la )?necesito que (?:lo |la )?(?:recuerdes|apuntes)|no (?:me )?(?:lo |la )?(?:apuntes|recuerdes|pongas|metas))\b',after):return base,'selector'
 # Inferred references can share source/title; never trade away an explicit valid firm activity.
 if any(not any(matches(r,q) for q in all_records(scoped)) for r in losses):return base,'selector'
 # A long narrative has discourse interruptions, not just length. Require local evidence of improvement.
 if conflicts>resolved and len(local_tasks)>=len(base_tasks) and not losses:return scoped,'local_conflicts'
 if additions and len(additions)>=2 and all(r['fields'] for r in additions) and len(local_tasks)>=len(base_tasks) and not losses and size>=140 and re.search(r'\b(?:en plan|digamos|o sea|mas o menos|me lio|me he acordado|no se ni)\b',n):return scoped,'local_recovery'
 # For a narrated routine, preserve more habits without auto-promoting them.
 if not base_tasks and not local_tasks and size>=140 and (len(scoped['pending'])+len(scoped['excluded'])>len(base['pending'])+len(base['excluded']) or any(r.get('condition') for r in scoped['pending'])) and re.search(MAYBE,n):return scoped,'local_uncertainty'
 if not losses and len(scoped['habits'])>=len(base['habits'])+2 and size>=140 and re.search(r'\b(?:suelo organizarme|mi rutina|como suelo|normalmente)\b',n):return scoped,'local_habits'
 return base,'selector'
