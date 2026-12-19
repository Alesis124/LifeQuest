"""Checkpoint 10: unified, offline dialogue/catalog sandbox. No application write API.
The journal is a proposed future schema, not a Game.encode migration.
"""
from copy import deepcopy
from datetime import date,timedelta
import re
from catalog9 import Catalog,validate,DAYS,keys,valid_day
from dialogue8 import new_narrative, Dialogue,RISK,schedule
from text_features import norm

CLOCK=r'(?<!\d)([01]?\d|2[0-3]):([0-5]\d)(?!\d)'
CHANGE=r'\b(?:cambia\w*|modifica\w*|mueve\w*|pasa\w*|reprograma\w*|quita\w*|elimina\w*|borra\w*|pon\w*|deja\w*|anade\w*|agrega\w*|salta\w*|cancela\w*|mejor)\b'
CONFIRM={'confirma','confirma el cambio','confirmalo','aplica el cambio','acepta el cambio'}
DISCARD={'descarta el cambio','cancela el cambio','no confirmes','no','olvidalo'}

def clean(t):return norm(t).strip(' ¿?¡!.')
def due(q,d):
 s=d.isoformat();start=q['start'];end=q.get('end','')
 if s<start or end and s>end:return False
 if q.get('frequency','once')=='once':return s==start
 return all(not q.get(k) or v in q[k] for k,v in [('weekdays',d.isoweekday()),('months',d.month),('monthDays',d.day)]) and (q.get('frequency')!='interval' or (d-date.fromisoformat(start)).days%q.get('interval',1)==0)

def parse_date(t,today):
 n=clean(t);iso=re.findall(r'\b\d{4}-\d{2}-\d{2}\b',n)
 if iso:return date.fromisoformat(iso[0]) if len(iso)==1 and valid_day(iso[0]) else None
 matches=re.findall(r'\b(?:pasado manana|hoy|manana|ayer)\b',re.sub(r'\b(?:de|por) la manana\b','',n))
 if matches:
  return today+timedelta(days={'hoy':0,'manana':1,'pasado manana':2,'ayer':-1}[matches[0]]) if len(set(matches))==1 else None
 days=[i+1 for i,d in enumerate(DAYS) if re.search(r'\b'+d+r'\b',n)]
 if len(days)==1:
  offset=(days[0]-today.isoweekday())%7
  if re.search(r'\b(?:proximo|siguiente)\b',n) and offset==0:offset=7
  return today+timedelta(days=offset)
 return None

def time_delta(t):
 """Use legacy temporal parser, but distinguish spoken AM/PM and final correction.
 Return status, time. No clock guessed on ambiguity or malformed minutes.
 """
 n=clean(t)
 if re.search(r'\b(?:no se si|no tengo claro|tal vez|quiza|igual)\b',n):return 'ambiguous',None
 if re.search(r'\b(?:sin hora|quita(?:le|rle)? (?:la )?hora|borra(?:le)? (?:la )?hora)\b',n):return 'clear',''
 if re.search(r'\b(?:\d{1,2}:\d{2})\s+o\s+(?:a las? )?\d{1,2}:\d{2}\b|\b(?:manana|tarde|noche)\s+o\s+(?:de la )?(?:manana|tarde|noche)\b',n):return 'ambiguous',None
 # Resolve explicit old->new separator before reading the destination.
 if re.search(r'\bde las?\s+'+CLOCK+r'\s+a las?\s+',n):n=re.split(r'\s+a las?\s+',n,maxsplit=1)[1];n='a las '+n
 # A correction of only the daypart keeps the clock number.
 m=re.search(r'\bde la (manana|tarde|noche|madrugada)\s*,\s*(?:no|perdon)\s*,?\s*de la (manana|tarde|noche|madrugada)\b',n)
 if m:n=n[:m.start()]+'de la '+m.group(2)+n[m.end():]
 if re.search(r'\b\d{1,2}:\d{2}\b',n) and any(not re.fullmatch(CLOCK,x) for x in re.findall(r'\b\d{1,2}:\d{2}\b',n)):return 'ambiguous',None
 # Explicit colloquial quarter-before and inconsistent 24h/daypart.
 numbers={'una':1,'uno':1,'dos':2,'tres':3,'cuatro':4,'cinco':5,'seis':6,'siete':7,'ocho':8,'nueve':9,'diez':10,'once':11,'doce':12}
 q=re.search(r'\ba las? (\d{1,2}|'+ '|'.join(numbers)+r') menos cuarto de la (manana|tarde|noche|madrugada)\b',n)
 if q and len(re.findall(r'\ba las?\b',n))==1:
  h=int(q.group(1)) if q.group(1).isdigit() else numbers[q.group(1)];part=q.group(2)
  if not 1<=h<=12 or h==12 and part=='manana':return 'ambiguous',None
  h=h%12+(12 if part in ('tarde','noche') and h!=12 else 0);return 'time',f'{(h-1)%24:02d}:45'
 c=re.search(CLOCK+r'\s+de la (manana|tarde|noche|madrugada)',n)
 if c and int(c.group(1))>=13 and c.group(3) in ('manana','madrugada'):return 'ambiguous',None
 f,_,_,unc=schedule(n)
 if unc:return 'ambiguous',None
 vals=f.get('time',[])
 if len(vals)!=1:return ('ambiguous',None) if vals or re.search(r'\ba las?\s+(?:\d|una\b|dos\b|tres\b|cuatro\b|cinco\b|seis\b|siete\b|ocho\b|nueve\b|diez\b|once\b|doce\b)|\d+:\d+',n) else ('absent',None)
 v=vals[0]
 if int(v[:2])==12 and re.search(r'\bde la madrugada\b',n):v='00'+v[2:]
 if int(v[:2]) in (0,12) and re.search(r'\bde la manana\b',n) and re.search(r'\b(?:doce|12)\b',n):return 'ambiguous',None
 if not re.fullmatch(r'(?:[01]\d|2[0-3]):[0-5]\d',v):return 'ambiguous',None
 if not re.search(CLOCK,n) and int(v[:2]) in range(1,13) and not re.search(r'\b(?:de la manana|de la tarde|de la noche|de la madrugada|del mediodia)\b',n):return 'ambiguous',None
 return 'time',v

