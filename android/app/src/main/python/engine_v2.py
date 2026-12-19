"""Read-only structured proposals. Neural state and boundaries + explicit temporal grammar."""
import re,bisect,copy
from pathlib import Path
from pack_path import ROOT
from text_features import norm,tokens
from planner import temporal,find,overlaps,span_dist,time_value,duration,clean_action,PREF,EMPTY
from neural import load,predict
from relations import propose_v2
DAY=r'lunes|martes|miércoles|miercoles|jueves|viernes|sábado|sabado|domingo'
EXTRA_DUR={'hora y media':90,'cuarenta y cinco minutos':45,'quince minutos':15,'un par de horas':120,'veinte minutos':20,'treinta minutos':30}
STATES_ES={'firm':'tarea firme','habit':'hábito','possible':'posibilidad','conditional':'condicionada','excluded':'excluida','done':'realizada','context':'contexto','modify':'modificación','reference':'referencia'}

def temporal_fields(text):
 ts=temporal(text)
 for e in find(r'\b(?:hora y media|cuarenta y cinco minutos|quince minutos|un par de horas|veinte minutos|treinta minutos)\b',text,'DURATION'):
  ts=[x for x in ts if not overlaps(x,e)];ts.append(e)
 # Do not duplicate date/period inside longer relative dates, or standalone weekdays.
 ts=[t for t in ts if not (t['type']=='DATE' and any(x['type']=='DATE' and x['start']<=t['start'] and x['end']>t['end'] for x in ts))]
 return sorted(ts,key=lambda t:(t['start'],t['end']))

def value(e):
 if e['type']=='TIME':return time_value(e['text'])
 if e['type']=='DURATION':return EXTRA_DUR.get(norm(e['text']),duration(e['text']))
 return e['text']

def add(rec,k,v):
 if v is not None and v not in rec['fields'].setdefault(k,[]):rec['fields'][k].append(v)

