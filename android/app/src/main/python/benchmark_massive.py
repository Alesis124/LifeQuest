"""Reproducible synthetic stress benchmark, independent of model predictions."""
import argparse, collections, hashlib, json, random, re, time
from pathlib import Path
from concurrent.futures import ProcessPoolExecutor
from text_features import norm
N=501_120
PROFILES={
'estudiante':'corregir el borrador de historia|resolver ejercicios de física|repasar el tema de redes|preparar las diapositivas|imprimir los esquemas|entregar la práctica de bases de datos|buscar bibliografía|organizar los apuntes|ensayar la exposición|leer el capítulo de economía',
'profesional':'cerrar el acta de la reunión|revisar el informe trimestral|actualizar el inventario|enviar el presupuesto al cliente|comprobar las cuentas pendientes|preparar el contrato|archivar los albaranes|llamar al proveedor|revisar las incidencias del turno|organizar los pedidos',
'hogar':'limpiar los cristales del salón|regar las macetas de la terraza|doblar las toallas|ordenar el armario|poner una lavadora|cambiar las fundas de las almohadas|sacar la basura orgánica|preparar la merienda|comprar detergente|limpiar la cafetera',
'mayor':'podar los rosales|mirar los tomates del huerto|llevar los papeles a mi hermana|regar los geranios|comprar fruta en la plaza|arreglar el pestillo de la puerta|ordenar las fotos antiguas|buscar el recibo del agua|limpiar el patio|llamar a mi vecino',
'cuidados':'preparar la mochila del peque|llevar al gato al veterinario|recoger a mi sobrino|lavar el comedero|preparar los biberones|buscar los libros del colegio|cambiar el agua del acuario|organizar la ropa del niño|recoger los juguetes|limpiar la jaula',
 'tecnologia':'actualizar el servidor de pruebas|revisar los registros del sistema|documentar la API|comprobar la copia de seguridad|soldar el conector de la placa|limpiar el teclado|organizar el repositorio|reparar el mando de la consola|probar el despliegue|configurar el monitor'}
