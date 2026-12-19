"""Experimental learned-relation planner with evidence-preserving temporal handling."""
import bisect,copy,re
from engine_v2 import temporal_fields,value,add,DAY,STATES_ES
from planner import clean_action,find,overlaps,span_dist,PREF
from text_features import norm,tokens

STATES_ES={**STATES_ES,'unresolved':'candidato sin resolver'}
REFPAT=r'\b(?:eso mismo|lo vuelvo a hacer|una tercera vez|la tercera vez|una segunda vez|la segunda vez|otra vez|lo mismo|repite eso)\b'
VERB=re.compile(r'^[a-záéíóúñü]{2,}(?:ar|er|ir)(?:me|te|se|lo|la|los|las|nos)?$',re.I)

def retained(raw,active):
 """Keep plausible rejected spans as separate doubts, not firm tasks."""
 out=list(active)
 for e in raw:
  if e['score']<.85 or e['state'] not in ('firm','habit','possible','conditional','modify'):continue
  if any(overlaps(e,a) for a in active):continue
  w=e['text'].split()
  if not w:continue
  if e['state']=='habit' or (VERB.fullmatch(w[0]) and (len(w)>1 or norm(w[0]) not in ('ir','hacer','tener','poner','pasar','ver','comprar','buscar','llevar','sacar','abrir','cerrar','mirar','reclamar'))):
   out.append({**e,'state':'unresolved','original_state':e['state']})
 return sorted(out,key=lambda a:a['start'])

