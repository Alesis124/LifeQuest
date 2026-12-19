"""Bounded conversational draft operations. No production writes."""
import re
from datetime import date,timedelta,datetime
from copy import deepcopy
from assistant13 import Assistant13
from assistant10 import clean,parse_date
from dialogue8 import words,schedule,RISK,direct_command,conditional_command
from temporal11 import NUM
from guards20 import reason as guard20, MESSAGES as GUARD20_MESSAGES

Q=re.compile(r'^(?:(?:vale|bueno|entonces|oye|mira)[, ]+)*que (?:tengo que hacer|tengo pendiente|tareas tengo|tareas hay|hay que hacer) (?:para )?(hoy|manana|pasado manana)(?: al final)?$')
PROMOTE=re.compile(r'^(?:(?:vale|bueno|oye|mira|pues)[, ]+)*(?:al final\s+)?(?:si\s+que\s+|si\s+)?(?:voy a hacer|hare|quiero hacer|voy a ponerme con) (?:lo de|la de|el de|lo del|la del|el del) (.+)$')
CANCEL=re.compile(r'\b(?:pero|y)\s+(?:lo de[l]?|la de[l]?|el de[l]?)\s+(.+?)\s+(?:dejalo|dejala|descartalo|descartala|no lo voy a hacer|no la voy a hacer)(?:,?\s*(?:que|porque)\s+no voy a hacerl[oa])?$')
REL=re.compile(r'^(?:(?:aunque pensandolo mejor|pensandolo mejor|vale|bueno|mejor|pues|oye)[, ]+)*(?:ponlo|ponla|muevelo|muevela|pasalo|pasala|retrasalo|retrasala|adelantalo|adelantala)\s+(?:(?:una|un|dos|tres|cuatro|cinco|seis|diez|quince|veinte|treinta|media|\d+)\s+(?:horas?|minutos?)|un cuarto de hora)\s+(?:mas tarde|mas temprano|antes|despues)(?:\s+y\s+que dure\s+(.+))?$')
BEFORE=re.compile(r'^(?:(?:tambien|ademas)[, ]+)?(?:tengo que|debo|necesito)\s+(.+?)\s+(?:antes de (?:ponerme con|hacer|empezar con) (?:eso|ello|lo anterior)|despues de (?:hacer|terminar) (?:eso|ello|lo anterior))[, ]+(?:unos?\s+)?(.+?)\s+(antes|despues)$')

def minutes(t):
 t=t.strip(); special={'un par de horas':120,'media hora':30,'un cuarto de hora':15,'tres cuartos de hora':45,'una hora y media':90,'dos horas y media':150}
 if t in special:return special[t]
 m=re.fullmatch(r'(\d+|'+ '|'.join(NUM)+r'|un|treinta) (horas?|minutos?)',t)
 if not m:return None
 v=int(m[1]) if m[1].isdigit() else {'un':1,'treinta':30,**NUM}[m[1]]
 return v*(60 if m[2].startswith('hora') else 1)

