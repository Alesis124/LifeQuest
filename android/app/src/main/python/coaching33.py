"""Bounded read-only support for explicit first-person feelings, not a diagnosis."""
import re
from text_features import norm
from coaching31 import intent
from reasoning33 import explain
LEAD=r'(?:(?:vale|bueno|oye|mira|pues|a ver)[, ]+)*'
FEELINGS={
 'overload':r'(?:estoy|me siento) (?:muy |bastante |un poco )?(?:saturad[oa]|desbordad[oa]|agobiad[oa]|abrumad[oa])',
 'tired':r'(?:estoy|me siento) (?:muy |bastante |un poco )?(?:cansad[oa]|agotad[oa]|sin energia)|no tengo (?:nada de )?energia',
 'low':r'(?:estoy|me siento) (?:muy |bastante |un poco )?(?:triste|desanimad[oa]|desmotivad[oa])|no tengo (?:nada de )?ganas de (?:hacer nada|planificar)',
 'uncertain':r'no se por donde (?:empezar|tirar)|no se que hacer',
 'positive':r'(?:estoy|me siento) (?:muy |bastante )?(?:content[oa]|animad[oa]|motivad[oa])',
}
TAIL=r'(?:[, ]+(?:y |pero )?(?:no se por donde empezar|no se que hacer|no quiero planificar(?: nada)?|no tengo ganas de hacer nada))?'
def feeling(text):
 n=re.sub(r'\s+',' ',norm(text).strip(' ¿?¡!.'))
 for k,p in FEELINGS.items():
  if re.fullmatch(LEAD+r'(?:'+p+r')'+TAIL,n):return k
 return None
def answer(a,text):
 if intent(text)=='overlap':return explain(a,a.dialogue.active())
 k=feeling(text)
 if k is None:
  from coaching32 import answer as previous
  return previous(a,text)
 rows=a.dialogue.active();active=any(r.get('status') in ('draft','confirmed','pending') for r in rows)
 if k=='overload':intro='Entiendo que ahora mismo tienes muchas cosas en la cabeza. No hace falta resolverlas todas de golpe.'
 elif k=='tired':intro='Si hoy tienes poca energía, podemos ajustar lo que habíamos pensado sin convertirlo en otra obligación.'
 elif k=='low':intro='Siento que hoy te encuentres así. No hace falta forzar una planificación si no te apetece.'
 elif k=='positive':intro='Me alegra que tengas ganas de avanzar. Podemos aprovecharlo sin llenar el día de obligaciones.'
 else:intro='Podemos empezar por aclarar qué es lo importante y qué puede esperar.'
 if active:return intro+' ¿Prefieres que revisemos lo que tienes pendiente para elegir un paso manejable, o dejamos el plan como está?'
 return intro+' ¿Quieres contarme qué tienes entre manos o prefieres dejar las tareas para otro momento?'