class Dialogue10(Dialogue):
 """Additional dialogue-only temporal forms. Legacy model extraction unchanged."""
 def handle(self,text):
  n=clean(text)
  # Explicit duration edits are not new tasks. Preserve source evidence and all other fields.
  m=re.search(r'\b(?:un cuarto de hora|tres cuartos de hora|una hora y cuarto|dos horas y media|media hora|hora y media)\b',norm(text))
  if m and self.active() and re.match(r'^(?:que dure|que sean|ponle|dejalo|dejala|cambia|mejor|durante)\b',n) and not re.search(r'\b(?:tengo que|debo|necesito|anade|apunta)\b',n):
   # Do not silently drop other requested temporal fields or uncertainty.
   f,clear,ev,unc=schedule(text)
   if not set(f)-{'duration'} and not clear and not unc:
    mins={'un cuarto de hora':15,'tres cuartos de hora':45,'una hora y cuarto':75,'dos horas y media':150,'media hora':30,'hora y media':90}[m.group()]
    self.turn+=1;self.turns[self.turn]=text
    pool=self.active({'draft','confirmed','pending','habit'});ids=self.targets(re.sub(r'\b(?:que dure|que sean|duracion de|duracion)\b','',text[:m.start()],flags=re.I),pool)
    delta=({'duration':[mins]},[],[{'field':'duration','text':text[m.start():m.end()],'source':[m.start(),m.end()]}],False,self.turn)
    if len(ids)==1:return self.apply('edit',ids,delta)
    return self.clarify('edit',text,pool,delta)
  q=re.search(r'\ba las? [^,.!?]+?menos cuarto de la (?:manana|tarde|noche|madrugada)\b',norm(text))
  if q and self.active() and re.match(r'^(?:cambia\w*|mueve\w*|pasa\w*|mejor|pon\w*|a las?)\b',n):
   status,v=time_delta(text);f,clear,ev,unc=schedule(text)
   if status=='time' and not set(f)-{'time','period'} and not clear and not unc:
    self.turn+=1;self.turns[self.turn]=text;pool=self.active({'draft','confirmed','pending','habit'});ids=self.targets(text[:q.start()],pool)
    f['time']=[v];ev=[e for e in ev if e['field']!='time']+[{'field':'time','text':text[q.start():q.end()],'source':[q.start(),q.end()]}];delta=(f,clear,ev,False,self.turn)
    if len(ids)==1:return self.apply('edit',ids,delta)
    return self.clarify('edit',text,pool,delta)
  if self.active() and re.match(r'^(?:la|el) (?:primera|primero|segunda|segundo|tercera|tercero|cuarta|cuarto|ultima|ultimo) (?:para|el|a)\b',n):
   f,clear,ev,unc=schedule(text)
   if f and not unc:
    self.turn+=1;self.turns[self.turn]=text;pool=self.active({'draft','confirmed','pending','habit'});ids=self.targets(text,pool);delta=(f,clear,ev,False,self.turn)
    if len(ids)==1:return self.apply('edit',ids,delta)
    return self.clarify('edit',text,pool,delta)
  return super().handle(text)
 def apply(self,act,ids,delta=None):
  if act=='edit' and delta and delta[0].get('time'):
   f,clear,ev,unc,turn=deepcopy(delta);source=self.turns[turn];n=norm(source)
   # Only repair explicitly recognized new forms, not an entire multi-task dictation.
   if re.search(r'\bmenos cuarto\b|\b(?:doce|12(?::\d\d)?)\b[^,.]{0,20}de la (?:manana|madrugada)\b|'+CLOCK+r'\s+de la (?:manana|madrugada)',n):
    status,v=time_delta(source)
    if status=='ambiguous':return self.result('clarify','La hora no es inequívoca. Indica una hora en formato de 24 horas.')
    if status=='time':
     f['time']=[v]
     if 'menos cuarto' in n:
      # Entire source phrase is evidence; offsets refer to original message.
      m=re.search(r'\ba las? [^,.!?]+?menos cuarto de la (?:manana|tarde|noche|madrugada)\b',n)
      if m:ev=[e for e in ev if e['field']!='time']+[{'field':'time','text':source[m.start():m.end()],'source':[m.start(),m.end()]}]
     delta=(f,clear,ev,unc,turn)
  return super().apply(act,ids,delta)

