"""Experimental rule-based relation layer over the own neural extractor.
No external model; no persistence. Ambiguous relations are review items.
"""
import re
from text_features import norm

NUM={'un':1,'una':1,'uno':1,'dos':2,'tres':3,'cuatro':4,'cinco':5,'seis':6,'siete':7,'ocho':8,'nueve':9,'diez':10,'once':11,'doce':12}
DAY=r'lunes|martes|miércoles|miercoles|jueves|viernes|sábado|sabado|domingo'
PERIOD=r'\b(?:(?:por|de|a) la (?:mañana|tarde|noche)|(?:cada|todas las|todos los|las) mañanas?|al mediodía|a mediodía|a la hora de comer|antes de dormir|después de comer|a primera hora)\b'
DURATION=r'\b(?:(?:un par de|media|\d+|un[oa]?|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)\s+(?:minutos?|horas?))\b'
TIME=r'\b(?:\d{1,2}:\d{2}(?:\s*h\b)?|(?:a\s+las?|sobre\s+las?|tipo\s+las?|desde\s+las?|hasta\s+las?)\s+(?:\d{1,2}|un[oa]?|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)(?:\s+y\s+(?:media|cuarto))?)(?![\w:])'
REPEAT=r'\b(?:todos los días|cada día|a diario|cada mañana|todas las mañanas|todos los fines de semana|cada semana|cada dos días|una vez al mes)\b'
DATE=r'\b(?:pasado mañana|hoy|mañana|(?:el|este|próximo|proximo)\s+(?:'+DAY+r'))\b'
DAYS=r'\b(?:los\s+)?(?:'+DAY+r')(?:\s*(?:,|y|e)\s*(?:'+DAY+r')|\s+(?:'+DAY+r'))*\b'
NEG=r'\b(?:no (?:(?:me|te|lo|la) ){0,2}(?:apuntes|metas|añadas|pongas|recuerdes|quiero|necesito|voy a|hace falta)|sin necesidad de|olvídate de)\b'
PREF=r'\b(?:(?:me (?:suelo )?(?:levanto|levantar|despierto|despertar|acuesto|acostar)|levantarme|despertarme|acostarme)|suelo (?:desayunar|comer|comprar)|normalmente desayuno|me he despertado|me desperté)\b'
# These are general function words/empty discourse, not a task whitelist.
EMPTY=set('hacer estar esta está ser tener poner cosas plan otro otra un una unos unas el la los las me te mi mí yo he hay ahi ahí eso esto pues general cinco dos tres cuatro nada claro'.split())

def find(pattern,text,kind):
 return [{'type':kind,'text':m.group(),'start':m.start(),'end':m.end()} for m in re.finditer(pattern,text,re.I)]
def overlaps(a,b):return a['start']<b['end'] and b['start']<a['end']
def span_dist(a,b):return max(0,a['start']-b['end'],b['start']-a['end'])
def duration(s):
 s=norm(s); m=re.match(r'(un par de|media|\d+|\w+)\s+(minuto|hora)',s)
 if not m:return None
 q,u=m.groups(); n=float(q) if q.isdigit() else .5 if q=='media' else 2 if q=='un par de' else NUM.get(q)
 return int(n*(60 if u=='hora' else 1)) if n is not None else None

def time_value(s):
 s=norm(s); m=re.search(r'(\d{1,2}):(\d{2})',s)
 if m:h,mi=map(int,m.groups())
 else:
  m=re.search(r'\b(\d{1,2}|'+ '|'.join(NUM)+r')\b',s)
  if not m:return None
  h=int(m.group()) if m.group().isdigit() else NUM[m.group()];mi=30 if 'media' in s else 15 if 'cuarto' in s else 0
 if h>23 or mi>59:return None
 return f'{h:02}:{mi:02}'
def temporal(text):
 out=[]
 for pat,k in [(DURATION,'DURATION'),(TIME,'TIME'),(REPEAT,'REPEAT'),(PERIOD,'PERIOD'),(DAYS,'DAYS'),(DATE,'DATE')]:
  for e in find(pat,text,k):
   if k=='DATE' and any(overlaps(e,x) for x in out if x['type'] in ('PERIOD','REPEAT')):continue
   if k=='DAYS' and re.search(r'\b(?:el|este|proximo|próximo)\s*$',text[max(0,e['start']-10):e['start']],re.I):continue
   if k=='TIME' and time_value(e['text']) is None:continue
   out.append(e)
 return sorted(out,key=lambda a:a['start'])
def clause_bounds(text):
 # Break strong punctuation and explicit new-topic transitions, not every conjunction.
 cuts=[0]+[m.end() for m in re.finditer(r'[.!?;]+|\n+',text)]+[m.start() for m in re.finditer(r'\b(?:luego|además|por otra parte|ahora bien|en cambio|pero|aunque|ah,? y|y creo que|y antes de|y a las|y sobre las|y por la)\b',text,re.I)]+[len(text)]
 return sorted(set(cuts))
def clause(e,cuts):
 return next((i for i in range(len(cuts)-1) if cuts[i]<=e['start']<cuts[i+1]),len(cuts)-2)
def clean_action(e,ts,text):
 s=e['text'].strip(' ,.;:'); start=e['start']; end=e['end']
 # Trim any trailing structured temporal fields included in a neural action.
 for t in ts:
  if t['start']>start and t['start']<end and t['type'] in ('DURATION','TIME','PERIOD','DAYS','DATE','REPEAT'):
   end=min(end,t['start'])
 s=text[start:end].strip(' ,.;:')
 if not s or norm(s) in {norm(v) for v in EMPTY} or norm(s) in {'poner cosas','pasarse'}:return None
 if any(overlaps({'start':start,'end':end},t) for t in ts if t['type'] in ('DURATION','TIME','DAYS','DATE') and t['start']<=start):return None
 if e['score']<.45:return None
 return {**e,'text':s,'end':start+len(s)}

