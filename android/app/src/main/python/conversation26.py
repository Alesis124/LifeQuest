"""Read-only conversational projection of the existing structured assistant.
Never writes or merges draft IDs. A grouped line is a proposal, not a new task.
"""
import re
from text_features import norm

VERBS={'tomo':'tomar','saco':'sacar','estiro':'estirar','lavo':'lavar','desayuno':'desayunar','cocino':'cocinar','como':'comer','voy':'ir','ceno':'cenar','ducho':'duchar','levanto':'levantar','despierto':'despertar','respondiendo':'responder','estudiando':'estudiar','limpio':'limpiar','riego':'regar','reviso':'revisar','preparo':'preparar','leo':'leer','escribo':'escribir','llamo':'llamar','compro':'comprar','pongo':'poner','recojo':'recoger','ordeno':'ordenar','salgo':'salir'}
REFLEXIVE={'ducho','levanto','despierto','lavo'}

def title(row):
 s=row.get('title','').strip(' ,.;');s=re.sub(r'\b(?:digamos|también|tambien|básicamente|basicamente)\b','',s,flags=re.I);s=re.sub(r'\s+',' ',s).strip()
 m=re.match(r'(?:(me)\s+)?(\w+)\b(.*)',s,re.I)
 if m and norm(m[2]) in VERBS:
  v=norm(m[2]);s=VERBS[v]+('me' if m[1] and v in REFLEXIVE else '')+m[3]
 s=re.sub(r'\bun juegos\b','un juego',s,flags=re.I);s=re.sub(r'\bese juegos\b','ese juego',s,flags=re.I)
 if row.get('fields',{}).get('duration'):
  # Remove redundant duration wording only when the structured value agrees.
  from assistant17 import minutes
  m=re.search(r'\s+((?:un par de|una|dos|tres|media|\d+)\s+(?:horas?|minutos?)|un cuarto de hora)\s*$',s,re.I)
  if m and row['fields']['duration']==[minutes(norm(m[1]))]:s=s[:m.start()]
 return s[:1].upper()+s[1:]

def detail(row):return row.get('details',row)
def uniq(seq):return list(dict.fromkeys(seq))
def joined(v):return ' / '.join(str(x) for x in v)
def schedule(row,include_duration=True):
 f=row.get('fields',{});d=detail(row);out=[]
 if f.get('date'):out.append(joined(f['date']))
 if f.get('days'):out.append(', '.join(f['days']))
 if f.get('repeat') and not f.get('days'):out.append(joined(uniq(f['repeat'])))
 if d.get('suggested_time'):out.append('sobre '+d['suggested_time']+' (por confirmar)')
 elif f.get('time_window'):out.append('entre '+' y '.join(f['time_window']))
 elif f.get('time'):out.append(joined(f['time'])+(' a '+joined(f['end_time']) if f.get('end_time') else ''))
 elif f.get('period') and not set(f['period']).issubset(f.get('repeat',[])):out.append(joined(f['period']))
 if include_duration and f.get('duration'):out.append(joined(f['duration'])+' min'+(' (posiblemente compartidos)' if d.get('sequence_duration') and row.get('last_turn',row.get('origin_turn'))==row.get('origin_turn') else ''))
 if d.get('relative_to') and not f.get('time'):out.append('después de '+d['relative_to']['text'].replace('levantarme','levantarte').replace('despertarme','despertarte') if d['relative_to'].get('kind')=='after' else 'referencia: '+d['relative_to']['text'])
 if d.get('condition'):
  c=d['condition'];out.append(c.get('text','') if isinstance(c,dict) else c)
 if d.get('alternative_exit'):out.append('o terminar antes '+d['alternative_exit']['condition'])
 if d.get('tentative_period'):out.append(d['tentative_period']['text']+' (tentativo)')
 if d.get('tentative_date'):out.append(d['tentative_date']['text']+' (tentativo)')
 if d.get('tentative_schedule'):
  tf=d['tentative_schedule'];out.append('por decidir: '+', '.join(joined(tf[k]) for k in ('date','period','time') if tf.get(k)))
 if d.get('alternative_object'):out.append('o '+d['alternative_object']['text'])
 if d.get('completed_occurrence'):out.append('la de hoy ya está hecha' if 'hoy' in norm(d['completed_occurrence']['text']) else d['completed_occurrence']['text'])
 return ' · '.join(uniq(x for x in out if x))

def groups(rows):
 """Group explicitly linked sequence members for display only, retaining IDs."""
 used=set();out=[]
 for r in rows:
  if r['id'] in used:continue
  link=detail(r).get('activity_link',{})
  members=detail(r).get('sequence_duration',{}).get('members',[])
  other=[q for q in rows if q['id'] not in used and q.get('source') in members and q.get('origin_turn')==r.get('origin_turn') and q.get('status')==r.get('status') and detail(q).get('sequence_duration',{}).get('members')==members]
  # Distinct dates, hours or conditions are never compressed into one line.
  def temporal(q):return {k:v for k,v in q.get('fields',{}).items() if k!='duration'}
  if len(other)>1 and all(q.get('last_turn',q.get('origin_turn'))==q.get('origin_turn') and temporal(q)==temporal(r) and not detail(q).get('condition') and not detail(q).get('alternatives') and not detail(q).get('suggested_time') for q in other):
   out.append(other);used.update(q['id'] for q in other)
  elif link and r.get('status')=='pending':
   linked=[q for q in rows if q['id'] not in used and q.get('source') in link['members'] and q.get('origin_turn')==r.get('origin_turn') and q.get('status')=='pending' and detail(q).get('activity_link')==link]
   # Recheck current fields and condition: a later edit may invalidate a historical link.
   if len(linked)==2 and all(q.get('last_turn',q.get('origin_turn'))==q.get('origin_turn') for q in linked) and all(not (linked[0]['fields'].get(k) and linked[1]['fields'].get(k) and linked[0]['fields'][k]!=linked[1]['fields'][k]) for k in set(linked[0]['fields'])|set(linked[1]['fields'])) and detail(linked[0]).get('condition')==detail(linked[1]).get('condition'):
    out.append(linked);used.update(q['id'] for q in linked)
   else:out.append([r]);used.add(r['id'])
  else:out.append([r]);used.add(r['id'])
 return out