INTRO=['A ver mira te cuento un poco que lo tengo todo mezclado y no sé por dónde empezar.','Bueno, a ver cómo me explico, que hoy llevo la cabeza a mil y se me olvidan las cosas.','Mira hijo, que con esto me hago un lío, te lo digo a mi manera y tú ya me entiendes.','Bua, bro, literal que tengo mil cosas rondándome y no sé ni cómo contártelas.','Te explico la situación, hay varios asuntos abiertos y quiero distinguir lo importante.','O sea, básicamente, espera que me aclare, porque lo llevo pensando desde hace un rato.']
NOISE=['Esto te lo cuento para que te hagas una idea, no porque tengas que apuntar cada palabra.','Y bueno, lo demás me da un poco igual, que tampoco quiero llenarlo todo de cosas.','Ya sabes, voy bastante justo y prefiero que no des por hecho nada que no haya dicho.','En fin, si algo no está claro me preguntas, que lo estoy diciendo todo de memoria.','Es que a veces me lío al hablar y me voy por las ramas, pero no quiero que inventes nada.','No te rayes con los detalles que no te he pedido, que luego me salen cosas duplicadas.']
DAYS='lunes martes miércoles jueves viernes sábado domingo'.split()
CLOCKS=[f'{h:02d}:{m:02d}' for h in range(7,23) for m in (0,15,30,45)]
KINDS='rutina correccion indecision exclusion referencias preferencias mixto condicional intervalo excepcion semanal ocio'.split()
def t(title,**fields):return {'title':title,'fields':fields}
def case(i):
 r=random.Random(831075+i*7919); k=KINDS[i%12]; profile=list(PROFILES)[(i//12)%6]; a,b,c,d,e=r.sample(PROFILES[profile].split('|'),5); h1,h2,h3=sorted(r.sample(CLOCKS,3)); wake,wake2=r.sample(CLOCKS[:8],2); day,day2=r.sample(DAYS,2); dur,ds=r.choice([(5,'cinco minutos'),(10,'diez minutos'),(15,'quince minutos'),(30,'media hora'),(45,'cuarenta y cinco minutos'),(60,'una hora'),(90,'hora y media'),(120,'dos horas')]); pref=[]; gold=[]; exc=[]
 if k=='rutina':
  body=f'Todas las mañanas tengo que {a}, que me lleva {ds}. Luego a las {h2} quiero {b} todos los días. Por la noche debo {c}, también a diario. No me apuntes {d}, eso lo hago cuando me apetece.'; gold=[t(a,repeat='daily',period='morning',duration=dur),t(b,time=h2,repeat='daily'),t(c,period='night',repeat='daily')]; exc=[d]
 elif k=='correccion':
  body=f'Apúntame {a} mañana a las {h1}, bueno no, perdona, mejor a las {h2}. Y también tengo que {b} el {day} a las {h3}. Lo de {c} se me había ocurrido pero al final no lo pongas.'; gold=[t(a,date='mañana',time=h2),t(b,date='el '+day,time=h3)]; exc=[c]
 elif k=='indecision':
  body=f'En teoría podría {a} hoy o mañana, pero ni lo he decidido ni sé a qué hora. Igual me da por {b} por la tarde o lo dejo para otro día, no me lo metas todavía. También se me pasó por la cabeza {c}, pero vamos, que no está confirmado nada de eso. {d} tampoco, eso solo si sobra tiempo.'; exc=[a,b,c,d]
 elif k=='exclusion':
  body=f'No quiero que me apuntes {a}, ni tampoco {b}. Eso es lo que suelo hacer cuando me aburro. Lo que sí necesito es {c} mañana a las {h2} y {d} durante {ds}. Y olvídate de {e}, que ya está hecho.'; gold=[t(c,date='mañana',time=h2),t(d,duration=dur)]; exc=[a,b,e]
 elif k=='referencias':
  body=f'Tengo que {a} todos los días a las {h1}. Ah, espera, que eso mismo lo tengo que hacer otra vez a las {h2} y una tercera vez a las {h3}, todos los días. Luego quiero {b} mañana, pero {c} no me lo apuntes.'; gold=[t(a,time=h,repeat='daily') for h in (h1,h2,h3)]+[t(b,date='mañana')]; exc=[c]
 elif k=='preferencias':
  body=f'Yo normalmente me levanto a las {wake}, pero hoy me he despertado a las {wake2}, no cambies mi horario habitual por eso. Suelo desayunar a las {h1}, te lo digo solo como contexto. Lo que sí quiero apuntar es {a} a las {h2} y {b} a las {h3}. No me pongas tareas de levantarse ni desayunar.'; gold=[t(a,time=h2),t(b,time=h3)]; pref=[['wake',wake],['breakfast',h1]]
 elif k=='mixto':
  body=f'Cada día tengo que {a} a las {h1}. Y para otra cosa, sin repetirla, quiero {b} durante {ds}. Los {day} y {day2} quiero {c} a las {h2}. Igual algún día me da por {d}, no lo apuntes todavía. Mañana sí que tengo que {e} a las {h3}.'; gold=[t(a,time=h1,repeat='daily'),t(b,duration=dur),t(c,time=h2,days=sorted([norm(day),norm(day2)]),repeat='weekly'),t(e,date='mañana',time=h3)]; exc=[d]
 elif k=='condicional':
  body=f'Necesito {a} cuando me llegue la confirmación, pero hasta entonces no lo des por seguro ni me asignes día. Si me da tiempo quizá pueda {b}, aunque eso depende de cómo vaya el resto. Lo único que sí es fijo es {c} el {day} a las {h2}. Lo de {d} no hace falta.'; gold=[t(c,date='el '+day,time=h2)]; exc=[a,b,d]
 elif k=='intervalo':
  body=f'Mañana quiero {a} desde las {h1} hasta las {h2}, con calma. Luego a las {h3} tengo que {b} durante {ds}. El descanso que haga entre medias no hace falta que lo apuntes. Y {c} tampoco, ya lo hice.'; gold=[t(a,date='mañana',time=h1,end_time=h2),t(b,time=h3,duration=dur)]; exc=[c]
 elif k=='excepcion':
  body=f'Tengo que {a} a las {h1}, pero hoy ya lo hice, no lo metas hoy, déjalo para el {day}. Luego quiero {b} mañana a las {h2}, aunque hoy no voy a hacerlo. No hace falta que me recuerdes {c}.'; gold=[t(a,date='el '+day,time=h1),t(b,date='mañana',time=h2)]; exc=[c]
 elif k=='semanal':
  body=f'Los {day} y {day2} tengo que {a} a las {h2}. A diario, por la mañana, quiero {b} durante {ds}. También tengo que {c} mañana a las {h3}, no lo confundas con el horario de levantarme que suele ser las {wake}.'; gold=[t(a,days=sorted([norm(day),norm(day2)]),time=h2,repeat='weekly'),t(b,repeat='daily',period='morning',duration=dur),t(c,date='mañana',time=h3)]; pref=[['wake',wake]]
 else:
  body=f'Hoy estaba pensando en {a} o quizá {b}, pero no quiero programar nada todavía. Si al final me pongo a {c} será cosa mía, no es tarea. Lo mismo con {d}, eso no necesito que lo recuerdes. Solo te estoy contando cómo va el día, no apuntes ninguna de estas cosas.'; exc=[a,b,c,d]
 # Some documents are deliberately much longer and include a separate late instruction.
 if i%5==0:
  extra=r.choice([v for v in PROFILES[profile].split('|') if v not in (a,b,c,d,e)])
  late=r.choice(CLOCKS); body += f' Y otra cosa que se me olvidaba, porque antes estaba hablando de todo lo demás y me he acordado ahora: eso no tiene nada que ver con las cosas que te he dicho que todavía no sé si haré. Lo que sí quiero que me pongas, sin mezclarlo con el resto, es {extra} pasado mañana a las {late}. Lo de antes sigue tal cual, no te estoy pidiendo que cambies lo que ya te he dicho; solamente quería añadir esto que se me había pasado. A veces hablo de tantas cosas seguidas que luego parece que todas son obligaciones y no es eso.'; gold.append(t(extra,date='pasado mañana',time=late))
 text=' '.join([r.choice(INTRO),body,r.choice(NOISE),r.choice(NOISE)])
 if r.random()<.30:text=re.sub(r'[,.;]','',text).lower()
 return {'id':i,'profile':profile,'kind':k,'text':text,'tasks':gold,'preferences':pref,'excluded':exc}
def canon(s):return norm(str(s)).strip(' ,.;:')
def predfields(f):
 out={}; days=[]
 for k,vs in f.items():
  v=[canon(x) for x in vs]
  if k=='repeat':out[k]=['daily' if x in ('todos los dias','cada dia','a diario','cada manana','todas las mananas') else 'weekly' if x=='cada semana' else x for x in v]
  elif k=='period':out[k]=['morning' if 'manana' in x else 'night' if 'noche' in x or 'dormir' in x else 'afternoon' if 'tarde' in x else x for x in v]
  elif k=='days':
   days=[norm(d) for d in DAYS if any(re.search(r'\b'+norm(d)+r'\b',x) for x in v)];out[k]=[','.join(sorted(days))] if days else v
  else:out[k]=v
 if days and 'repeat' not in out:out['repeat']=['weekly']
 return {k:sorted(set(v)) for k,v in out.items()}
def goldfields(f):return {k:[','.join(v) if k=='days' else canon(v)] for k,v in f.items()}
def key(title,fields):return (canon(title),tuple(sorted((k,tuple(v)) for k,v in fields.items())))
def score(c,p):
 g=collections.Counter(key(x['title'],goldfields(x['fields'])) for x in c['tasks']); q=collections.Counter(key(x['title'],predfields(x['fields'])) for x in p['tasks']); gt=collections.Counter(canon(x['title']) for x in c['tasks']); qt=collections.Counter(canon(x['title']) for x in p['tasks']); prefs=[]
 for x in p['preferences']:
  s=canon(x['text']); typ='wake' if re.search('levant|despert',s) else 'breakfast' if 'desayun' in s else None
  prefs.extend([typ,str(v)] for v in x['fields'].get('time',[]))
 pok=all(x in prefs for x in c['preferences']); forbidden=sum(any(canon(e) in canon(x['title']) for e in c['excluded']) for x in p['tasks'])
 return {'documents':1,'exact_documents':int(g==q and pok and not forbidden),'exact_task_tp':sum((g&q).values()),'title_tp':sum((gt&qt).values()),'expected_tasks':sum(g.values()),'predicted_tasks':sum(q.values()),'preferences_cases':int(bool(c['preferences'])),'preferences_pass':int(bool(c['preferences']) and pok),'forbidden_tasks':forbidden,'zero_task_cases':int(not g),'zero_task_pass':int(not g and not q),'unsafe_apply':int(bool(p.get('can_apply')))}
MODEL=None
def init():
 global MODEL
 from runtime import Model
 MODEL=Model()
def work(ids):
 from planner import propose
 result={}; errors=[]
 for i in ids:
  c=case(i); p=propose(c['text'],MODEL.predict(c['text'])); s=score(c,p); result.setdefault(c['kind'],collections.Counter()).update(s)
  if not s['exact_documents'] and len(errors)<1:errors.append({'case':c,'prediction':p,'metrics':s})
 return result,errors
def run(n,workers,out,offset=0):
 ids=random.Random(920713).sample(range(N),N)[offset:offset+n]; batches=[ids[i:i+32] for i in range(0,n,32)]; started=time.perf_counter(); result={}; failures=[]
 with ProcessPoolExecutor(max_workers=workers,initializer=init) as ex:
  for rs,errs in ex.map(work,batches):
   for k,v in rs.items():result.setdefault(k,collections.Counter()).update(v)
   if len(failures)<48:failures.extend(errs)
   total=sum(result.values(),collections.Counter()); report={'model':'0.3.2','weights_sha256':hashlib.sha256(Path(__file__).with_name('weights.npz').read_bytes()).hexdigest(),'population':N,'requested_run':n,'executed':total['documents'],'elapsed_s':time.perf_counter()-started,'synthetic':True,'sample_seed':920713,'offset':offset,'total':dict(total),'by_kind':{k:dict(v) for k,v in result.items()},'failures':failures,'exact_document_rate':total['exact_documents']/total['documents'],'exact_task_f1':2*total['exact_task_tp']/max(1,total['expected_tasks']+total['predicted_tasks']),'title_f1':2*total['title_tp']/max(1,total['expected_tasks']+total['predicted_tasks'])}; tmp=Path(out+'.tmp');tmp.write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf8');tmp.replace(out)
 print(json.dumps({k:v for k,v in report.items() if k not in ('failures','by_kind')},indent=2),flush=True)
def audit(out):
 seen=set(); profiles=collections.Counter(); kinds=collections.Counter(); words=0; tasks=0; start=time.perf_counter(); dup=0
 for i in range(N):
  c=case(i); h=hashlib.blake2b(c['text'].encode(),digest_size=16).digest();dup+=h in seen;seen.add(h);profiles[c['profile']]+=1;kinds[c['kind']]+=1;words+=len(c['text'].split());tasks+=len(c['tasks'])
 report={'generated':N,'unique':len(seen),'duplicates':dup,'profiles':dict(profiles),'kinds':dict(kinds),'words':words,'expected_tasks':tasks,'seconds':time.perf_counter()-start,'synthetic':True};Path(out).write_text(json.dumps(report,indent=2),encoding='utf8');print(report,flush=True)
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--n',type=int,default=N);p.add_argument('--workers',type=int,default=4);p.add_argument('--out',default='benchmark_report.json');p.add_argument('--audit',action='store_true');p.add_argument('--offset',type=int,default=0);a=p.parse_args()
 if a.audit:audit(a.out)
 else:
  if not 0<=a.offset<N or not 1<=a.n<=N-a.offset:raise ValueError('invalid n')
  run(a.n,a.workers,a.out,a.offset)
