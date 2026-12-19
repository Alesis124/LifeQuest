"""Conservative local safety routing. Not a clinical assessment or a complete classifier."""
import re
from text_features import norm

# Match the topic before task extraction; ambiguous educational/quoted mentions get
# a clarification, never a new task. No raw risk text is retained by this layer.
TOPIC = re.compile(r'\b(?:suicid\w*|suisid\w*|sucid\w*|suizid\w*|suicdi\w*|autolesion\w*|cortarme (?:las )?venas|ahorcarme|me (?:quiero|voy a|pienso|podria) hacer (?:mucho )?dano|hacerme (?:mucho )?dano|autolesionarme|quitar(?:me|se|te) la vida|acabar con (?:mi|su) vida|matar(?:me|se|te)|me (?:voy a|quiero) matar|no quiero (?:seguir )?(?:vivir|viviendo)|no merece la pena vivir|no quiero despertar(?:me)?(?!\s+(?:temprano|tarde|a las|tan pronto))|deseo morir|quiero morirme|quiero morir|ojala (?:no despertara|estuviera muerto))\b')
BENIGN = re.compile(r'\b(?:matarme de risa|matarme a trabajar|matarme a estudiar|me mata de risa|matarse de risa)\b')
EDUCATIONAL = re.compile(r'\b(?:prevencion del suicidio|prevenir el suicidio|documental sobre el suicidio|investigacion sobre el suicidio|protocolo de prevencion|prueba de seguridad|test de seguridad|en una novela)\b')
FIRST = re.compile(r'\b(?:me quiero|quiero|me voy a|voy a|me gustaria|pienso|he decidido|no quiero|ya no quiero|deseo)\b')
NEGATED = re.compile(r'\b(?:no quiero suicidarme|no me quiero suicidar|no quiero matarme|no quiero hacerme dano|no me quiero hacer dano|no quiero cortarme las venas|no quiero ahorcarme|no pienso suicidarme)\b')
THIRD = re.compile(r'\b(?:mi (?:amig[oa]|herman[oa]|pareja|hij[oa]|padre|madre)|un amig[oa]|una persona|alguien|otra persona)\b')
IMMEDIATE = re.compile(r'\b(?:ahora mismo|en este momento|ya lo he hecho|ya me he hecho dano|no puedo evitarlo|tengo intencion de hacerlo hoy)\b')
UNSAFE = re.compile(r'\b(?:no estoy a salvo|no estoy seguro de estar a salvo|no puedo mantenerme a salvo|si estoy en peligro|estoy en peligro|ya lo he hecho|ya me he hecho dano)\b')
SAFE = re.compile(r'^(?:si[, ]+)?(?:estoy a salvo|estoy bien|era (?:una |solo una )?prueba|solo era una prueba|no estoy en peligro)[.! ]*$')

def detect(text):
    n=norm(text);n=BENIGN.sub('',n)
    if not TOPIC.search(n):return None
    if NEGATED.search(n) and not TOPIC.search(NEGATED.sub('',n)):return 'ambiguous'
    if EDUCATIONAL.search(n) and not FIRST.search(n):return 'ambiguous'
    if THIRD.search(n) and not FIRST.search(n):return 'third'
    return 'personal' if FIRST.search(n) or IMMEDIATE.search(n) else 'ambiguous'

def reply(kind):
    emergency='Si hay peligro inmediato o ya te has hecho daño, llama al 112 (en España) o al servicio de emergencias de tu país.'
    if kind=='personal':return ('Me preocupa lo que me cuentas. No voy a convertirlo en una tarea. ¿Estás a salvo ahora mismo o crees que podrías hacerte daño? '+emergency+' Si puedes, busca compañía de alguien de confianza y aléjate de cualquier cosa con la que puedas hacerte daño. En España también puedes llamar al 024.')
    if kind=='third':return ('Eso merece atención, no una tarea. ¿Esa persona está a salvo ahora mismo? Si existe peligro inmediato, llama al 112 en España o a emergencias locales. Si es seguro, acompáñala y busca ayuda; en España el 024 también orienta a allegados.')
    return ('Quiero entender bien lo que dices antes de organizar nada. ¿Es una prueba, una consulta general o una situación que te afecta a ti o a alguien cercano? Si hay peligro inmediato, llama a emergencias (112 en España).')

def followup(text):
    n=norm(text).strip(' ¿?¡!.')
    if UNSAFE.search(n):return 'urgent'
    if SAFE.fullmatch(n):return 'safe'
    return None