class Assistant:
 def __init__(self,state,today,analyze):
  self.base=validate(state);self.today=date.fromisoformat(today);self.dialogue=Dialogue10(analyze);self.journal=[];self.pending=None;self.wait=None;self.focus=None;self.route='draft'
 def out(self,kind,message,**data):return dict(kind=kind,message=message,can_apply=False,**deepcopy(data))
 def quest(self,id,d=None):
  d=d or self.today;q=deepcopy(next(x for x in self.base['quests'] if x['id']==id))
  for e in sorted(self.journal,key=lambda x:x['effective']):
   if e['id']==id and e['scope']=='future' and e['effective']<=d.isoformat():q.update(e['patch'])
  return q
 def catalog(self,d=None):return [self.quest(x['id'],d) for x in self.base['quests']]
 def occurrence(self,id,d):
  q=self.quest(id,d);s=d.isoformat();m=self.base.get('moved',{});k=id+'@'+s
  scheduled=(due(q,d) and k not in m) or any(x.startswith(id+'@') and v==s for x,v in m.items());time=q.get('time','')
  for e in self.journal:
   if e['id']==id and e['scope']=='occurrence' and e['effective']==s:
    if e['patch'].get('skip'):scheduled=False
    if 'time' in e['patch']:time=e['patch']['time']
  return {'id':id,'title':q['title'],'date':s,'scheduled':scheduled,'time':time,'done':k in self.base.get('completions',{})}
 def find(self,t,pool=None):
  pool=self.catalog() if pool is None else pool
  c=Catalog({'quests':pool},self.today.isoformat());qs=c.find(t,pool)
  # A shared generic verb alone is not enough to identify a stored task.
  generic=set('ir hacer poner sacar llamar revisar enviar preparar comprar llevar recoger cambiar limpiar guardar ordenar mirar buscar tomar'.split())
  if not re.search(r'#[\w-]+',t):
   qs=[q for q in qs if norm(q['title']) in norm(t) or (keys(q['title'])&keys(t))-generic]
  # Old time may be a qualifier, not a new time.
  n=clean(t);m=re.search(r'\b(?:de las?|que tengo a las?|que esta a las?)\s+'+CLOCK,n)
  if m and len(qs)>1:
   v=f'{int(m.group(1)):02d}:{m.group(2)}';qs=[q for q in qs if q.get('time')==v]
  return qs
 def choices(self,qs):return [{k:q.get(k) for k in ('id','title','time','weekdays','start')} for q in qs]
 def clock_delta(self,text):return time_delta(text)
 def propose(self,id,text,scope=None,when=None):
  self.pending=None;q=self.quest(id);n=clean(text);self.focus=id
  if re.search(r'\b(?:no se si|no tengo claro|tal vez|quiza|igual)\b',n):return self.out('clarify','Aclara qué cambio deseas.')
  if re.search(r'\b(?:duracion|subtareas|puntos|xp|categoria|fecha limite|hora limite|cada dos dias)\b',n):return self.out('unsupported','Atributo todavía no soportado; no se aplica un cambio parcial.')
  recurring=q.get('frequency','once')!='once';remove=bool(re.search(r'\b(?:quita\w*|elimina\w*|borra\w*|salta\w*|cancela\w*)\b',n));add=bool(re.search(r'\b(?:anade\w*|agrega\w*)\b',n));days=[i+1 for i,d in enumerate(DAYS) if re.search(r'\b'+d+r's?\b',re.split(r'\ba partir de(?:l)?\b',n,maxsplit=1)[0])]
  single=bool(re.search(r'\b(?:solo (?:hoy|manana|este|esta|ese|esa)|esta vez|esta semana|una ocurrencia|solo el|solo la)\b',n))
  permanent=bool(re.search(r'\b(?:todos los|todas las semanas|cada|de la rutina|para siempre|semanalmente|a partir de(?:l)?)\b',n))
  if single and permanent:return self.out('clarify','Has indicado dos alcances incompatibles.')
  if scope is None:scope='occurrence' if single else 'future' if permanent or not recurring else None
  # Separate target qualifier before edit, destination after edit. For duplicate old time after title, use last explicit destination.
  tail=n;qm=norm(q['title']);idx=n.find(qm)
  if idx>=0:tail=n[idx+len(qm):] or n
  qualifier=re.search(r'\bde las?\s+'+CLOCK,n)
  edit_after=re.search(CHANGE,n[qualifier.end():]) if qualifier else None
  if qualifier and edit_after:tail=n[qualifier.end()+edit_after.end():]
  elif re.search(r'\bde las?\s+'+CLOCK+r'\s+a las?\s+',n):tail=n
  elif re.search(r'\bde las?\s+'+CLOCK,n) and len(re.findall(CLOCK,n))>1:tail='a las '+re.findall(CLOCK,n)[-1][0]+':'+re.findall(CLOCK,n)[-1][1]
  if re.search(r'\b(?:hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\s+o\s+(?:el |la |al )?(?:hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b',tail):return self.out('clarify','Indica una sola fecha.')
  ts,v=self.clock_delta(tail)
  if ts=='absent' and re.search(r'\b(?:sin hora|quita(?:le|rle)? (?:la )?hora|borra(?:le)? (?:la )?hora)\b',n):ts,v='clear',''
  if ts=='ambiguous':
   self.wait={'kind':'time','id':id,'text':text,'scope':scope,'when':when};return self.out('clarify_time','¿Qué hora exacta quieres utilizar?')
  patch={};effective=self.today
  if recurring and scope is None and (days and (remove or add) or ts in ('time','clear')):
   self.wait={'kind':'scope','id':id,'text':text};return self.out('clarify_scope','¿Solo una ocurrencia o todas las futuras?')
  if scope=='occurrence':
   effective=when or parse_date(n,self.today)
   if effective is None:
    self.wait={'kind':'date','id':id,'text':text,'scope':scope};return self.out('clarify_date','¿Qué fecha concreta quieres modificar?')
   if effective<self.today:return self.out('unsupported','No se cambian ocurrencias pasadas.')
   occ=self.occurrence(id,effective)
   if not occ['scheduled'] or occ['done']:return self.out('no_change','No hay una ocurrencia pendiente en esa fecha.')
   if remove and ts=='absent':patch={'skip':True}
   elif ts in ('time','clear'):patch={'time':v}
   else:return self.out('unsupported','No puedo interpretar esa excepción puntual.')
  elif recurring:
   if re.search(r'\ba partir de(?:l)?\b',n):
    effective=parse_date(re.split(r'\ba partir de(?:l)?\b',n,maxsplit=1)[1],self.today)
    if effective is None or effective<self.today:return self.out('clarify','Indica una fecha de efecto futura válida.')
   if (remove or add) and days and ts=='absent':
    old=self.quest(id,effective).get('weekdays',[]) or list(range(1,8));new=sorted(set(old)-set(days) if remove else set(old)|set(days))
    if not new:return self.out('clarify','Eliminar el último día no puede representarse como lista vacía.')
    if new==old:return self.out('no_change','Los días ya son esos.')
    patch={'weekdays':new}
   elif ts in ('time','clear') and not (remove or add) and not days:patch={'time':v}
   elif ts in ('time','clear') and not days:patch={'time':v}
   else:return self.out('unsupported','No interpreto ese cambio de serie sin ambigüedad.')
  else:
   if remove and ts=='absent':return self.out('unsupported','No se elimina una tarea puntual en esta simulación.')
   if ts in ('time','clear'):patch['time']=v
   d=parse_date(tail,self.today)
   date_phrase=re.sub(r'\b(?:de|por) la manana\b','',tail)
   if d is None and re.search(r'\b(?:hoy|manana|ayer|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b|\d{4}-\d{2}-\d{2}',date_phrase):return self.out('clarify','La fecha no es inequívoca; no aplico un cambio parcial.')
   if d is not None:
    if d<self.today or q['start']<self.today.isoformat() or q.get('end','') and d.isoformat()>q['end']:return self.out('unsupported','No se cambia una fecha pasada o fuera del límite.')
    patch['start']=d.isoformat()
   if not patch:return self.out('clarify','Indica una fecha u hora concreta.')
   if q['start']<self.today.isoformat() or id+'@'+q['start'] in self.base.get('completions',{}):return self.out('unsupported','La tarea ya pertenece al historial.')
   scope='future'
  if scope=='future' and all(q.get(k)==v for k,v in patch.items()):return self.out('no_change','La tarea ya tiene esos datos.')
  self.wait=None;self.pending={'id':id,'scope':scope,'effective':effective.isoformat(),'patch':patch,'before':deepcopy(q),'base':deepcopy(self.base),'journal':deepcopy(self.journal)}
  return self.out('proposal','Propuesta pendiente de confirmación, sin escritura real.',proposal={k:v for k,v in self.pending.items() if k not in ('base','journal')})
 def confirm(self,current=None):
  p=self.pending;self.pending=None;self.wait=None
  if not p:return self.out('no_change','No hay propuesta pendiente.')
  if current is not None and validate(current)!=p['base'] or self.base!=p['base'] or self.journal!=p['journal']:return self.out('conflict','El catálogo cambió. Vuelve a solicitar el cambio.')
  e={k:deepcopy(p[k]) for k in ('id','scope','effective','patch')};self.journal.append(e)
  return self.out('simulated','Confirmado solo en el diario experimental.',event=e)
 def handle(self,text):
  n=clean(text)
  if re.search(RISK,n):self.pending=None;self.wait=None;return self.dialogue.handle(text)
  if n in DISCARD or re.match(r'^no (?:quiero que |me |lo |la |le )?(?:cambies|modifiques|confirmes|borres|canceles|elimines|toques)\b',n):
   if self.route=='catalog':self.pending=None;self.wait=None;return self.out('discarded','Se ha descartado la propuesta.')
  if n in CONFIRM and self.route=='catalog':
   if self.wait:return self.out('clarify','Primero resuelve la aclaración.')
   return self.confirm()
  if n in ('deshaz','deshazlo','deshacer','anula el ultimo cambio') and self.route=='catalog':
   self.pending=None;self.wait=None
   if self.journal:self.journal.pop();return self.out('undo','Deshecho el último cambio simulado.')
   return self.out('no_change','No hay cambios que deshacer.')
  if re.match(r'^(?:que tareas (?:tengo|hay)|muestra(?:me)? (?:mis |las )?tareas|lista de tareas|ver tareas)',n):
   d=parse_date(n,self.today)
   if d is not None:return self.out('catalog_day','Ocurrencias previstas.',occurrences=[o for q in self.base['quests'] if (o:=self.occurrence(q['id'],d))['scheduled']])
   return self.out('catalog','Tareas guardadas y borrador.',quests=self.catalog(),items=list(self.dialogue.items.values()),journal=self.journal)
  fresh=bool(re.match(r'^(?:(?:oye|mira|bueno|vale)\s*[, ]+)*(?:tengo que|debo|necesito|apunta|anota|incluye|tambien tengo que)\b',n))
  if re.match(r'^(?:anade|agrega)\b',n) and not re.search(r'\b(?:todos los|cada|a la rutina|guardada|existente)\b',n):fresh=True
  # Long, non-imperative narratives go to the existing planner, not the catalog.
  if len(n.split())>55 and not re.match(r'^(?:oye[, ]+|mira[, ]+)?(?:me puedes |puedes |podrias )?(?:cambia|modifica|quita|mueve|pasa|reprograma)\w*\b',n):fresh=True
  if new_narrative(n):fresh=True
  if self.wait and not fresh:
   w=self.wait;self.wait=None;self.route='catalog'
   if w['kind']=='namespace':
    if re.search(r'\b(?:guardada|antigua|catalogo)\b',n) and len(w['ids'])==1:return self.propose(w['ids'][0],w['text'])
    if re.search(r'\b(?:nueva|borrador|propuesta)\b',n) and len(w['draft_ids'])==1:
     self.route='draft';return self.dialogue.handle(w['text'])
    if re.fullmatch(r'#[a-z][\w-]*',n) and n[1:] in w['ids']:return self.propose(n[1:],w['text'])
    self.wait=w;return self.out('clarify','Indica si es la guardada o la del borrador.')
   if w['kind']=='target':
    pool=[q for q in self.catalog() if q['id'] in w['ids']];qs=self.find(text,pool)
    if len(qs)!=1:
     m=re.search(CLOCK,n);qs=[q for q in pool if m and q.get('time')==f'{int(m.group(1)):02d}:{m.group(2)}']
    if len(qs)==1:return self.propose(qs[0]['id'],w['text'])
    self.wait=w;return self.out('clarify','Indica el ID de una tarea.',choices=self.choices(pool))
   if w['kind']=='scope':
    if re.search(r'\b(?:todas|todos|siempre|cada|futuras|permanente)\b',n):return self.propose(w['id'],w['text'],'future')
    if re.search(r'\b(?:solo|esta semana|esta vez|una ocurrencia)\b',n):return self.propose(w['id'],w['text'],'occurrence',parse_date(n,self.today) or parse_date(w['text'],self.today))
   if w['kind']=='date':
    d=parse_date(n,self.today)
    if d:return self.propose(w['id'],w['text'],w['scope'],d)
   if w['kind']=='time':
    status,v=self.clock_delta(text)
    if status=='time':
     old=w['text'];d=parse_date(old,self.today);suffix=(' para '+d.isoformat()) if d and w['scope']!='occurrence' else ''
     return self.propose(w['id'],'Cambia #'+w['id']+' a las '+v+suffix,w['scope'],w['when'] or (d if w['scope']=='occurrence' else None))
   self.wait=w;return self.out('clarify','Sigo necesitando esa aclaración.')
  if fresh:
   self.pending=None;self.wait=None;self.route='draft';return self.dialogue.handle(text)
  if self.route=='catalog' and self.focus and re.match(r'^(?:a las? |sobre las? |sin hora|para manana|el (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))',n) and not re.search(CHANGE,n):
   self.pending=None;return self.propose(self.focus,'Cambia #'+self.focus+' '+text)
  if re.search(CHANGE,n):
   qs=self.find(text);explicit=bool(re.search(r'\b(?:guardad[oa]s?|antigu[oa]s?|del catalogo|que tengo|ya creada|existente)\b|#[a-z][\w-]*',n))
   dw=keys(text)-set('quitale quitalo quitala cambialo cambiala modificalo modificala mejor ponlo ponla ponle muevelo muevela pasalo pasala tambien ahora eso misma mismo'.split());drafts=[x for x in self.dialogue.active() if keys(x['title'])&dw]
   if qs and drafts and not explicit:
    self.pending=None;self.wait={'kind':'namespace','ids':[q['id'] for q in qs],'draft_ids':[x['id'] for x in drafts],'text':text};self.route='catalog';return self.out('clarify','¿Te refieres a una tarea guardada o a una propuesta nueva?',choices=self.choices(qs),draft_choices=[{'id':x['id'],'title':x['title']} for x in drafts])
   if qs or explicit or self.route=='catalog' and not dw:
    self.route='catalog';self.pending=None
    if not qs and self.focus and not dw and not explicit:qs=[self.quest(self.focus)]
    if len(qs)!=1:
     self.wait={'kind':'target','ids':[q['id'] for q in qs],'text':text} if qs else None
     return self.out('clarify','Indica una tarea guardada concreta.',choices=self.choices(qs))
    return self.propose(qs[0]['id'],text)
  if self.route=='catalog' and self.pending:return self.out('chat','La propuesta sigue pendiente de confirmación o descarte.')
  self.route='draft';return self.dialogue.handle(text)
