"""Checkpoint 13: conservative indirect acknowledgements + neural clarification.
The classifier never commits/discards by itself; only explicit scoped grammar does.
"""
import re
from assistant12 import Assistant12, ACK12
from assistant10 import clean, CONFIRM, DISCARD
from dialogue8 import RISK
from intent13 import model
# Entire short utterance; no target, extra instruction, or conditional clause allowed.
FILL=r'(?:(?:vale|venga|bueno|bah|pues|mira|bro|al final|mejor|oye|anda|entonces)[, ]+)*'
ACCEPT=re.compile(FILL+r'(?:lo dejamos asi|dejemoslo asi|dejalo asi como (?:lo )?has propuesto|me quedo con (?:la nueva propuesta|el nuevo horario|el nuevo ajuste)|doy (?:mi aprobacion|el visto bueno) (?:a|al) (?:la propuesta|el cambio|la modificacion|el ajuste|cambio|ajuste)|(?:ratifico|autorizo|apruebo|acepto) (?:esa|ese|la|el) (?:propuesta|cambio|ajuste|modificacion)|(?:haz|aplica|ejecuta) (?:esa|ese|la|el) (?:propuesta|cambio|ajuste|modificacion)|adelante con (?:esa|ese|la|el) (?:propuesta|cambio|ajuste|modificacion))(?:[, ]+(?:por favor|gracias))?')
REJECT=re.compile(FILL+r'(?:(?:conserva|manten|respeta|deja) (?:lo que tenia antes|los datos originales|el horario anterior|la version anterior|la tarea como estaba|todo como estaba)|(?:prefiero|quiero) (?:mantener|conservar|recuperar) (?:lo que tenia antes|el horario anterior|la version anterior|la tarea original|la configuracion inicial)|(?:dejalo|dejala) (?:tal y como estaba|como estaba antes|como estaba al principio)|(?:no quiero|rechazo|no acepto|no hagas|no apliques|descarta|anula|olvida) (?:esa|ese|la|el) (?:propuesta|cambio|ajuste|modificacion)|(?:me quedo con|quiero) (?:lo de antes|la version de antes|el horario anterior|la version anterior))(?:[, ]+(?:por favor|gracias))?')
QUESTION=re.compile(r'[¿?]|^(?:que|como|cuando|cual|por que|puedes decir|me puedes decir)\b')
CONDITIONAL=re.compile(r'\b(?:si|pero|aunque|todavia|aun|quizas?|igual|depende|hasta que|cuando|en principio|por ahora|tal vez|no se|no estoy seguro)\b')
NEW_ACTION=re.compile(r'\b(?:tengo que|debo|necesito (?:hacer|comprar|llamar)|apunta|anota|anade|agrega|cambia|modifica|mueve|pasa|quita|reprograma|elimina|borra|a las?|sobre las?|manana|jueves|lunes|martes|miercoles|viernes|sabado|domingo|fecha|duracion|primera|segunda|tercera|otra tarea|otra propuesta)\b|#|\d|[;]')

class Assistant13(Assistant12):
 def _handle11(self,text,n):
  # Existing explicit rules and all normal catalog/dictation processing stay intact.
  if re.search(RISK,n):return super()._handle11(text,n)
  pool=self.dialogue.active({'draft'}) if self.route=='draft' else []
  context=bool(self.pending and self.route=='catalog' or pool)
  if not context or self.wait or self.dialogue.waiting or len(n.split())>20 or QUESTION.search(text) or QUESTION.search(n):return super()._handle11(text,n)
  if ACCEPT.fullmatch(n):
   # Delegate to established explicit path; ambiguity still needs clarification.
   return super()._handle11(text,'eso me vale')
  if REJECT.fullmatch(n):
   if self.route=='catalog':self.pending=None;self.wait=None;return self.out('discarded','He descartado la modificación pendiente; la tarea original se conserva.')
   if len(pool)!=1:return self.out('clarify','Indica qué propuesta quieres retirar. No he cambiado nada.')
   self.dialogue.turn+=1;self.dialogue.turns[self.dialogue.turn]=text
   return self.dialogue.apply('cancel',[pool[0]['id']])
  # Do not intercept explicit commands or prior supported acknowledgement forms.
  if n in CONFIRM or n in DISCARD or ACK12.match(n) or NEW_ACTION.search(n) or re.match(r'^(?:no (?:quiero que |me |lo |la |le )?(?:cambies|modifiques|confirmes|borres|canceles|elimines|toques)|(?:al final|bah|bueno|mejor|mira)[, ]+no (?:me convence|lo quiero|me vale|hagas|apliques)|no me convence|no lo quiero|no me vale|no hagas|no apliques|por mi esta bien|si,? adelante|deshaz|deshacer|anula el ultimo cambio)\b',n):return super()._handle11(text,n)
  if n in {'vale','ok','perfecto','gracias','de acuerdo','si','bien'}:return super()._handle11(text,n)
  label,score,_=model().predict(text)
  if label=='defer' and score>=.90:
   return self.out('clarify','Entiendo que aún no has decidido. Mantengo la propuesta pendiente y no aplico cambios.',intent_hint=label)
  if label in ('accept','reject') and score>=.80:
   if CONDITIONAL.search(n):return self.out('clarify','La respuesta parece condicionada. ¿Quieres confirmar, descartar o dejar pendiente la propuesta?',intent_hint='defer')
   return self.out('clarify', '¿Quieres confirmar la propuesta?' if label=='accept' else '¿Quieres descartar la propuesta y mantener lo anterior?',intent_hint=label)
  return super()._handle11(text,n)
