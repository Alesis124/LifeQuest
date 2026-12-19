"""More varied training-only synthetic language; not the historical benchmark generator."""
import random,re
from corpus import P,STATES,REF,PERSON,CONJ,DAYS,EXTRA,ACTS,NOISE
from text_features import tokens
VERBS='revisar comprobar preparar arreglar guardar abrir cerrar limpiar comprar enviar recoger llevar buscar ordenar imprimir instalar configurar reparar estudiar entregar leer redactar actualizar doblar cambiar lavar organizar archivar comprobar desmontar montar repasar consultar recoger registrar rellenar renovar descargar subir recortar reservar escanear firmar probar sustituir'.split()
OBJECTS='el material de dibujo|la carpeta del taller|los documentos de mi tío|las herramientas del garaje|el cuaderno de química|los resultados de la encuesta|la agenda de la familia|el fichero de configuración|la lista de asistentes|el recibo del teléfono|la ropa del peque|los cables de la mesa|la caja de cartón|los vasos del comedor|el filtro de la aspiradora|el parte de asistencia|la solicitud de beca|el boceto de la portada|las fotografías del viaje|el manual de usuario|la plantilla de contabilidad|las botellas vacías|el calendario de clases|la hoja de cálculo|el programa del curso|los paquetes del almacén|la maqueta de madera|el listado de contactos|los permisos de la aplicación|el registro de clientes|los apuntes de matemáticas|la lista del supermercado|los pendientes de la semana|las fichas de los alumnos'.split('|')
NOISE2=NOISE+['te digo lo que se me viene a la cabeza pero no todo va a la agenda','eso es cosa mía no quiero que decidas por mí','la verdad es que me cuesta un montón y no sé por qué','hoy he dormido fatal y el día se me está haciendo largo','no quiero que me cambies nada de lo anterior','no hay nada decidido del resto','eso me da igual a mí','si te cuento esto es porque estoy intentando aclararme','me da cosa porque no he hablado con nadie','no me queda claro qué es lo que está pendiente','y lo de siempre que luego me pongo a darle vueltas','que no sé ni qué parte me corresponde','eso no es nada urgente ni es una obligación','a ver si al final todo sale bien','de momento no hay nada cerrado','no lo tomes como una instrucción','tengo la cabeza llena de historias','y bueno que tampoco es para tanto','es un rollo enorme pero qué le vamos a hacer','en principio según cómo avance la cosa ya veremos','me da mucha pereza todo hoy','hay que ver qué tiempo hace','y no quiero llenar la lista de cosas que no he pedido','me queda un poco de pan y con eso tiro','al final cada uno hace lo que quiere','no sé qué decirte la verdad','antes de que salga el sol casi','no me pongas nada de eso','la idea no era decirte que hicieras todo esto','como te decía no sé ni cómo empezar','igual me quedo en casa y ya está','ahora que caigo espera que me aclare']
P2={k:list(v) for k,v in P.items()}
P2['firm']+=['{h} debo {a}','tengo pendiente {a} {h} y eso no lo quiero olvidar','acuérdate de {a} {h}','{h} tengo pensado {a} y eso sí lo voy a hacer','lo que necesito apuntar es {a} {h}','también me toca {a} {h}','para que no se me pase {a} {h}','quiero dejar anotado {a} {h}','me hace falta {a} {h}','es importante {a} {h}','{h} habrá que {a}','{h} apúntame {a}','{a} {h} y que no se me olvide','a ver esto sí ponlo {a} {h}']
P2['possible']+=['tengo que ver si puedo {a} {h} pero no decidas todavía','en principio iba a {a} {h} pero ni está confirmado ni nada','si merece la pena igual me pongo a {a} {h}','se me ha pasado por la cabeza {a} {h} aunque igual lo dejo para otro día','tengo que {a} {h} pero no tengo nada claro cuándo ni si me pondré','tal vez {a} {h} no lo apuntes de momento','me ronda lo de {a} {h} pero no sé si al final me dará tiempo','igual {a} {h} o igual no depende','lo de {a} {h} todavía está en el aire','no tengo decidido si {a} {h} o dejarlo','me da por pensar en {a} {h} pero no lo programes','podría ser buena idea {a} {h} pero ya veré','tenía en mente {a} {h} aunque no quiero que lo des por seguro','a ver si tengo que {a} {h} pero no sé si iré','tengo que {a} {h} pero de momento es más una idea que una tarea']
P2['excluded']+=['no me metas en la agenda {a} {h}','lo que no necesito que me pongas es {a} {h}','eso de {a} {h} no es faena ni nada','no apuntes lo de {a} {h}','tampoco necesito que me recuerdes {a} {h}','{a} {h} eso solo lo haría por ocio','no quiero recordatorios para {a} {h}','si te digo {a} {h} no lo tomes como tarea','{a} {h} eso no es obligatorio','lo de {a} ya no hace falta','no hace falta añadir {a} {h}']
P2['context']+=['te lo digo solo como información suelo {a} {h}','para que lo tengas en cuenta normalmente suelo {a} {h}','tengo la costumbre de {a} {h} pero no necesito avisos','lo normal para mí es {a} {h} no hace falta anotarlo','a mí me gusta mucho {a} {h}','eso es lo que suelo hacer {a} {h} pero no es una orden']
P2['conditional']+=['en cuanto me manden los archivos tengo que {a} {h}','cuando esté confirmado quiero {a} {h} pero aún no','si consigo terminar lo de antes tengo que {a} {h}','tengo pendiente {a} {h} en cuanto tenga los datos','solo si se dan las condiciones voy a {a} {h}','{a} {h} cuando me llegue la respuesta']
P2['habit']+=['por las mañanas {a} {h}','después de levantarme {a} {h}','por la noche {a} {h}','y después {a} {h}','en general {a} {h} a diario','lo que hago siempre es {a} {h}']
P2['modify']+=['lo de {a} no era para hoy ponlo {h}','cambia lo que te dije de {a} {h}','lo de {a} déjalo {h}','he cambiado de idea con {a} ahora {h}']
# Avoid conflicting frames in former binary training set.
P2['excluded']=[x for x in P2['excluded'] if not x.startswith('Si no es necesario')]
P2['done']+=['lo de {a} ya lo hice hoy','{a} ya está terminado','no repitas lo de {a} que ya lo hice']
P2['reference']+=['{a} también {h}','{a} una vez más {h}','{a} por segunda vez {h}']
def sample2(r,acts,holdout=False):
 parts=[]; spans=[]; boundaries=[]; cursor=0
 def add(s,marks=()):
  nonlocal cursor
  if parts:
   sep=r.choice(['. ', ', ', ' y luego ', ' vale ', ' ', ' entonces ', '; ', ' y bueno ', ' además ', ' eh ', ' y ', ' pues ']);parts.append(sep);cursor+=len(sep)
  boundaries.append(cursor)
  for a,k in marks:
   i=s.index(a);spans.append((cursor+i,cursor+i+len(a),k))
  parts.append(s);cursor+=len(s)
 def hour():
  h=f'{r.randrange(7,23):02d}:{r.choice(["00","15","30","45"])}'; h2=f'{r.randrange(7,23):02d}:30'; d,e=r.sample(DAYS,2)
  return r.choice(['a las '+h,'mañana a las '+h,'por la tarde','cada día','los '+d+' y '+e,'durante diez minutos','el '+d,'a primera hora','', 'sobre las siete y media','todos los días','pasado mañana','desde las '+h+' hasta las '+h2,'por la noche','a mediodía','todas las mañanas','a las '+h+' todos los días','durante cinco minutos','durante un par de horas','a las '+h+', bueno no, mejor a las '+h2,'a las '+h+' pero hoy ya lo hice déjalo para el '+d,'sobre las dos de la tarde','sobre las 2:00 h de la tarde','durante quince minutos','por la mañana','a eso de las '+h,'el '+d+' por la tarde','a diario'])
 def action():
  if not holdout and r.random()<.58:return r.choice(VERBS)+' '+r.choice(OBJECTS)
  return r.choice(acts)
 for _ in range(r.randint(1,9)):
  if r.random()<.56:add(r.choice(NOISE2))
  if r.random()<.13:
   a=r.choice(PERSON);add(r.choice(['yo '+a+' '+hour(),a+' '+hour()+' pero es solo contexto','normalmente '+a+' '+hour()+' pero hoy ha sido diferente'] ),[(a,'context')]);continue
  k=r.choices(STATES,[35,10,19,10,15,4,5,2,1])[0];a=r.choice(REF if k=='reference' else CONJ) if k in ('reference','habit') else action();h=hour();s=r.choice(P2[k]).format(a=a,h=h).strip()
  if r.random()<.18 and k not in ('reference','habit'):
   words=a.split(); ix=r.randrange(1,len(words)) if len(words)>1 else 0
   # realistic in-span disfluencies; annotated as part of the evidence span.
   if ix:
    new=' '.join(words[:ix]+[r.choice(['digamos','eh','bueno','también'])]+words[ix:]);s=s.replace(a,new,1);a=new
  add(s,[(a,k)])
  if k=='firm' and r.random()<.20:
   a2=action();add(r.choice(['y también ','además ','y después ','también quiero ','luego tengo que '])+a2+' '+hour(),[(a2,'firm')])
  if r.random()<.17:add(r.choice(NOISE2))
 text=''.join(parts);ts=tokens(text);y=[0]*len(ts);b=[0]*len(ts);starts=set(boundaries)
 for i,(_,a,e) in enumerate(ts):
  if a in starts:b[i]=1
 for a,e,k in spans:
  first=True
  for i,(_,s,t) in enumerate(ts):
   if a<=s and t<=e:y[i]=1+2*STATES.index(k)+(not first);first=False
 return text,y,b