def propose(text,es,bc,variant='context',threshold=.5):
 ts=temporal_fields(text);anchors=[];reviews=[];pending=[];excluded=[];habits=[];mods=[];un=[]
 for e in es:
  if e['score']<threshold:continue
  # Trim temporal suffixes without discarding meaningful references or states.
  a=clean_action({**e,'type':'ACTION'},ts,text)
  if a is None:continue
  if re.fullmatch(r'(?:y|que|de|a|del|al|con|yo|hoy|manana|luego|vale|pues|bueno|nada|algo|cosas|unas|unos|es|si|no|igual|me|te|lo|la|los|las)',norm(a['text'])):continue
  anchors.append(a)
 # Known wake/breakfast preference anchors compete with activities, not with temporal values.
 for e in find(PREF,text,'PREFERENCE'):
  if not any(overlaps(e,a) for a in anchors):anchors.append({**e,'state':'context','score':1.})
 # Anaphoric repetitions can be identified without inventing their antecedent.
 for e in find(r'\b(?:eso mismo|lo vuelvo a hacer|una tercera vez|la tercera vez|una segunda vez|la segunda vez|otra vez|lo mismo|repite eso)\b',text,'REFERENCE'):
  if not any(overlaps(e,a) for a in anchors):anchors.append({**e,'state':'reference','score':1.})
 anchors.sort(key=lambda x:x['start']);records=[{'title':a['text'],'text':a['text'],'state':a['state'],'source':[a['start'],a['end']],'fields':{},'score':a['score']} for a in anchors]
 strong=[m.end() for m in re.finditer(r'[.!?;]+|\n+',text)]
 transitions=[m.start() for m in re.finditer(r'\b(?:luego|además|por otra parte|ahora bien|en cambio|lo que sí|lo único que sí|y también|y antes de|y a las|y sobre las|y por la)\b',text,re.I)]
 cuts=sorted(set([0,len(text)]+strong+transitions+(bc if variant=='context' else [])))
 def seg(pos):return bisect.bisect_right(cuts,pos)-1
 for t in ts:
  # A date in an explicitly rejected/finished exception is not the scheduling date.
  if t['type']=='DATE' and norm(t['text'])=='hoy' and re.search(r'^\s*(?:ya|no)\b',norm(text[t['end']:t['end']+20])):
   # retain the observed date for personal-context anchors (e.g. "hoy me desperté");
   # exclude only when directly negating a scheduled occurrence.
   if re.search(r'^\s*(?:ya (?:lo |la )?(?:hice|puse|termine)|no (?:voy|lo |la |me |puedo))\b',norm(text[t['end']:t['end']+45])):
    un.append(t['text']);continue
  # Prefer same event boundary; temporal grammar has priority for explicit rescheduling.
  candidates=[]
  for i,a in enumerate(anchors):
   if overlaps(a,t):continue
   d=span_dist(a,t)
   if d>125:continue
   same=seg(a['start'])==seg(t['start']); between=text[min(a['end'],t['end']):max(a['start'],t['start'])]; nb=norm(between)
   if not same and re.search(r'[.!?;]',between):continue
   if not same and re.search(r'\b(?:luego|ademas|por otra parte|lo que si|lo unico que si)\b',nb):continue
   if any(min(a['end'],t['end'])<=other['start']<max(a['start'],t['start']) for other in anchors if other is not a):continue
   cost=d+(0 if same else 38)
   # Prefer trailing attributes, except explicit preposed time/weekday/period.
   if t['end']<=a['start'] and not same:cost+=8
   if t['start']>=a['end'] and re.search(r'\b(?:y a las|y por la|por la tarde|por la noche)\s*$',nb):cost+=10
   candidates.append((cost,i))
  if not candidates:un.append(t['text']);continue
  _,i=min(candidates);a=anchors[i];rec=records[i];k=t['type'].lower();v=value(t)
  local=norm(text[max(a['end'],t['start']-45):t['start']]) if t['start']>=a['end'] else ''
  if k=='time' and re.search(r'\bhasta\s+las?\s*$',norm(text[max(0,t['start']-18):t['start']])):k='end_time'
  if k in ('time','date') and re.search(r'\b(?:mejor|rectifico|perdon|dejalo|dejala|pasalo|pasala|muevelo|muevela)\b',local):rec['fields'].pop(k,None)
  add(rec,k,v)
 # Normalize, inspect explicit corrections and preserve uncertainty.
 for i,(a,rec) in enumerate(zip(anchors,records)):
  f=rec['fields'];s=a['state'];left=max([0]+[z for z in cuts if z<=a['start']]);right=min([len(text)]+[z for z in cuts if z>=a['end']]);near=norm(text[left:right]);after=norm(text[a['end']:min(len(text),a['end']+100)])
  if s in ('firm','habit'):
   # A local direct exclusion is decisive, unless there is an explicit reschedule.
   if re.match(r'^\s*[, ]*no me (?:lo |la )?(?:apuntes|pongas|metas)',after):s='excluded'
   if re.search(r'\b(?:no lo des por seguro|no lo programes|no esta confirmado|no lo des por hecho|no quiero programar nada|no he decidido|no tengo claro si)\b',near):s='possible'
   if s=='firm' and re.search(r'\b(?:si me da tiempo|si me confirman|cuando me llegue|en cuanto tenga|depende de que)\b',near):s='conditional'
  # A date correction after 'today already done' refers to the same event.
  if s=='firm':
   m=re.search(r'\b(?:dejalo|dejala|pasalo|pasala) para (el (?:'+norm(DAY)+r'))\b',after)
   if m and len(after[:m.start()])<75:f['date']=[m.group(1)]
   elif re.search(r'\bhoy ya (?:lo |la )?(?:hice|puse|termine)\b',after[:45]):reviews.append('Posible excepción de hoy: '+rec['title'])
  # Distinguish day periods from dates; retain literal wording for evidence.
  for p in f.get('period',[]):
   if norm(p) in ('cada manana','todas las mananas') and not f.get('repeat'):add(rec,'repeat','todos los días')
  if f.get('days') and not f.get('repeat'):add(rec,'repeat','cada semana')
  if len(f.get('time',[]))==1 and any(re.search(r'tarde|noche|comer|mediodia',norm(p)) for p in f.get('period',[])):
   h=f['time'][0];hr=int(h[:2]);
   if 1<=hr<=11:f['time']=[f'{hr+12:02d}'+h[2:]]
  if len(f.get('time',[]))>1:reviews.append('Varias horas sin resolver: '+rec['title'])
  if len(f.get('date',[]))>1:reviews.append('Varias fechas sin resolver: '+rec['title'])
  rec['state']=s
 tasks=[];prefs=[];last=None
 for rec in records:
  s=rec['state']
  if s=='firm':
   if re.search(r'\b(?:algo|cosas)\b',norm(rec['title'])) or norm(rec['title']) in ('ir','hacer','poner','comprar','llevar','pasar','buscar','mirar','abrir','cerrar','sacar','reclamar'):pending.append(rec);reviews.append('Actividad vaga: '+rec['title']);continue
   tasks.append(rec);last=rec
  elif s=='reference':
   if last and rec['fields'].get('time') and last['fields'].get('repeat') and not rec['fields'].get('end_time'):
    for h in rec['fields']['time']:
     if h in last['fields'].get('time',[]):continue
     r=copy.deepcopy(last);r['referent_source']=last['source'];r['source']=rec['source'];r['fields'].pop('end_time',None);r['fields']['time']=[h];r['reference']=rec['title'];tasks.append(r);reviews.append('Confirmar que la repetición se refiere a '+last['title'])
   else:pending.append(rec);reviews.append('Referencia pendiente de resolver: '+rec['title'])
  elif s=='context':prefs.append(rec)
  elif s=='habit':habits.append(rec)
  elif s=='modify':mods.append(rec)
  elif s in ('possible','conditional'):pending.append(rec)
  else:excluded.append(rec)
 return {'tasks':tasks,'preferences':prefs,'pending':pending,'habits':habits,'modifications':mods,'excluded':excluded,'review':list(dict.fromkeys(reviews)),'unassigned':un,'can_apply':False,'status':'experimental_review'}

class Engine:
 def __init__(self,path=None):self.model=load(path or ROOT.joinpath('model.pt'))
 def analyze(self,text,threshold=.5,variant='context'):
  if not text.strip():return {'tasks':[],'preferences':[],'pending':[],'habits':[],'modifications':[],'excluded':[],'review':[],'unassigned':[],'can_apply':False}
  if len(tokens(text))>2048:raise ValueError('Máximo experimental: 2048 tokens léxicos. No se ha truncado el texto.')
  es,bc=predict(self.model,[text])[0];return propose(text,es,bc,variant,threshold)
