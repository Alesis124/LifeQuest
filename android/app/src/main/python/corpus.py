import random
from text_features import tokens
from experiment import ACTS,POS,NEG,MAYBE,NOISE
STATES=['firm','habit','possible','conditional','excluded','done','context','modify','reference']
EXTRA='regar las plantas|sacar al gato al balcón|tomar la medicación|lavar los platos|revisar los apuntes|preparar el almuerzo|cargar los auriculares|ir a natación|limpiar la mesa|recoger la mochila|hacer la compra|llamar a mi prima|cambiar las sábanas|reparar el enchufe|comprar semillas|actualizar el calendario|ordenar la nevera|enviar el documento|contestar los mensajes'.split('|')
CONJ='riego las plantas|saco al gato al balcón|me tomo la medicación|lavo los platos|repaso los apuntes|preparo el almuerzo|cargo los auriculares|me ducho|desayuno|ceno|estiro|me lavo la cara|voy a natación|saco al perro|estudio|cocino|como|hago la compra|entreno|envío el documento|contesto los mensajes|llamo a mi prima'.split('|')
P={'firm':POS+['sin falta voy a {a} {h}','a ver que no se me olvide {a} {h}','{a} {h} eso fijo','lo otro es {a} {h}','tendré que {a} {h}','{h} tengo que {a}'], 'habit':['normalmente {a} {h}','{h} {a}','por lo general {a} {h}','en mi rutina {a} {h}','{a} {h} todos los días','cada día {a} {h}'], 'possible':MAYBE+['tenía pensado {a} {h} pero no está confirmado','podría {a} {h} no lo des por hecho'], 'conditional':['si me da tiempo podría {a} {h}','necesito {a} cuando me llegue el aviso','si no llueve igual voy a {a} {h}','tengo que {a} si me confirman los datos','{a} {h} depende de que me contesten'], 'excluded':NEG+['{a} no me lo metas','lo de {a} al final no lo pongas'], 'done':['hoy ya terminé de {a}','ya hice lo de {a} {h}','lo de {a} ya está hecho','acabo de {a} {h} no lo apuntes','ayer terminé de {a}'], 'context':['suelo {a} {h} te lo cuento como contexto','me gusta {a} cuando puedo','de pequeño solía {a}','me cuesta mucho {a}','te cuento que {a} {h} pero no lo apuntes'], 'modify':['lo de {a} cámbialo a {h}','mueve {a} {h}','en vez de hoy deja {a} {h}','rectifica la hora de {a} {h}','pasa {a} {h}','lo que dije de {a} mejor {h}'], 'reference':['{a} {h} otra vez','{a} {h}','{a} {h} todos los días']}
P['excluded']=[s for s in P['excluded'] if not s.startswith(('Ya hice','Ya terminé'))]
P['possible']=[s for s in P['possible'] if not s.startswith(('Si me','Si sobra','Cuando sepa'))]
REF=['eso mismo','lo vuelvo a hacer','una tercera vez','repite eso','también lo hago','lo mismo']
PERSON=['me levanto','me despierto','suelo desayunar','me acuesto','me he despertado','normalmente desayuno']
DAYS='lunes martes miércoles jueves viernes sábado domingo'.split()
def sample(r,acts):
 parts=[]; spans=[]; boundaries=[]; cursor=0
 def add(s,tag=None,a=None):
  nonlocal cursor
  if parts:
   sep=r.choice(['. ', ', ', ' y luego ', ' vale ', ' ', ' entonces ', '; ', ' y bueno ']);parts.append(sep);cursor+=len(sep)
  boundaries.append(cursor)
  if a:
   i=s.index(a);spans.append((cursor+i,cursor+i+len(a),tag))
  parts.append(s);cursor+=len(s)
 def hour():
  h=f'{r.randrange(7,23):02d}:{r.choice(["00","15","30","45"])}'; h2=f'{r.randrange(7,23):02d}:30'; d,e=r.sample(DAYS,2)
  return r.choice(['a las '+h,'mañana a las '+h,'por la tarde','cada día','los '+d+' y '+e,'durante diez minutos','el '+d,'a primera hora','', 'sobre las siete y media','todos los días','pasado mañana','desde las '+h+' hasta las '+h2,'por la noche','a mediodía','todas las mañanas','a las '+h+' todos los días','durante cinco minutos','durante un par de horas','a las '+h+', bueno no, mejor a las '+h2,'a las '+h+' pero hoy ya lo hice déjalo para el '+d])
 for _ in range(r.randint(1,7)):
  if r.random()<.45:add(r.choice(NOISE))
  if r.random()<.13:
   a=r.choice(PERSON);add(r.choice(['yo '+a+' '+hour(),a+' '+hour()+' pero es solo contexto']),'context',a);continue
  k=r.choices(STATES,[35,11,15,8,15,5,7,3,1])[0];a=r.choice(REF if k=='reference' else CONJ if k=='habit' else acts);s=r.choice(P[k]).format(a=a,h=hour()).strip();add(s,k,a)
  if k=='firm' and r.random()<.16:
   a2=r.choice(acts);add('y también '+a2+' '+hour(),'firm',a2)
  if r.random()<.12:add(r.choice(NOISE))
 text=''.join(parts);ts=tokens(text);y=[0]*len(ts);b=[0]*len(ts);starts=set(boundaries)
 for i,(_,a,e) in enumerate(ts):
  if a in starts:b[i]=1
 for a,e,k in spans:
  first=True
  for i,(_,s,t) in enumerate(ts):
   if a<=s and t<=e:y[i]=1+2*STATES.index(k)+(not first);first=False
 return text,y,b
