"""Checkpoint 11: explicit compound turn orchestration, experimental only."""
from copy import deepcopy
import re
from assistant10 import Assistant, clean, CONFIRM, DISCARD, CHANGE, CLOCK, time_delta, parse_date, DAYS
from dialogue8 import RISK
from temporal11 import clock_delta11

# A bounded grammar: split only explicit independent instructions, not ordinary lists.
ACK=re.compile(r'^(?:si[, ]+)?(?:confirma(?:lo)?(?: el cambio)?|aplica el cambio|acepta el cambio|descarta el cambio|cancela el cambio)\s*(?:[.;]\s*(?:y\s+)?|,\s*y\s+|\s+y\s+)(.+)$',re.I)
DRAFT_ACK=re.compile(r'^(confirma(?:\s+(?:la|el))?\s+(?:#\d+|primera|primero|segunda|segundo|tercera|tercero|cuarta|cuarto|ultima|ultimo|todas las propuestas))\s*(?:[.;]\s*(?:y\s+)?|,\s*y\s+|\s+y\s+)(.+)$')
FOLLOW=re.compile(r'^(?:y\s+)?(?:desde|a partir de(?:l)?)\s+(.+?)\s+(?:quiero\s+(?:ir|hacerlo|hacerla|empezar)|ponlo|ponla|cambialo|cambiala|muevelo|muevela)\s+(a las? .+)$')
# Explicit second edit only; don't split 'lunes y miércoles', alternatives or objects.
SECOND=re.compile(r'\s*(?:;\s*|\.\s*(?:y\s+)?|,\s*y\s+|\s+y\s+)(?=(?:quita(?:le|lo|la)?|elimina(?:le|lo|la)?|anade(?:le)?|agrega(?:le)?|cambia(?:le|lo|la)?|pon(?:le|lo|la)?|mueve(?:lo|la)?|pasa(?:lo|la)?)\b)')

class Assistant11(Assistant):
 def __init__(self,state,today,analyze):
  super().__init__(state,today,analyze);self.turn_days={};self.session_notice=None
 def clock_delta(self,text):return clock_delta11(text)
 def handle(self,text):
  n=clean(text);before=self.dialogue.turn
  if re.search(RISK,n):r=super().handle(text)
  else:r=self._handle11(text,n)
  for i in range(before+1,self.dialogue.turn+1):self.turn_days[i]=self.today.isoformat()
  return r
 def _handle11(self,text,n):
  dm=DRAFT_ACK.match(n)
  if dm:
   if self.pending or self.wait:return self.out('clarify','Primero confirma o descarta el cambio del catálogo que sigue pendiente.')
   self.route='draft';first=self.dialogue.handle(dm.group(1))
   if first['kind']!='confirm':return first
   second=self._handle11(dm.group(2),clean(dm.group(2)))
   return self.out('compound','Borrador confirmado en la simulación; la segunda instrucción se evalúa por separado.',steps=[first,second],**({'proposal':second['proposal']} if 'proposal' in second else {}))
  m=ACK.match(n)
  if m and self.route=='catalog':
   # Explicit acknowledgement applies only to the existing proposal, never the second command.
   if self.wait or not self.pending:return self.out('clarify','No hay un cambio inequívoco pendiente de confirmación.')
   ack=n[:m.start(1)].strip(' ,.;y');tail=m.group(1).strip();focus=self.pending['id']
   if re.match(r'^(?:descarta|cancela)',ack):first=super().handle('descarta el cambio')
   else:first=self.confirm()
   if first['kind'] not in ('simulated','discarded'):return first
   follow=FOLLOW.fullmatch(tail)
   if follow:tail=f'Cambia #{focus} {follow.group(2)} a partir de {follow.group(1)}'
   elif re.match(r'^(?:a las? |sobre las? |sin hora)',tail):tail=f'Cambia #{focus} {tail}'
   second=self._handle11(tail,clean(tail))
   return self.out('compound','He resuelto la primera instrucción. La segunda tiene su propio estado y requiere su propia confirmación si propone un cambio.',steps=[first,second],**({'proposal':second['proposal']} if 'proposal' in second else {}))
  # If an explicit catalog edit has multiple clauses, only combine unambiguous future changes
  # to the same ID; otherwise preserve the previous proposal and ask for clarification.
  parts=SECOND.split(n)
  if len(parts)>1 and re.match(CHANGE,parts[0]) and (self.find(parts[0]) or re.search(r'#[a-z][\w-]*',parts[0])):
   return self.multi_catalog(parts)
  return super().handle(text)
 def multi_catalog(self,parts):
  self.pending=None;self.wait=None;self.route='catalog'
  if len(parts)!=2:return self.out('clarify','Indica como máximo dos cambios inequívocos cada vez.')
  q=self.find(parts[0]);
  if len(q)!=1:return self.out('clarify','No he encontrado una única tarea para los cambios.',choices=self.choices(q))
  id=q[0]['id'];other=self.find(parts[1]);
  if not other and not re.match(r'^(?:cambial[oa]|cambiale|ponle|ponlo|ponla|quitale|quitalo|quitala|anadele|agregale|muevelo|muevela|pasalo|pasala)\s+(?:a las?|la hora|todos los|todas las semanas|el (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)|los (?:lunes|martes|miercoles|jueves|viernes|sabados|domingos))\b',parts[1]):return self.out('clarify','Indica el mismo ID en la segunda instrucción.')
  if other and any(x['id']!=id for x in other):return self.out('clarify','Son tareas distintas. Propón cada cambio por separado.')
  if any(re.search(r'\b(?:solo|esta semana|esta vez|una ocurrencia|quiz[aá]|igual|no se si|o bien)\b',p) for p in parts):return self.out('clarify','Los cambios puntuales o dudosos deben proponerse por separado.')
  # Require explicit future scope on recurring tasks; do not infer it from a bare conjunction.
  if q[0].get('frequency','once')!='once' and not all(re.search(r'\b(?:todos los|todas las semanas|cada|de la rutina|para siempre|semanalmente|a partir de(?:l)?)\b',p) for p in parts):return self.out('clarify_scope','¿Qué alcance tiene cada cambio? Indica todas las semanas o una fecha concreta en cada instrucción.')
  temp=Assistant11(self.base,self.today.isoformat(),lambda _: {}) ;temp.journal=deepcopy(self.journal)
  events=[]
  for p in parts:
   # Inherit the unique target only for an explicitly pronominal or attribute-only second edit.
   r=temp.propose(id,p,'future')
   if r['kind']!='proposal':return self.out('clarify','No puedo combinar ambos cambios sin perder información. No he cambiado nada.',detail=r['message'])
   e=temp.confirm()['event'];events.append(e)
  if events[0]['effective']!=events[1]['effective'] or set(events[0]['patch'])&set(events[1]['patch']):return self.out('clarify','Los cambios tienen fechas de efecto distintas o afectan al mismo atributo. Confírmalos por separado.')
  patch={**events[0]['patch'],**events[1]['patch']};self.route='catalog';self.focus=id;self.wait=None
  self.pending={'id':id,'scope':'future','effective':events[0]['effective'],'patch':patch,'before':deepcopy(q[0]),'base':deepcopy(self.base),'journal':deepcopy(self.journal)}
  return self.out('proposal','Propuesta conjunta de dos atributos. No se ha escrito nada.',proposal={k:v for k,v in self.pending.items() if k not in ('base','journal')})