def line(rs):
 r=rs[0];d=detail(r);ids=' + '.join('#'+str(q['id']) for q in rs)
 if len(rs)>1 and d.get('activity_link'):
  name=title(r);other=rs[1];kind=d['activity_link']['kind']
  if kind=='communication_method':name+=' (por llamada o dejarlo para más adelante)'
  else:name+=' y '+title(other)[:1].lower()+title(other)[1:]
  combined={**r,'fields':{**other['fields'],**r['fields']}};s=schedule(combined)
 elif len(rs)>1:
  name=' y '.join(title(q) if i==0 else title(q)[:1].lower()+title(q)[1:] for i,q in enumerate(rs));s=schedule(r,False);dur=joined(d['sequence_duration']['duration_min']);s=' · '.join(x for x in (s,'unos '+dur+' min en conjunto (por confirmar)') if x)
 else:
  name=title(r);s=schedule(r)
  if d.get('alternatives'):
   name=' / '.join(title({'title':v['text']}) for v in d['alternatives'])+' (alternativas, no ambas)'
 return '- '+name+(' · '+s if s else '')+' ['+ids+']'

def render(result):
 """Produce concise Spanish response; no additional inference or state changes."""
 p=result.get('analysis') or {};kind=result.get('kind');rows=result.get('items',[]);changed=set(result.get('changed',[]));out=[]
 if kind in ('add','no_tasks') and p:
  recent=[q for q in rows if q['id'] in changed];firm=[q for q in recent if q['status']=='draft'];habits=[q for q in recent if q['status']=='habit'];pending=[q for q in recent if q['status']=='pending'];ctx=[q for q in recent if q['status']=='context']
  if firm:out.append('He preparado una propuesta con las actividades que tienes claras.')
  elif habits:out.append('He entendido cómo sueles organizarte. Podemos convertir esos hábitos en una rutina si quieres.')
  elif pending:out.append('Por ahora no daría ninguna actividad por confirmada. Estas son las opciones que has mencionado.')
  else:out.append('No veo ninguna tarea nueva que quieras apuntar por ahora.')
  for name,group in [('Propuesta de tareas',firm),('Hábitos para revisar juntos',habits),('Por decidir',pending)]:
   if group:out.extend(['',name+':']+[line(g) for g in groups(group)])
  excluded=p.get('excluded',[])
  if excluded:out.extend(['','No he incluido: '+', '.join(title(q).lower() for q in excluded)+'.'])
  corrected=[q for q in ctx if detail(q).get('preference_status')=='possible_correction'];questions=[]
  if corrected:
   q=corrected[-1];clock=joined(q['fields'].get('time',[]));old=next((x for x in ctx if detail(x).get('superseded_by')==q.get('source')),None)
   if clock:questions.append('¿Tu hora habitual para '+title(q).lower().replace('despertarme','despertarte').replace('levantarme','levantarte')+' es '+clock+(' en lugar de '+joined(old['fields'].get('time',[])) if old and old['fields'].get('time') else '')+'?')
  for q in firm:
   if detail(q).get('suggested_time'):questions.append('Para '+title(q).lower()+', ¿te refieres a las '+detail(q)['suggested_time']+'?')
  if habits:questions.append('¿Quieres que prepare una rutina con esos hábitos o prefieres conservar solo las tareas?')
  if pending and not firm and not habits and not questions:out.extend(['','Podemos dejarlo pendiente y concretarlo cuando tengas más información.'])
  if questions:out.extend(['',' '.join(questions[:2])])
 else:
  out.append(result.get('message','No he realizado cambios.'))
  for step in result.get('steps',[]):out.extend(['',render(step)])
  if result.get('proposal'):
   q=result['proposal'];out.append('Cambio simulado: '+q['before']['title']+' · '+', '.join(str(k)+': '+str(v) for k,v in q['patch'].items()))
  if kind in ('agenda','list','catalog'):
   for label,status in [('Propuestas','draft'),('Aceptadas en simulación','confirmed'),('Por decidir','pending'),('Hábitos','habit')]:
    group=[q for q in rows if q['status']==status]
    if group:out.extend(['',label+':']+[line(g) for g in groups(group)])
  elif changed:out.extend(line([q]) for q in rows if q['id'] in changed and q['status'] not in ('context','cancelled'))
  for q in result.get('choices',[])+result.get('draft_choices',[]):out.append('  #'+str(q['id'])+' '+q['title'])
  for q in result.get('occurrences',[]):out.append('  '+q.get('time','')+' '+q['title']+' (catálogo ficticio)')
  for q in result.get('quests',[]):out.append('  #'+str(q['id'])+' '+q['title']+' (catálogo ficticio)')
  if result.get('undated'):out.append('Sin fecha concreta: '+', '.join(title(q) for q in result['undated']))
 out.extend(['','No he guardado ni cambiado tareas reales.'])
 return '\n'.join(out)
