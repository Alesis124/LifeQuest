"""Checkpoint 12: bounded indirect acknowledgements and date anchoring.
No external writes. Unknown or ambiguous acknowledgements must not commit.
"""
import re
from copy import deepcopy
from datetime import timedelta,date
from assistant11 import Assistant11, clean, CHANGE
from assistant10 import parse_date, DAYS
from dialogue8 import RISK
from temporal12 import clock_delta12

ACK12=re.compile(r'^(?:(?:vale|bien|perfecto)\s*,\s*)?(?:(?:la|lo) doy por buen[ao]|(?:la|lo) damos por buen[ao]|(?:esa|ese|eso) (?:me vale|queda aceptad[ao])|doy por buen[ao] (?:el cambio|la propuesta)|(?:acepto|apruebo) (?:el cambio|la propuesta))(?=$|\s*[,.;]|\s+y\s+)')
ACK_TAIL=re.compile(r'^\s*(?:[,.;]\s*(?:y\s+)?|\s+y\s+)(.+)$')
NEW=re.compile(r'^(?:cambia\w*|modifica\w*|mueve\w*|pasa\w*|quita\w*|anade\w*|agrega\w*|pon\w*|reprograma\w*|tengo que|debo|necesito|apunta|anota)\b')

class Assistant12(Assistant11):
 def clock_delta(self,text):return clock_delta12(text)
 def _handle11(self,text,n):
  if self.wait and self.wait.get("kind")=="scope" and re.fullmatch(r"(?:solo )?esta semana",n):
   old=clean(self.wait["text"]);ds=[i+1 for i,d in enumerate(DAYS) if re.search(r"\b"+d+r"\b",old)]
   if len(ds)==1 and ds[0]<self.today.isoweekday():
    return self.out("clarify_date","Ese día de esta semana ya pasó. Indica una fecha futura concreta o cambia el alcance.")
  if self.route=="catalog" and self.pending and re.fullmatch(r"(?:(?:al final|bah|bueno|mejor|mira)[, ]+)*(?:no me convence|no lo quiero|no me vale|no hagas (?:ese|el) cambio|no apliques (?:ese|el) cambio)(?:[,;]\s*(?:mejor\s+)?(?:deja(?:lo|la) como estaba|dejalo estar|no lo cambies))?",n):
   self.pending=None;self.wait=None;return self.out("discarded","He descartado la modificación pendiente; la tarea original se conserva.")
  if re.fullmatch(r"(?:por mi esta bien,?\s+tira para adelante|si,?\s+adelante con (?:eso|el cambio|la propuesta))",n):
   n="eso me vale"
  m=ACK12.match(n)
  if m:
   rest=n[m.end():];tail=None
   if rest:
    t=ACK_TAIL.fullmatch(rest)
    if not t or not NEW.match(t.group(1)):return self.out('clarify','Aclara qué propuesta aceptas y qué quieres hacer después. No he confirmado nada.')
    tail=t.group(1)
   if self.wait or self.dialogue.waiting:return self.out('clarify','Resuelve primero la aclaración pendiente. No he confirmado nada.')
   if self.route=='catalog' and self.pending:
    first=self.confirm()
   elif self.route=='draft' and not self.pending:
    # A bare indirect acknowledgement is not consent for a batch or a tentative habit.
    pool=self.dialogue.active({'draft'})
    if len(pool)!=1:return self.out('clarify','Indica qué propuesta aceptas por su número. No he confirmado nada.',choices=[{'id':x['id'],'title':x['title']} for x in pool])
    self.dialogue.turn+=1;self.dialogue.turns[self.dialogue.turn]=text
    first=self.dialogue.apply('confirm',[pool[0]['id']])
   else:return self.out('clarify','No hay una propuesta inequívoca pendiente de confirmación.')
   if tail and first['kind'] in ('confirm','simulated'):
    second=self._handle11(tail,clean(tail))
    return self.out('compound','Primera propuesta aceptada en la simulación; la segunda se evalúa por separado.',steps=[first,second],**({'proposal':second['proposal']} if 'proposal' in second else {}))
   return first
  return super()._handle11(text,n)
 def propose(self,id,text,scope=None,when=None):
  n=clean(text)
  # “Esta semana” is a bounded calendar week, not the next matching weekday.
  if re.search(r'\besta semana\b',n) and not re.search(r'\b(?:todos los|todas las semanas|cada|a partir de)\b',n):
   ds=[i+1 for i,d in enumerate(DAYS) if re.search(r'\b'+d+r'\b',n)]
   if len(ds)==1:
    target=self.today+timedelta(days=ds[0]-self.today.isoweekday())
    if target<self.today:
     self.pending=None;self.wait=None;return self.out('clarify_date','Ese día de esta semana ya pasó. ¿Te refieres a la próxima semana?')
    if when is not None and when!=target:
     self.pending=None;self.wait=None;return self.out('clarify_date','Las fechas no coinciden. Indica una sola ocurrencia.')
    # Retain superclass scope checks; only pass the explicit bounded date.
    if scope in (None,'occurrence'):when=target
  return super().propose(id,text,scope,when)

 def resolved_dates(self):
  """Read-only export: resolve only explicit simple relative/ISO dates at source turn.
  Never reinterpret a past 'mañana' on session reload. Do not invent dates for habits.
  """
  out=[]
  for x in self.dialogue.items.values():
   vals=x['fields'].get('date',[]);source=x['origin_turn']
   for c in x['changes']:
    if 'date' in c['fields'] or 'date' in c['clear']:source=c['turn']
   anchor=self.turn_days.get(source)
   row={'id':x['id'],'title':x['title'],'status':x['status'],'date_text':deepcopy(vals),'origin_date':anchor,'resolved_date':None,'resolution':'absent' if not vals else 'review'}
   if len(vals)==1 and anchor:
    n=clean(str(vals[0]));n=re.sub(r'^(?:para |el )','',n)
    if n in ('hoy','manana','pasado manana','ayer') or re.fullmatch(r'\d{4}-\d{2}-\d{2}',n):
     d=parse_date(n,date.fromisoformat(anchor))
     if d:row.update(resolved_date=d.isoformat(),resolution='past' if d<self.today else 'resolved')
   out.append(row)
  return out
