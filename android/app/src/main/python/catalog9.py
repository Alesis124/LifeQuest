"""Read-only catalog adapter for real LifeQuest Game.encode shape. No API or disk writes.
Confirmation produces a simulated state only; caller must never treat it as committed.
"""
from copy import deepcopy
from datetime import date,timedelta
import re
from text_features import norm
from dialogue8 import schedule
DAYS=['lunes','martes','miercoles','jueves','viernes','sabado','domingo']
EDIT=r'\b(?:modifica(?:r|la|lo|me)?|cambia(?:r|la|lo|me)?|mueve(?:la|lo)?|mover|pasa(?:la|lo)?|pasar|reprograma(?:r|la|lo)?|quita(?:r|le|rle|la|lo)?|elimina(?:r|le|la|lo)?|borra(?:r|le|la|lo)?|pon(?:le|la|lo|er|erle)?|deja(?:la|lo)?|saca(?:le|r)?|anade(?:le|r)?|agrega(?:le|r)?)\b'
STOP=set('la el los las de del al a en para por con y o que me mi mis tu su una un tarea tareas rutina rutinas mision misiones guardada guardado antigua antiguo tengo creada creado puedes podrias puede porfa favor oye mira quiero modificar cambia cambiar modifica mover mueve pasa pasar pon ponle poner quita quitale quitarle quitar elimina eliminar borra borrar dejas deja hora horas dia dias todos todas cada semanalmente semana solo esta este ese esa vez lunes martes miercoles jueves viernes sabado domingo manana hoy pasado noche tarde fecha sin'.split())
def keys(s):return set(re.findall(r'[a-z0-9]+',norm(s)))-STOP

def valid_day(s):
 try:return date.fromisoformat(s).isoformat()==s
 except (ValueError,TypeError):return False

def validate(state):
 if not isinstance(state,dict) or not isinstance(state.get('quests'),list):raise ValueError('Catálogo inválido')
 seen=set()
 for q in state['quests']:
  if not isinstance(q,dict) or not isinstance(q.get('id'),str) or not q['id'] or q['id'] in seen or not isinstance(q.get('title'),str) or not q['title'].strip() or not valid_day(q.get('start')):raise ValueError('Misión inválida o ID duplicado')
  seen.add(q['id'])
  if q.get('frequency','once') not in ('once','repeat','interval') or not isinstance(q.get('weekdays',[]),list) or any(type(d) is not int or not 1<=d<=7 for d in q.get('weekdays',[])):raise ValueError('Recurrencia inválida')
  if q.get('time','') and not re.fullmatch(r'(?:[01]\d|2[0-3]):[0-5]\d',q['time']):raise ValueError('Hora inválida')
  if q.get('end','') and (not valid_day(q['end']) or q['end']<q['start']):raise ValueError('Fecha final inválida')
  if type(q.get('interval',1)) is not int or q.get('interval',1)<1:raise ValueError('Intervalo inválido')
 return deepcopy(state)

