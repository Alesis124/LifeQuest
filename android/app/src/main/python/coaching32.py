"""Read-only contextual questions, bounded grammatical paraphrases and grounded ordering."""
import re
from coaching31 import answer as previous, recap, context_rows, clean_line, intent
from coaching29 import priority_message, condition
from conversation28 import clock
from conversation26 import title, detail
from text_features import norm

LEAD=r'(?:(?:vale|bueno|entonces|oye|mira|pues|y|a ver)[, ]+)*'
POLITE=r'(?:(?:me puedes|podrias|puedes|me podrias|me puedes ayudar a)\s+)?'
# Complete utterances only. Never strip arbitrary text following a question.
RULES={
 'recap':r'(?:me (?:haces|das|puedes hacer|podrias hacer) un resumen(?: de (?:lo que (?:hemos hablado|te conte|te dije|te he contado|llevamos)|todo|la charla|las tareas))?|(?:me )?recuerdas lo que (?:te dije|te conte|te he dicho|hablamos)(?: antes)?|(?:me )?recuerdas (?:las tareas|lo pendiente)|que (?:hemos hablado|llevamos hasta ahora)|(?:puedes |podrias )?resumir(?:me)? (?:lo que (?:te conte|te dije|hemos hablado)|todo|las tareas))',
 'pending':r'(?:que (?:tengo|tenemos) (?:pendiente de decidir|por concretar|sin confirmar|por decidir)|que (?:me |nos )?(?:queda|falta) (?:por concretar|por confirmar)|cuales (?:son las dudas|quedan por decidir)|(?:decirme|decir) que (?:tengo|tenemos) (?:pendiente de decidir|por concretar|sin confirmar))',
 'advice':r'(?:que me (?:recomiendas|aconsejas|sugieres) (?:priorizar|hacer antes|hacer ahora|hacer en primer lugar)|(?:cual|que) (?:tarea|actividad) (?:iria|va|harias|haria) primero|que (?:haria|harias|deberia hacer) antes|por cual (?:tarea|actividad) (?:empiezo|empezarias)|cual (?:seria|es) (?:la primera tarea|el siguiente paso)|que hago para empezar|por donde tiro)',
 'plan':r'(?:pon(?:me)? (?:las tareas|todo|eso) en orden|ordena(?:me)? (?:las tareas|todo|eso)(?: por (?:hora|horas|fecha|fechas))?|como (?:ordenarias|organizarias) (?:las tareas|el dia|mi dia|todo|la rutina)|haz(?:me)? un horario(?: con (?:todo|eso|las tareas))?)',
 'context':r'(?:que (?:te conte|te dije|recuerdas) (?:sobre|de) (?:mis horarios|mis preferencias|mi horario|mis habitos)|cual es mi hora habitual de (?:levant(?:arme|ar)|despert(?:arme|ar)|desayunar|acostarme))',
 'conditions':r'(?:que (?:tiene que pasar|debe pasar) (?:para empezar|antes de empezar|para confirmar)|que (?:cosas|condiciones) (?:hay que aclarar|faltan por aclarar)|(?:de )?que depende (?:todo|lo pendiente)|cuales son las condiciones)',
 'firm':r'(?:cuales son (?:las|mis) (?:tareas|actividades) (?:claras|firmes|seguras)|que (?:tareas|actividades) (?:tengo|tenemos) seguras|que sabemos seguro)',
}

def query(text):
 n=re.sub(r'\s+',' ',norm(text).strip(' ¿?¡!.'))
 # Limited lexical repairs restricted to a question grammar, not task text.
 n=re.sub(r'\b(?:q|k)\b','que',n);n=re.sub(r'\b(?:recomiedas|recomeindas)\b','recomiendas',n)
 for kind,rule in RULES.items():
  if re.fullmatch(LEAD+POLITE+rule+r'(?:[, ]+por favor)?',n):return kind
 return None

def advice(a,rows):
 # Respect explicit dates first. If none are available, order only within an
 # explicitly undated set with unambiguous times, without inventing a day.
 # Some isolated dialogue fixtures/legacy snapshots omit the optional change log.
 # In that case do not attempt date resolution; treat dates as unresolved.
 resolved={} if any('changes' not in r for r in a.dialogue.items.values()) else {r['id']:r['resolved_date'] for r in a.resolved_dates()}
 eligible=[]
 for r in rows:
  f=r.get('fields',{});d=detail(r)
  if r.get('status') not in ('draft','confirmed') or f.get('date') or f.get('days') or f.get('repeat') or any(d.get(k) for k in ('condition','suggested_time','schedule_unresolved','alternatives','relative_to')):continue
  ts=f.get('time',[]);t=clock(ts[0]) if len(ts)==1 else None
  if t is not None:eligible.append((t,r))
 if len(eligible)>=2 and not any(resolved.values()) and not any(r.get('fields',{}).get('date') or r.get('fields',{}).get('days') or r.get('fields',{}).get('repeat') for r in rows if r.get('status') in ('draft','confirmed')):
  eligible.sort(key=lambda x:x[0]);r=eligible[0][1]
  return 'Si las actividades son para el mismo día, empezaría por '+title(r).lower()+' a las '+r['fields']['time'][0]+'. No tengo una fecha ni una prioridad confirmadas.'
 return previous(a,'¿Por dónde empiezo?')

def answer(a,text):
 k=query(text);old=intent(text);rows=a.dialogue.active()
 if k=='recap':return recap(rows)
 if k=='context':
  n=norm(text);rs=context_rows(rows)
  if 'hora habitual' in n:
   stems=('levant','despert') if 'levant' in n or 'despert' in n else ('desayun',) if 'desayun' in n else ('acost',)
   rs=[r for r in rs if any(s in norm(r['title']) for s in stems) and r.get('fields',{}).get('time') and not r['fields'].get('date')]
  return recap(rs,True)
 if k=='pending':return previous(a,'¿Qué me falta por decidir?')
 if k=='conditions':return previous(a,'¿Qué condiciones faltan?')
 if k=='firm':return previous(a,'¿Qué tengo claro?')
 if k=='plan':return previous(a,'Ordénamelo por horas')
 if k=='advice' or old=='small':return advice(a,rows)
 return previous(a,text)