def propose(text,entities):
 ts=temporal(text);cuts=clause_bounds(text); actions=[];review=[];prefs=[];excluded=[];unassigned=[]
 for e in entities:
  if e['type']!='ACTION':continue
  a=clean_action(e,ts,text)
  if a is None:continue
  i=clause(a,cuts); before=text[cuts[i]:a['start']]; after=text[a['end']:cuts[i+1]]
  # Local scope only; mixed positive and negative clauses are not resolved automatically.
  neg=list(re.finditer(NEG,before,re.I))
  # Limit negation scope: a subsequent new instruction must not be excluded.
  tail=before[neg[-1].end():] if neg else ''
  local_neg=bool(neg and len(tail)<75 and not re.search(r'\b(?:y creo|en plan|también tengo que|tengo que|debo|quiero|además|entonces)\b',tail,re.I))
  if local_neg or re.match(r'\s*(?:,?\s*)?(?:no hace falta|no me (?:lo |la )?apuntes)',after,re.I):
   excluded.append(a['text']);continue
  if re.search(PREF,before,re.I) and not re.search(r'\b(?:tengo que|debo|quiero|necesito|recuérdame|hay que)\b',before,re.I):
   review.append('Actividad posiblemente descriptiva, no orden: '+a['text'])
  if re.match(r'^(?:\w+(?:ándolo|iéndolo|ándolo|ándola|iéndola)\b|déjalo|déjala|al\s|a la\s)',a['text'],re.I):
   review.append('Referencia o fragmento pendiente: '+a['text']);continue
  actions.append(a)
 for e in entities:
  if e['type']=='NEG_ACTION' and e['score']>=.5:review.append('Posible exclusión neuronal: '+e['text'])
  if e['type']=='REFERENCE' and e['score']>=.6:review.append('Referencia sin resolver: '+e['text'])
 # Preference anchors are independent competitors for temporal values.
 prefanchors=find(PREF,text,'PREFERENCE')
 owners=actions+prefanchors
 records=[{'title':a['text'],'source':[a['start'],a['end']],'fields':{},'evidence':[]} for a in actions]
 precords=[{'text':a['text'],'fields':{},'source':[a['start'],a['end']]} for a in prefanchors]
 for t in ts:
  j=clause(t,cuts)
  options=[(span_dist(a,t),k,a) for k,a in enumerate(owners) if clause(a,cuts)==j and not overlaps(a,t)]
  if not options:unassigned.append(t['text']);continue
  options.sort(key=lambda x:x[0]);dist,k,a=options[0]
  # Ambiguous between two nearby anchors; keep evidence visible instead of guessing.
  if dist>65 or (len(options)>1 and options[1][0]-dist<8):unassigned.append(t['text']);continue
  rec=records[k] if k<len(actions) else precords[k-len(actions)]
  v=time_value(t['text']) if t['type']=='TIME' else duration(t['text']) if t['type']=='DURATION' else t['text']
  if v is None:unassigned.append(t['text']);continue
  rec['fields'].setdefault(t['type'].lower(),[])
  if v not in rec['fields'][t['type'].lower()]:rec['fields'][t['type'].lower()].append(v)
  if 'evidence' in rec and t['text'] not in rec['evidence']:rec['evidence'].append(t['text'])
 # Explicit rescheduling with a pronoun: only a candidate, never mutate an existing task.
 for match in re.finditer(r'\b(?:déjal[ao]|muével[ao]|pásal[ao]|cámbial[ao])\s+(?:para|al?)\s+',text,re.I):
  dates=[t for t in ts if t['type']=='DATE' and 0<=t['start']-match.end()<=3]
  prev=[r for r in records if 0<=match.start()-r['source'][1]<=160]
  if len(dates)==1 and prev and (len(prev)==1 or prev[-1]['source'][1]-prev[-2]['source'][1]>35):
   r=prev[-1];dt=dates[0]['text'];r['suggested_date_correction']=dt
   review.append('Posible cambio de fecha de '+r['title']+' a '+dt+'; confirmar referente y excepción.')
 for r in records:
  if re.search(r'\b(?:algo|cosas)\b',r['title'],re.I):review.append('Revisar si la actividad está suficientemente definida: '+r['title'])
  f=r['fields'];h=f.get('time',[]);p=' '.join(f.get('period',[])).lower()
  # Never silently assume AM/PM: leave literal clock and flag when context suggests otherwise.
  if any(1<=int(x[:2])<=12 for x in h) and re.search(r'tarde|noche|comer|mediodía',p):review.append('Aclarar hora de '+r['title']+': '+', '.join(h)+' / '+p)
  if len(h)>1:review.append('Varias horas para '+r['title']+': distinguir intervalo, corrección o repetición')
  if len(f.get('date',[]))>1:review.append('Fechas en conflicto para '+r['title'])
 for a in find(NEG,text,'NEG'):review.append('Comprobar alcance de exclusión: '+text[a['start']:min(len(text),a['end']+48)])
 if re.search(r'\b(?:hoy ya|déjala|déjalo|rectifico|perdón|no,? hoy|no espera|en realidad)\b',text,re.I):review.append('Hay una posible corrección o excepción; no se ha aplicado automáticamente.')
 if not records:review.append('No se ha identificado una actividad completa con suficiente evidencia.')
 return {'tasks':records,'preferences':precords,'excluded':list(dict.fromkeys(excluded)),'unassigned':list(dict.fromkeys(unassigned)),'review':list(dict.fromkeys(review)),'status':'experimental_review','can_apply':False}
