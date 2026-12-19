"""Conservative dialogue safety: questions/reported speech/conditional selection.
Returns only a clarification reason, not a task, date, or action.
"""
import re
from text_features import norm

VERBS=r'(?:confirma(?:lo|la)?|cancela(?:lo|la)?|borra(?:lo|la)?|descarta(?:lo|la)?|cambia(?:lo|la)?|modifica(?:lo|la)?|mueve(?:lo|la)?|recupera(?:lo|la)?|elimina(?:lo|la)?|acepta(?:lo|la)?|valida(?:lo|la)?|pon(?:lo|la|le)?|reprograma(?:lo|la)?)'
FILL=r'(?:(?:vale|bueno|oye|mira|pues|perdon|espera|por favor|entonces|a ver)\b[, ]+)*'
COND=r'(?:si|solo si|siempre que|siempre y cuando|cuando|en caso de(?: que)?|a condicion de que|a menos que|a no ser que|salvo que|con tal de que|hasta que)'
UNCERTAIN=r'(?:quizas?|igual|tal vez|no se(?: si)?|a lo mejor|puede que|no tengo claro|no estoy seguro|depende)'
REPORT=re.compile(r'\b(?:me (?:han |ha )?dicho|me (?:han |ha )?pedido|dijo|escribio|ha escrito|pone|por ejemplo|un ejemplo|supongamos que|imagina que|si alguien dice|si yo dijera)\b')
QUESTION=re.compile(FILL+r'(?:que (?:pasaria|pasara|pasa|significa|ocurre|ocurriria|hace)|como (?:funciona|se haria|se hace|seria)|por que|para que|cual es el efecto|me (?:puedes|podrias) explicar|explicame|dime que pasaria)\b')
NEG=re.compile(FILL+r'no\s+(?:(?:quiero que|me|lo|la|le|las|los)\s+){0,3}(?:cambies|modifiques|muevas|confirmes|borres|canceles|elimines|toques|recuperes|restaures|aceptes|apruebes|valides|descartes|quites|reprogrames|corrijas)\b')

def reason(text,waiting=False):
 n=norm(text).strip(' ¿?¡!.');head=re.sub('^'+FILL,'',n)
 # Reported commands and explanatory questions aren't consent to change anything.
 if QUESTION.match(n) and (re.search(VERBS,n) or re.search(r'#\w+',n)):
  return 'question'
 if REPORT.search(head[:100]) and re.search(r'\b'+VERBS+r'\b',head) and (re.search(r'#\w+',head) or re.search(r'[«»"“”]',text)):
  # An explicit imperative at the beginning still has priority over a later report.
  if not re.match(VERBS+r'\b',head):return 'reported'
 # Preserve the distinction between an affirmative "sí, confirma" and an if-clause.
 # A condition with content before an imperative is conditional even without punctuation.
 m=re.match(r'^'+COND+r'\s+(.+?)\b('+VERBS+r')\b',head)
 if m and m[1].strip(' ,;') and len(m[1].split())<=28:return 'condition'
 command=re.match(r'^(?:(?:si|no)\s*,\s*)?(?:(?:puedes|podrias|me puedes|me podrias|quiero que)\s+)?'+VERBS+r'\b',head)
 if command and re.search(r'\b'+COND+r'\b',head[command.end():]):return 'condition'
 if waiting and re.match(r'^'+UNCERTAIN+r'\b',head) and re.search(r'#\w+|\b(?:primera|primero|segunda|segundo|tercera|tercero|ultima|ultimo|guardada|borrador)\b',head):return 'uncertain_selection'
 if NEG.match(n) and not re.search(r'\bpero\s+(?:cambia|modifica|mueve|pon)\b',head):return 'negative'
 return None

MESSAGES={
 'question':'Eso parece una pregunta sobre la operación, no una orden. No he cambiado nada. Si quieres, indica el cambio exacto que deseas proponer.',
 'reported':'Entiendo que estás citando una instrucción. No la ejecutaré como si fuera tuya. ¿Quieres realizar algún cambio concreto?',
 'condition':'La instrucción depende de una condición. No he cambiado nada. Indica qué quieres hacer cuando se cumpla.',
 'uncertain_selection':'Todavía no está claro qué tarea eliges. Mantengo la propuesta pendiente sin cambiar nada.',
 'negative':'De acuerdo, no realizaré esa operación. El borrador y las tareas se mantienen sin cambios.',
}