class Assistant17(Assistant13):
 engine_version=37
 def handle(self,text):
  from safety28 import detect,reply,followup
  risk=detect(text)
  if risk:
   self._support28=risk=='personal' or getattr(self,'_support28',False)
   self.wait=None;self.pending=None;self.dialogue.waiting=None
   return self.out('support',reply(risk))
  if getattr(self,'_support28',False):
   status=followup(text)
   if status=='safe':
    self._support28=False
    return self.out('support','Gracias por aclararlo. Podemos retomar la organización cuando quieras. No he cambiado tus tareas.')
   if status=='urgent':return self.out('support','Tu seguridad es lo primero. Llama al 112 si estás en España o a emergencias locales ahora. Si puedes, pide a alguien de confianza que esté contigo y aléjate de cualquier cosa con la que puedas hacerte daño.')
   return self.out('support','Antes de seguir con las tareas, quiero saber si estás a salvo ahora mismo. Si existe peligro inmediato, llama al 112 en España o a emergencias locales. No he cambiado tus tareas.')
  if re.fullmatch(r'(?:que version (?:de (?:ia|lifequest|lifequest ai) )?(?:usas|eres|tengo|esta activa)|cual es tu version|version|/version)',clean(text).strip(' ¿?!.')):
   return self.out('chat',f'Estás usando LifeQuest AI {self.engine_version}. La conversación se procesa en este dispositivo.')
  from coaching34 import answer
  advice=answer(self,text)
  if advice is not None:return self.out('chat',advice)
  return super().handle(text)

 def _start17(self,text):
  d=self.dialogue;d.turn+=1;d.turns[d.turn]=text;d.remember();d.waiting=None;self.route='draft';return d
 def _named17(self,t,pool):
  # No fallback to a sole task if the user names an unknown activity.
  w=words(t)|({'cuarto'} if re.search(r'\bcuarto\b',t) else set());matches=[r for r in pool if w&(words(r['title'])|({'cuarto'} if re.search(r'\bcuarto\b',clean(r['title'])) else set()))]
  return matches[0] if len(matches)==1 else None
 def _update17(self,r,fields,turn,text):
  r['fields'].update(deepcopy(fields));r['last_turn']=turn
  if 'time' in fields:
   for k in ('period','end_time','time_window'):
    if k not in fields:r['fields'].pop(k,None)
  r['changes'].append({'turn':turn,'fields':deepcopy(fields),'clear':[k for k in ('period','end_time','time_window') if 'time' in fields and k not in fields],'evidence':[],'reason':'derived from conversation: '+text})
  if r['status']=='confirmed':r['status']='draft'
 def _handle11(self,text,n):
  if re.search(RISK,n):return super()._handle11(text,n)
  why=guard20(text,bool(self.wait or self.dialogue.waiting or self.pending))
  if why and why!='negative':return self.out('clarify' if why in ('condition','uncertain_selection') else 'chat',GUARD20_MESSAGES[why])
  if why=='negative' and not n.startswith('no '):
   self.wait=None;self.pending=None;self.dialogue.waiting=None;return self.out('chat',GUARD20_MESSAGES[why])
  if conditional_command(n):return self.out('clarify','La instrucción depende de una condición. No he cambiado nada; confirma qué quieres hacer cuando se cumpla.')
  from clarify37 import resolve_times
  resolved=resolve_times(self,text)
  if resolved is not None:return resolved
  if self.wait and direct_command(n) and re.search(r'#[a-z][\w-]*',n):
   # A newly named catalog operation supersedes the unresolved old target/scope.
   self.wait=None
  d=self.dialogue;pool=d.active({'draft','pending','confirmed','habit'});m=Q.fullmatch(n.replace('¿',''))
  if m:
   day=parse_date(m[1],self.today);dates={x['id']:x['resolved_date'] for x in self.resolved_dates()};items=[r for r in pool if dates.get(r['id'])==day.isoformat()];undated=[r for r in pool if dates.get(r['id']) is None];occ=[o for q in self.base['quests'] if (o:=self.occurrence(q['id'],day))['scheduled']]
   return self.out('agenda','Estas son las propuestas para '+day.isoformat()+'. Las tareas ficticias ya guardadas se muestran aparte; ninguna propuesta nueva se ha guardado.',items=items,occurrences=occ,undated=undated)
  if self.pending or self.wait or d.waiting or self.route!='draft':return super()._handle11(text,n)
  m=PROMOTE.fullmatch(n)
  if m:
   tail=m[1];c=CANCEL.search(tail);first=tail[:c.start()].strip(' ,') if c else tail
   if re.search(r'\b(?:si|igual|quiza|tal vez|no se|o|aunque|pero)\b',first):return super()._handle11(text,n)
   f,clear,ev,unc=schedule(first);clock,val=self.clock_delta(first)
   # Use the activity text before the date/time, not the scheduling tokens, for matching.
   name=re.split(r'\b(?:hoy|manana|pasado manana|a las?|sobre las?)\b',first,maxsplit=1)[0].strip()
   r=self._named17(name,[x for x in pool if x['status']=='pending']);other=self._named17(c[1],pool) if c else None
   if not r or unc or clear or clock!='time' or not parse_date(first,self.today) or c and (not other or other['id']==r['id']):return self.out('clarify','Indica qué posibilidad quieres convertir en tarea y qué otra quieres retirar. No he cambiado nada.')
   d=self._start17(text);f={'date':[parse_date(first,self.today).isoformat()],'time':[val]};self._update17(r,f,d.turn,text);r.update(state='firm',status='draft');r['details'].pop('alternatives',None);r['details'].pop('schedule_unresolved',None)
   ids=[r['id']]
   if other:other['previous_status']=other['status'];other['status']='cancelled';other['last_turn']=d.turn;ids.append(other['id'])
   d.focus=r['id'];return d.result('edit','He convertido la posibilidad en una tarea firme propuesta'+(' y retirado la otra actividad' if other else '')+'. No he guardado nada.',ids)
  m=REL.fullmatch(n)
  if m:
   r=next((x for x in pool if x['id']==d.focus and x['state']=='firm'),None);part=re.search(r'((?:una|un|dos|tres|cuatro|cinco|seis|diez|quince|veinte|treinta|media|\d+)\s+(?:horas?|minutos?)|un cuarto de hora)\s+(mas tarde|mas temprano|antes|despues)',n);shift=minutes(part[1]);duration=minutes(m[1]) if m[1] else None
   if not r or r.get('details',{}).get('suggested_time') or len(r['fields'].get('time',[]))!=1 or not shift or m[1] and not duration:return self.out('clarify','Necesito una actividad concreta con hora conocida y una duración inequívoca. No he cambiado nada.')
   h,mi=map(int,r['fields']['time'][0].split(':'));total=h*60+mi+shift*(1 if part[2] in ('mas tarde','despues') else -1)
   if not 0<=total<1440:return self.out('clarify','El cambio cruza medianoche. Confirma la nueva fecha y hora.')
   f={'time':[f'{total//60:02d}:{total%60:02d}']};
   if duration:f['duration']=[duration]
   d=self._start17(text);self._update17(r,f,d.turn,text);d.focus=r['id'];return d.result('edit','He ajustado la hora'+(' y la duración' if duration else '')+' de la tarea anterior.',[r['id']])
  m=BEFORE.fullmatch(n)
  if m:
   r=next((x for x in pool if x['id']==d.focus and x['state']=='firm'),None);delta=minutes(m[2]);day=next((x['resolved_date'] for x in self.resolved_dates() if r and x['id']==r['id']),None)
   if not r or r.get('details',{}).get('suggested_time') or not delta or not day or len(r['fields'].get('time',[]))!=1 or ('despues de' in n)!=(m[3]=='despues'):return self.out('clarify','Necesito saber a qué tarea y horario te refieres. No he añadido nada.')
   h,mi=map(int,r['fields']['time'][0].split(':'));total=h*60+mi-delta if m[3]=='antes' else h*60+mi+delta
   if not 0<=total<1440:return self.out('clarify','La hora relativa cruza medianoche. Indica el día y hora.')
   # The activity must be recognized by the existing model, independently of the relation.
   clause=text[:m.end(1)];p=d.analyze(clause);tasks=p.get('tasks',[])
   if len(tasks)!=1 or p.get('pending') or p.get('excluded'):return self.out('clarify','No he identificado una única actividad nueva. Indica su nombre.')
   row=tasks[0];d=self._start17(text);i=d.next_id;d.next_id+=1;f={'date':[day],'time':[f'{total//60:02d}:{total%60:02d}']}
   d.items[i]={'id':i,'title':row['title'],'fields':f,'status':'draft','state':'firm','origin_turn':d.turn,'last_turn':d.turn,'source':row.get('source'),'evidence':row.get('evidence',[]),'changes':[],'details':{'relative_to':{'text':text[m.end(1):].strip(),'task_id':r['id'],'offset_minutes':total-(h*60+mi)}}};d.focus=i
   return d.result('add','He propuesto la actividad antes o después de la hora de la tarea de referencia. El horario se ha calculado ahora, no queda vinculado automáticamente.',[i])
  return super()._handle11(text,n)
