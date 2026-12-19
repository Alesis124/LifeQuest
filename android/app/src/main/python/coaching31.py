"""Bounded read-only contextual planning. No writes or inferred authorization."""
import re
from datetime import date
from conversation26 import title, detail, groups, line
from conversation28 import clock, days, conflicts
from coaching30 import answer as previous_answer
from text_features import norm

PREFIX=r'(?:(?:vale|bueno|entonces|oye|mira|pues|y|a ver)[, ]+)*'
PATTERNS={
 'recap':r'(?:te acuerdas de (?:lo que te he dicho|lo que te dije|lo que te conte)(?: antes)?|que (?:te he dicho|te conte|te dije)(?: antes)?|que recuerdas de (?:lo que te dije|mi rutina|esta conversacion)|hazme un resumen(?: de (?:lo que te he dicho|mis tareas|la conversacion))?|resumeme (?:lo que te he dicho|lo que tenemos|mis tareas))',
 'plan':r'(?:organizame(?:lo| las tareas| el dia| la rutina)(?: de la mejor manera posible)?|ordenamelo(?: por horas)?|como (?:podria|puedo) organizar(?:me|lo| el dia)|que orden (?:me recomiendas|seguimos)|hazme (?:un plan|una propuesta de horario)(?: con (?:eso|las tareas))?)',
 'change':r'(?:he cambiado de opinion|me lo he pensado mejor|ya no lo tengo tan claro|creo que prefiero cambiar de idea|no estoy tan segur[oa](?: de eso)?)',
 'overlap':r'(?:hay (?:algun conflicto|conflictos|tareas que se solapan|tareas que coinciden)(?: de horario| de horarios)?|se (?:solapan|pisan|superponen|cruzan) (?:las tareas|los horarios|algunas tareas)|que (?:tareas|horarios) (?:coinciden|se solapan|se pisan))',
 'context':r'(?:que (?:sabes|recuerdas|has entendido) (?:de|sobre) (?:mis horarios|mis preferencias|mi rutina|mi horario)|a que hora (?:suelo|dije que suelo) (?:levantarme|despertarme|desayunar|acostarme))',
 'small':r'(?:cual es el primer paso|por donde podria empezar|que hago ahora mismo|que hago si no se por donde empezar|que me aconsejas hacer|como empiezo sin agobiarme)',
}

def intent(text):
 n=re.sub(r'\s+',' ',norm(text).strip(' ¿?¡!.'))
 for k,p in PATTERNS.items():
  if re.fullmatch(PREFIX+p+r'(?:[, ]+por favor)?',n):return k
 return None

def clean_line(g):return re.sub(r' \[#\d+(?: \+ #\d+)*\]$','',line(g))
def context_rows(rows):return [r for r in rows if r.get('status')=='context' and not detail(r).get('superseded_by')]

def recap(rows,only_context=False):
 sections=[]
 for status,label in [('confirmed','Aceptadas en la simulación'),('draft','Propuestas sin aceptar'),('habit','Hábitos por revisar'),('pending','Posibilidades sin confirmar'),('context','Contexto que me has indicado')]:
  if only_context and status!='context':continue
  rs=context_rows(rows) if status=='context' else [r for r in rows if r.get('status')==status]
  if rs:
   lines=[clean_line(g)+(' (posible rectificación, sin confirmar)' if any(detail(r).get('preference_status')=='possible_correction' for r in g) else '') for g in groups(rs)]
   sections.append(label+':\n'+'\n'.join(lines))
 if not sections:return 'No tengo '+('preferencias de horario' if only_context else 'propuestas ni contexto')+' en el borrador activo de esta conversación.'
 return 'Esto es lo que tengo en el borrador actual:\n\n'+'\n\n'.join(sections)+'. No he confirmado nada nuevo.'

def plan(a,rows):
 resolved={r['id']:r['resolved_date'] for r in a.resolved_dates()}
 today=a.today.isoformat();dated=[];weekly=[];undated=[];uncertain=[];past=[]
 for r in rows:
  if r.get('status') not in ('draft','confirmed'):continue
  f=r.get('fields',{});d=detail(r);day=resolved.get(r['id']);ts=f.get('time',[]);t=clock(ts[0]) if len(ts)==1 else None
  if d.get('condition') or d.get('suggested_time') or d.get('alternatives') or d.get('schedule_unresolved'):
   uncertain.append(r);continue
  if day and day<today:past.append(r);continue
  if day:dated.append((day,t if t is not None else 1440,r));continue
  if f.get('date'):undated.append(r);continue
  if days(r) or f.get('repeat'):weekly.append(r);continue
  undated.append(r)
 sections=[]
 if dated:sections.append('Con fecha resuelta (en orden cronológico):\n'+'\n'.join(clean_line([r])+' · '+date.fromisoformat(day).strftime('%d/%m/%Y') for day,t,r in sorted(dated,key=lambda x:(x[0],x[1],x[2]['id']))))
 for label,rs in [('Repeticiones (mantengo sus días y horas)',weekly),('Sin fecha resuelta',undated),('Por aclarar antes de fijar',uncertain),('Fechas anteriores a hoy (revisar, no las muevo)',past),('Hábitos por revisar',[r for r in rows if r.get('status')=='habit']),('Posibilidades que no convierto en obligaciones',[r for r in rows if r.get('status')=='pending'])]:
  if rs:sections.append(label+':\n'+'\n'.join(clean_line(g) for g in groups(rs)))
 if not sections:return 'No tengo actividades activas con las que preparar un plan. ¿Qué quieres organizar?'
 pairs=conflicts(rows)
 if pairs:sections.append('Posibles cruces si coinciden el mismo día: '+ '; '.join(title(x)+' y '+title(y) for x,y in pairs)+'.')
 return 'Te propongo este orden sin inventar fechas ni cambiar horarios:\n\n'+'\n\n'.join(sections)+'\n\nEs una propuesta; no he modificado nada.'

def answer(a,text):
 k=intent(text)
 if k is None:return previous_answer(a,text)
 rows=a.dialogue.active()
 if k=='recap':return recap(rows)
 if k=='context':
  n=norm(text);rs=context_rows(rows)
  if 'a que hora' in n:
   stems=('levant','despert') if ('levant' in n or 'despert' in n) else ('desayun',) if 'desayun' in n else ('acost',)
   rs=[r for r in rs if any(s in norm(r['title']) for s in stems) and r.get('fields',{}).get('time')]
  return recap(rs,True)
 if k=='change':return 'De acuerdo. ¿Qué quieres cambiar: una actividad, su horario o dejar algo pendiente? No voy a retirar ni aceptar nada hasta que me digas cuál.'
 if k=='plan':return plan(a,rows)
 if k=='overlap':
  pairs=conflicts(rows)
  return ('Veo posibles cruces si coinciden el mismo día: '+ '; '.join(title(x)+' y '+title(y) for x,y in pairs)+'. No he ajustado sus horas.' if pairs else 'No veo cruces en los horarios concretos que tengo. Las actividades sin hora o duración suficiente todavía podrían coincidir.')
 return previous_answer(a,'¿Por dónde empiezo?')