class Catalog:
 def __init__(self,state,today):
  self.state=validate(state);self.today=date.fromisoformat(today);self.wait=None;self.proposal=None
 def output(self,kind,message,**extra):return dict(kind=kind,message=message,can_apply=False,**deepcopy(extra))
 def find(self,text,pool=None):
  pool=self.state['quests'] if pool is None else pool;n=norm(text)
  ids=re.findall(r'(?<!\w)#([\w-]+)',n)
  if ids:return [q for q in pool if q['id'].lower() in ids] if len(set(ids))==1 else []
  titles=[q for q in pool if re.search(r'(?<!\w)'+re.escape(norm(q['title']))+r'(?!\w)',n)]
  if titles:
   m=max(len(q['title']) for q in titles);return [q for q in titles if len(q['title'])==m]
  w=keys(text);hits=[]
  for q in pool:
   k=keys(q['title']);over=k&w
   if over:hits.append((len(over),len(over)/max(len(k),1),q))
  if not hits:return []
  best=max((a,b) for a,b,q in hits);return [q for a,b,q in hits if (a,b)==best]
 def list(self):return self.output('catalog','Estas son las tareas del catálogo de prueba.',quests=self.state['quests'])
 def choices(self,qs):return [{'id':q['id'],'title':q['title'],'time':q.get('time',''),'weekdays':q.get('weekdays',[]),'start':q['start']} for q in qs]
 def propose(self,q,text):
  n=norm(text);after=deepcopy(q);patch={};self.proposal=None
  if re.search(r'\b(?:no se si|no tengo claro|tal vez|quiza|igual)\b',n):return self.output('clarify','Aclara qué cambio quieres hacer; no se ha modificado nada.')
  if q.get('frequency','once')!='once' and re.search(r'\b(?:solo hoy|solo manana|solo esta|esta vez|esta semana|solo ese)\b',n):return self.output('unsupported','No se puede cambiar solo una ocurrencia con este módulo.')
  if re.search(r'\b(?:duracion|subtareas|puntos|xp|categoria|fecha limite|hora limite|cada dos dias)\b',n):return self.output('unsupported','Ese atributo todavía no está soportado; no se aplica ningún cambio.')
  removing=re.search(r'\b(?:quita(?:r|le|rle)?|elimina(?:r|le)?|borra(?:r|le)?|saca(?:le|r)?)\b',n)
  day_ids=[i+1 for i,d in enumerate(DAYS) if re.search(r'\b'+d+r's?\b',n)]
  if removing and day_ids:
   if re.search(r'\b\d{1,2}:\d{2}\b|\ba las?\b',n):return self.output('clarify','Has pedido varios cambios. Indica primero cuál quieres proponer.')
   if len(day_ids)!=1:return self.output('clarify','Indica un día de repetición cada vez.')
   if q.get('frequency','once')=='once':return self.output('clarify','Esta tarea no es recurrente; indica si quieres cambiar su fecha.')
   if re.search(r'\b(?:solo esta|solo ese|esta semana|esta vez)\b',n):return self.output('unsupported','La exclusión de una sola ocurrencia aún no está soportada por el catálogo.')
   if not re.search(r'\b(?:todos los|cada|de la rutina|de la repeticion|para siempre|semanalmente|de forma permanente|todas las semanas)\b',n):
    self.wait={'kind':'scope','id':q['id'],'text':text};return self.output('clarify_scope','¿Quieres quitar ese día de todas las semanas o únicamente una ocurrencia?')
   if re.search(r'\b(?:solo esta|solo ese|esta semana|esta vez)\b',n):return self.output('unsupported','La exclusión de una sola ocurrencia aún no está soportada por el catálogo.')
   days=q.get('weekdays',[]) or list(range(1,8));d=day_ids[0]
   if d not in days:return self.output('no_change','Ese día ya está excluido.')
   remain=[x for x in days if x!=d]
   if not remain:return self.output('clarify','Es el último día de repetición. No lo dejo vacío porque en LifeQuest significaría todos los días.')
   patch['weekdays']=remain
  elif re.search(r'\b(?:sin hora|quita(?:le|rle)? (?:la )?hora|borra(?:le)? (?:la )?hora)\b',n):patch['time']=''
  else:
   # Use the dialogue time parser only on text following the target, if identifiable.
   name=norm(q['title']);suffix=n[n.find(name)+len(name):] if name in n else n
   f,clear,ev,uncertain=schedule(suffix)
   if not f and suffix!=n:f,clear,ev,uncertain=schedule(n)
   relative=re.findall(r'\b(?:para|al)\s+(pasado manana|manana|hoy)\b',suffix)
   if relative and not f.get('date'):f['date']=relative
   if uncertain or re.search(r'\b(?:no se si|no tengo claro|tal vez|quiza|igual)\b',n):return self.output('clarify','Hay varias interpretaciones del horario. No he cambiado nada.')
   if f.get('time') and len(f['time'])==1:patch['time']=f['time'][0]
   # Do not silently convert ambiguous 1–12h spoken values without a period.
   if 'time' in patch and not re.search(r'\b\d{1,2}:\d{2}\b',suffix) and int(patch['time'][:2]) in range(1,13) and not re.search(r'\b(?:manana|tarde|noche|madrugada|mediodia)\b',suffix):return self.output('clarify','¿De la mañana o de la tarde?')
   if f.get('date') or day_ids:
    if q.get('frequency','once')!='once':return self.output('clarify_scope','¿Quieres cambiar una ocurrencia o la regla de toda la rutina? De momento no cambio la fecha de inicio de una rutina.')
    # Only resolve unambiguous relative dates or explicit ISO date.
    iso=re.findall(r'\b\d{4}-\d{2}-\d{2}\b',suffix);dates=f.get('date',[])
    if len(iso)==1 and valid_day(iso[0]):patch['start']=iso[0]
    elif len(dates)==1 and norm(dates[0]) in ('hoy','manana','pasado manana'):patch['start']=(self.today+timedelta(days={'hoy':0,'manana':1,'pasado manana':2}[norm(dates[0])])).isoformat()
    else:return self.output('clarify','Indica una fecha exacta AAAA-MM-DD, hoy o mañana.')
   elif re.search(r'\b\d{4}-\d{2}-\d{2}\b',suffix):
    iso=re.findall(r'\b\d{4}-\d{2}-\d{2}\b',suffix)
    if q.get('frequency','once')!='once' or len(iso)!=1 or not valid_day(iso[0]):return self.output('clarify','No puedo determinar una fecha válida de una sola tarea.')
    patch['start']=iso[0]
   if any(k in f for k in ('duration','repeat','days')):return self.output('unsupported','Ese cambio necesita una regla adicional; no se aplican cambios parciales.')
  if not patch:return self.output('clarify','¿Qué dato quieres modificar? Puedo proponer una hora o quitar un día recurrente.')
  if q.get('frequency','once')!='once' and re.search(r'\b(?:solo hoy|solo manana|solo esta|esta vez|esta semana|solo ese)\b',n):return self.output('unsupported','No se puede cambiar solo una ocurrencia con este módulo.')
  after.update(patch)
  if after.get('end','') and after['end']<after['start']:return self.output('clarify','La nueva fecha supera la fecha final existente.')
  # Historical occurrences are not rewritten; changing a recurring definition can affect past due calculations.
  scope='series' if q.get('frequency','once')!='once' else 'once'
  self.proposal={'id':q['id'],'before':deepcopy(q),'after':after,'patch':patch,'scope':scope}
  self.wait=None
  return self.output('proposal','Propuesta pendiente de confirmación. No se ha modificado la aplicación.',proposal=self.proposal)
 def confirm(self,current=None):
  if not self.proposal:return self.output('no_change','No hay cambios pendientes.')
  p=self.proposal;state=validate(current) if current is not None else deepcopy(self.state)
  target=next((q for q in state['quests'] if q['id']==p['id']),None)
  if target!=p['before']:
   self.proposal=None;return self.output('conflict','La tarea cambió desde la propuesta. Hay que volver a consultarla.')
  # Never rewrite completions, checks, moved, xp, notes or unrelated quest fields.
  target.update(deepcopy(p['patch']));self.proposal=None;self.state=state
  return self.output('simulated','Cambio confirmado solo en la copia de prueba; no se ha guardado en LifeQuest.',state=state)
 def handle(self,text):
  n=norm(text).strip(' ¿?¡!.')
  if re.search(r'\b(?:no (?:la |lo |le )?(?:cambies|modifiques|quites|borres|confirmes)|no quiero que)\b',n) or n in ('cancela el cambio','descarta el cambio','no confirmes','no'):self.wait=None;self.proposal=None;return self.output('discarded','Se ha descartado el cambio pendiente.')
  if n in ('confirma el cambio','confirmar cambio','aplica el cambio','confirma','confirmalo'):return self.confirm()
  if n in ('que tareas tengo','que tareas tengo guardadas','muestra mis tareas','lista de tareas','que tengo','ver tareas'):return self.list()
  if self.wait:
   w=self.wait;self.wait=None
   if w['kind']=='target':
    qs=self.find(text,[q for q in self.state['quests'] if q['id'] in w['ids']]);
    if len(qs)==1:return self.propose(qs[0],w['text'])
    self.wait=w;return self.output('clarify','Indica el identificador de la tarea.',choices=self.choices([q for q in self.state['quests'] if q['id'] in w['ids']]))
   if w['kind']=='scope':
    if re.search(r'\b(?:solo|esta semana|esta vez|una ocurrencia)\b',n):return self.output('unsupported','No está implementada la exclusión de una sola ocurrencia; no se cambia la rutina.')
    if re.search(r'\b(?:todos|todas|siempre|cada|rutina|permanente)\b',n):return self.propose(next(q for q in self.state['quests'] if q['id']==w['id']),w['text']+' de la rutina')
    self.wait=w;return self.output('clarify_scope','¿Todas las semanas o una sola ocurrencia?')
  if not re.search(EDIT,n):return self.output('chat','Puedes consultar o proponer modificaciones de tareas guardadas.')
  # Reject fresh creation directives rather than treat a verb as a catalog edit.
  if re.match(r'^(?:tengo que|debo|necesito)\b',n):return self.output('chat','Esto no parece una modificación del catálogo.')
  self.proposal=None;qs=self.find(text)
  if len(qs)!=1:
   if qs:self.wait={'kind':'target','ids':[q['id'] for q in qs],'text':text}
   return self.output('clarify','No encuentro una tarea única. Indica el nombre o ID exacto.',choices=self.choices(qs))
  return self.propose(qs[0],text)