def propose(text,es,bc,linker=None,hidden=None,weight=.65,retain_raw=None):
 ts=temporal_fields(text);ts=[t for t in ts if not (t['type']=='DATE' and norm(t['text'])=='manana' and re.search(r'\b(?:toda la|media|la misma)\s*$',norm(text[max(0,t['start']-18):t['start']])))];anchors=[];reviews=[];pending=[];excluded=[];habits=[];mods=[];un=[]
 if retain_raw is not None:es=retained(retain_raw,es)
 for e in es:
  if e['score']<.5:continue
  a=clean_action({**e,'type':'ACTION'},ts,text)
  if a is None:continue
  if re.fullmatch(r'(?:y|que|de|a|del|al|con|yo|hoy|manana|luego|vale|pues|bueno|nada|algo|cosas|unas|unos|es|si|no|igual|me|te|lo|la|los|las)',norm(a['text'])):continue
  anchors.append(a)
 for e in find(PREF,text,'PREFERENCE'):
  if not any(overlaps(e,a) for a in anchors):anchors.append({**e,'state':'context','score':1.})
 for e in find(REFPAT,text,'REFERENCE'):
  if not any(overlaps(e,a) for a in anchors):anchors.append({**e,'state':'reference','score':1.})
 anchors.sort(key=lambda x:x['start']);records=[{'title':a['text'],'text':a['text'],'state':a['state'],'source':[a['start'],a['end']],'fields':{},'score':a['score'],'evidence':[]} for a in anchors]
 strong=[m.end() for m in re.finditer(r'[.!?;]+|\n+',text)];transitions=[m.start() for m in re.finditer(r'\b(?:luego|además|por otra parte|ahora bien|en cambio|lo que sí|lo único que sí|y también|y antes de|y a las|y sobre las|y por la)\b',text,re.I)];cuts=sorted(set([0,len(text)]+strong+transitions+bc))
 def seg(pos):return bisect.bisect_right(cuts,pos)-1
 probs=linker.score(text,anchors,ts,bc,hidden) if linker is not None else {}
 for k,t in enumerate(ts):
  if t['type']=='DATE' and norm(t['text'])=='hoy' and re.search(r'^\s*(?:ya (?:lo |la )?(?:hice|puse|termine)|no (?:voy|lo |la |me |puedo))\b',norm(text[t['end']:t['end']+45])):
   un.append(t['text']);continue
  candidates=[]
  for i,a in enumerate(anchors):
   if overlaps(a,t):continue
   d=span_dist(a,t)
   if d>125:continue
   same=seg(a['start'])==seg(t['start']);between=text[min(a['end'],t['end']):max(a['start'],t['start'])];nb=norm(between)
   if not same and re.search(r'[.!?;]',between):continue
   if not same and re.search(r'\b(?:luego|ademas|por otra parte|lo que si|lo unico que si)\b',nb):continue
   if t['start']>=a['end'] and not same and re.search(r'\b(?:tengo que|debo|quiero)\b',nb):continue
   if any(min(a['end'],t['end'])<=other['start']<max(a['start'],t['start']) for other in anchors if other is not a):continue
   cost=d+(0 if same else 38)
   if t['end']<=a['start'] and t['type'] in ('TIME','PERIOD','DAYS','REPEAT') and re.search(r'(?:^|[,.;!?]|\by|\bluego)\s*$',norm(text[max(0,t['start']-18):t['start']])):cost-=30
   if t['start']>=a['end'] and t['type']=='PERIOD' and re.search(r'(?:[,.;!?]|\by|\bluego)\s*$',nb):cost+=35
   if t['type']=='DATE' and t['start']>=a['end'] and re.search(r'\b(?:aunque|pero|bueno)\b',nb) and norm(t['text'])=='hoy':cost+=80
   if t['type']=='TIME' and a['state']=='context' and t['end']<=a['start']:cost+=10
   if t['type']=='TIME' and t['start']>=a['end'] and re.search(r'[,;]\s*(?:y\s+)?(?:por la (?:tarde|manana|noche)|a mediodia|antes de dormir)\b',nb):cost+=80
   if t['end']<=a['start'] and not same:cost+=8
   if t['start']>=a['end'] and re.search(r'\b(?:y a las|y por la|por la tarde|por la noche)\s*$',nb):cost+=10
   prob=probs.get((k,i),0.)
   if linker is not None:cost=(1-weight)*cost+weight*100*(1-prob)
   candidates.append((cost,i,prob))
  if not candidates:un.append(t['text']);continue
  _,i,prob=min(candidates)
  if linker is not None and prob<.20:un.append(t['text']);continue
  a=anchors[i];rec=records[i];kind=t['type'].lower();v=value(t)
  local=norm(text[max(a['end'],t['start']-45):t['start']]) if t['start']>=a['end'] else ''
  if kind=='time' and re.search(r'\bhasta\s+las?\s*$',norm(text[max(0,t['start']-18):t['start']])):kind='end_time'
  if kind in ('time','date') and re.search(r'\b(?:mejor|rectifico|perdon|dejalo|dejala|pasalo|pasala|muevelo|muevela)\b',local):rec['fields'].pop(kind,None)
  add(rec,kind,v);rec['evidence'].append({'field':kind,'text':t['text'],'source':[t['start'],t['end']]})
 for i,(a,rec) in enumerate(zip(anchors,records)):
  f=rec['fields'];s=a['state'];left=max([0]+[z for z in cuts if z<=a['start']]);right=min([len(text)]+[z for z in cuts if z>=a['end']]);near=norm(text[left:right]);after=norm(text[a['end']:min(len(text),a['end']+100)])
  if s in ('firm','habit'):
   if re.match(r'^\s*[, ]*no me (?:lo |la )?(?:apuntes|pongas|metas)',after):s='excluded'
   if re.search(r'\b(?:no lo des por seguro|no lo programes|no esta confirmado|no lo des por hecho|no quiero programar nada|no he decidido|no tengo claro si)\b',near):s='possible'
   if s=='firm' and re.search(r'\b(?:si me da tiempo|si me confirman|cuando me llegue|en cuanto tenga|depende de que)\b',near):s='conditional'
  if s=='firm':
   m=re.search(r'\b(?:dejalo|dejala|pasalo|pasala) para (el (?:'+norm(DAY)+r'))\b',after)
   if m and len(after[:m.start()])<75:f['date']=[m.group(1)]
   elif re.search(r'\bhoy ya (?:lo |la )?(?:hice|puse|termine)\b',after[:45]):reviews.append('Posible excepción de hoy: '+rec['title'])
  for p in f.get('period',[]):
   if norm(p) in ('cada manana','todas las mananas') and not f.get('repeat'):add(rec,'repeat','todos los días')
  if f.get('days') and not f.get('repeat'):add(rec,'repeat','cada semana')
  # The same explicitly stated day period governs all hours of this event.
  if f.get('time') and any(re.search(r'tarde|noche|comer|mediodia',norm(p)) for p in f.get('period',[])):
   f['time']=[f'{int(h[:2])+12:02d}'+h[2:] if 1<=int(h[:2])<=11 else h for h in f['time']]
  # Adjacent alternatives such as "sobre las 2:00 h 2:15 h" are one approximate window,
  # not two invented occurrences. Preserve ambiguity and ask before scheduling.
  te=[x for x in rec['evidence'] if x['field']=='time']
  if len(f.get('time',[]))==2 and len(te)==2:
   gap=norm(text[te[0]['source'][1]:te[1]['source'][0]])
   if re.fullmatch(r'\s*(?:h\s*)?(?:[-–/]|o|a)?\s*',gap):
    f['time_window']=f.pop('time');reviews.append('Confirmar franja aproximada: '+rec['title'])
  if len(f.get('time',[]))>1:reviews.append('Varias horas sin resolver: '+rec['title'])
  if len(f.get('date',[]))>1:reviews.append('Varias fechas sin resolver: '+rec['title'])
  rec['state']=s
 tasks=[];prefs=[];last=None
 for rec in records:
  s=rec['state'];f=rec['fields']
  if s=='firm':
   if re.search(r'\b(?:algo|cosas)(?: de tal)?\s*$',norm(rec['title'])) or norm(rec['title']) in ('ir','hacer','poner','comprar','llevar','pasar','buscar','mirar','abrir','cerrar','sacar','reclamar'):
    rec['state']='unresolved';pending.append(rec);reviews.append('Actividad vaga: '+rec['title']);continue
   tasks.append(rec);last=rec
  elif s=='reference':
   if last and (f.get('time') or f.get('time_window')) and last['fields'].get('repeat') and not f.get('end_time'):
    times=f.get('time',[]);window=f.get('time_window')
    for h in (times if not window else [None]):
     if h is not None and h in last['fields'].get('time',[]):continue
     r=copy.deepcopy(last);r['referent_source']=last['source'];r['source']=rec['source'];r['fields'].pop('end_time',None);r['fields'].pop('time',None);r['fields'].pop('period',None);r['fields'].pop('time_window',None)
     if window:r['fields']['time_window']=window
     else:r['fields']['time']=[h]
     if f.get('period'):
      periods=f['period'];late=[x for x in periods if re.search(r'comer|mediodia|tarde|noche',norm(x))];r['fields']['period']=late or periods
     r['reference']=rec['title'];r['evidence']=rec['evidence'];tasks.append(r);reviews.append('Confirmar que la repetición se refiere a '+last['title'])
   else:pending.append(rec);reviews.append('Referencia pendiente de resolver: '+rec['title'])
  elif s=='context':prefs.append(rec)
  elif s=='habit':habits.append(rec)
  elif s=='modify':mods.append(rec)
  elif s in ('possible','conditional','unresolved'):pending.append(rec)
  else:excluded.append(rec)
 return {'tasks':tasks,'preferences':prefs,'pending':pending,'habits':habits,'modifications':mods,'excluded':excluded,'review':list(dict.fromkeys(reviews)),'unassigned':un,'can_apply':False,'status':'experimental_review'}
