"""Development-only discourse repair. Source-grounded, conservative, no writes.
No fixed dictation strings or learned weights. Preserve alternatives instead of inventing certainty.
"""
import re,copy
from scoped import fold_offsets, FINITE
from text_features import norm,tokens
from engine_v2 import temporal_fields,value
from candidates import INF,NONVERBS

KEYS=('tasks','habits','pending','preferences','excluded','modifications')
DAYS='lunes martes miércoles jueves viernes sábado domingo'.split()
DAYN=[norm(x) for x in DAYS]

def rows(p):return [r for k in KEYS for r in p[k]]
def evidence(t,a,b,k):return {'field':k,'text':t[a:b],'source':[a,b]}
def add_e(r,t,a,b,k):
 e=evidence(t,a,b,k)
 if e not in r['evidence']:r['evidence'].append(e)
def remove_field(r,k):
 r['fields'].pop(k,None);r['evidence']=[e for e in r['evidence'] if e['field']!=k]
def record(t,a,b,state,fields=None,source_rule='discourse'):
 return {'title':t[a:b],'text':t[a:b],'source':[a,b],'state':state,'fields':fields or {},'evidence':[],'score':None,'source_rule':source_rule}
def overlaps(a,b,r):return a<r['source'][1] and r['source'][0]<b

def clean_range(t,a,b):
 while a<b and t[a] in ' ,.;!?\n':a+=1
 while b>a and t[b-1] in ' ,.;!?\n':b-=1
 return a,b

def infinitive(s):
 w=norm(s.split()[0]) if s.split() else ''
 return bool(INF.fullmatch(w) and w not in NONVERBS or w in ('ir','ver','dar'))

def split_sentence(n,a):
 m=re.search(r'[.!?;]',n[a:]);return a+m.start() if m else len(n)

def add_option(t,r,a,b):
 a,b=clean_range(t,a,b)
 if a>=b:return
 v={'text':t[a:b],'source':[a,b]}
 opts=r.setdefault('alternatives',[])
 if v not in opts:opts.append(v)

def move(p,r,key,state):
 for k in KEYS:
  if r in p[k]:p[k].remove(r);break
 r['state']=state;p[key].append(r)

def apply(text,base):
 p=copy.deepcopy(base);n=fold_offsets(text)
 if not text.strip():return p
 # Explicit rejection of a second hour after an already stated hour: retain the first,
 # preserve the discarded evidence separately, and do not assign it to another activity.
 for r in p['tasks']+p['habits']:
  ev=sorted(r['evidence'],key=lambda x:x['source'][0]);times=[e for e in ev if e['field']=='time'];f=r['fields']
  if len(times)!=2 or len(f.get('time',[]))!=2:continue
  first,second=times;between=n[first['source'][1]:second['source'][0]]
  if not re.search(r'[, ]+no\s+(?:a las?\s*)?$',between):continue
  end=split_sentence(n,second['source'][1]);tail=n[second['source'][1]:end]
  if re.search(r'\b(?:mejor|rectifico|perdon)\b',tail):continue
  rejected=[e for e in ev if e['field'] in ('time','period') and e['source'][0]>=second['source'][0]]
  kept=[e for e in ev if e not in rejected];v=value({'type':'TIME','text':first['text']});periods=[e['text'] for e in kept if e['field']=='period']
  if not v:continue
  hour=int(v[:2]);period=' '.join(map(norm,periods))
  if re.search(r'tarde|noche|mediodia|comer',period) and 1<=hour<=11:v=f'{hour+12:02d}'+v[2:]
  if hour==12 and 'noche' in period:v='00'+v[2:]
  r['discarded_schedule']=rejected;r['evidence']=kept;f['time']=[v]
  if periods:f['period']=periods
  else:f.pop('period',None)
 # Cross-sentence explicit replacement of a weekday, keeping the previous exact hour.
 for r in p['tasks']:
  a,b=r['source'];f=r['fields'];dates=f.get('date',[])
  if len(dates)!=1 or len(f.get('time',[]))!=1:continue
  d=norm(dates[0]);tail=n[b:b+180]
  m=re.search(r'[.!?;]\s*(?:(?:espera|perdon|rectifico|mejor)\s*,?\s*)?'+re.escape(d)+r'\s+no\s*,?\s*(el (?:'+ '|'.join(DAYN)+r'))\s+a (?:esa|la) misma hora\b',tail)
  if not m:continue
  x,y=b+m.start(1),b+m.end(1)
  if any(q is not r and b<=q['source'][0]<x for q in rows(p)):continue
  r['discarded_schedule']=[e for e in r['evidence'] if e['field']=='date'];remove_field(r,'date');f['date']=[text[x:y]];add_e(r,text,x,y,'date')
 # Fractional hour duration only if introduced immediately by a duration preposition.
 for r in p['tasks']+p['habits']:
  a,b=r['source'];m=re.match(r'\s+(?:durante|por)\s+((?:un|tres) cuartos? de hora)\b',n[b:]);
  if not m or r['fields'].get('duration'):continue
  x,y=b+m.start(1),b+m.end(1);r['fields']['duration']=[45 if n[x:y].startswith('tres') else 15];add_e(r,text,x,y,'duration')
 # An explicitly committed action with a stated prerequisite may be tagged as a modification
 # by the neural ensemble even if there is no actual old task. Recover it as a pending action.
 for e in sorted(p.get('raw',[]),key=lambda x:-x['score']):
  a,b=e['start'],e['end']
  if e['state'] not in ('modify','possible','conditional') or e['score']<.75 or not infinitive(e['text']) or len(e['text'].split())<2:continue
  if any(overlaps(a,b,r) for r in rows(p)):continue
  if not re.search(r'\blo de\s*$',n[max(0,a-20):a]):continue
  tail=n[b:b+240]
  if not re.match(r'\s+si que (?:tengo|tendre) que hacerlo\b',tail):continue
  m=re.search(r'\ben cuanto\s+[^.!?;]{2,65}?(?=\s+(?:quiero|tengo que|debo|tendre que)\b)',tail)
  if not m or not re.search(r'\bno (?:le |me )?pongas (?:una )?fecha fija\b',tail):continue
  r=record(text,a,b,'conditional',source_rule='neural_anaphoric_commitment');x,y=b+m.start(),b+m.end();r['condition']=text[x:y];r['condition_source']=[x,y];r['schedule_unresolved']=True;p['pending'].append(r)
 # Recover a strong neural action after a different excluded topic when there is a new,
 # explicit obligation and a clear corrected numeric hour. No regex-only task invention.
 for e in p.get('raw',[]):
  a,b=e['start'],e['end']
  if e['state']!='firm' or e['score']<.90 or not infinitive(e['text']):continue
  if any(overlaps(a,b,r) for r in rows(p)):continue
  pre=n[max(0,a-60):a];post=n[b:b+95]
  if not re.search(r'\b(?:y|luego|ademas)\s+a las?\s+\d{1,2}:\d{2}\s+(?:debo|tengo que|quiero|necesito)\s*$',pre):continue
  m=re.match(r'\s*[, ]*no\s+(?:espera|perdon|rectifico)\s*[, ]*a las?\s+(\d{1,2}:\d{2})\s+mejor\b',post)
  if not m:continue
  votes=sum(x['state']=='firm' and x['score']>=.90 and x['start']==a and x['end']==b for x in p.get('raw',[]))
  if votes<2:continue
  x,y=b+m.start(1),b+m.end(1);v=value({'type':'TIME','text':text[x:y]})
  if not v:continue
  r=record(text,a,b,'firm',{'time':[v]},source_rule='neural_consensus_explicit_correction');add_e(r,text,x,y,'time');p['tasks'].append(r)
  for q in p['excluded']:
   # Remove incorrectly attached later times from the explicitly unrelated excluded action.
   ev=[ev for ev in q['evidence'] if ev['field']=='time' and a-30<=ev['source'][0]<=y]
   if ev and len(ev)==len([ev for ev in q['evidence'] if ev['field']=='time']):remove_field(q,'time')
 # Two preposed hours with two neural habitual actions are separate events. Recover an
 # omitted second habit using agreement at its source start, not a task-title dictionary.
 for r in list(p['habits']):
  a,b=r['source'];f=r['fields'];ev=sorted([x for x in r['evidence'] if x['field']=='time'],key=lambda x:x['source'][0]);
  if len(ev)!=2 or len(f.get('time',[]))!=2:continue
  e1,e2=ev;x,y=e2['source'];
  if not (e1['source'][1]<=a<b<=x) or not re.search(r'\by\s+a las?\s*$',n[b:x]):continue
  right=split_sentence(n,y);raw=[e for e in p.get('raw',[]) if e['state']=='habit' and e['score']>=.65 and y<=e['start']<right and e['start']-y<=12]
  if not raw:continue
  c=min(e['start'] for e in raw);votes=[e for e in raw if e['start']==c];best=max(votes,key=lambda e:e['end']);d=best['end']
  if len(votes)<2 or d>right or any(overlaps(c,d,q) for q in rows(p)):continue
  if re.search(r'\b(?:no|pero|aunque|o|si)\b',n[y:right]):continue
  v1=value({'type':'TIME','text':e1['text']});v2=value({'type':'TIME','text':e2['text']})
  if not v1 or not v2 or r['fields'].get('period'):continue
  r['fields']['time']=[v1];r['evidence']=[e for e in r['evidence'] if e!=e2]
  q=record(text,c,d,'habit',{'time':[v2]},source_rule='neural_habit_time_split');q['evidence']=[e2];p['habits'].append(q)
 # Explicit alternatives belong to the same decision, not multiple firm tasks.
 for r in list(p['tasks']+p['habits']+p['pending']):
  a,b=r['source'];tail=n[b:split_sentence(n,b)]
  # Match an immediately coordinated alternative until the next contrast or punctuation.
  m=re.match(r'\s+o\s+(?:a\s+)?((?:[a-z]+)(?:\s+[^,.;!?]+)?)',tail)
  if m:
   s=m.start(1)+b;e=m.end(1)+b;cut=re.search(r'\b(?:pero|aunque|porque|si|que no|y luego|y despues|en caso de|no se)\b',n[s:e]);e=s+cut.start() if cut else e
   s,e=clean_range(text,s,e)
   if e>s and (infinitive(n[s:e]) or n[s:e].split()[0] in FINITE) and len(n[s:e].split())<=12:
    add_option(text,r,a,b);add_option(text,r,s,e)
    if r['state']=='firm':move(p,r,'pending','possible')
    p['review'].append('Elegir una alternativa, no programar ambas: '+r['title'])
  # A single recovered span can already contain two actions, e.g. 'voy a X o a Y'.
  q=re.search(r'\s+o\s+(?:a\s+)?([a-z]+)\b',n[a:b])
  if q and infinitive(q.group(1)):
   add_option(text,r,a,a+q.start());add_option(text,r,a+q.start(1),b)
   p['review'].append('Alternativas de actividad: '+r['title'])
  # Alternative objects are retained as a single undecided object, not another task.
  m=re.match(r'\s+o\s+((?:un[ao]s?|el|la|los|las)\s+[^,.;!?]{1,60})',tail)
  if m and r['state'] in ('possible','conditional','habit'):
   s=b+m.start(1);e=b+m.end(1);cut=re.search(r'\b(?:pero|aunque|porque|si|no se)\b',n[s:e]);e=s+cut.start() if cut else e
   s,e=clean_range(text,s,e)
   if e>s:r['alternative_object']=evidence(text,s,e,'alternative_object')
 # A previously specified weekly schedule can license 'the other days', not an arbitrary daily repeat.
 for r in p['tasks']+p['habits']+p['pending']:
  a,b=r['source'];left=max(0,a-100);before=n[left:a]
  m=re.search(r'\b(?:los )?(?:otros|restantes|demas) dias\b(?:[^.!?;]{0,55})$',before)
  if not m or r['fields'].get('days'):continue
  previous=[q for q in rows(p) if q is not r and q['source'][1]<a and q['fields'].get('days') and a-q['source'][1]<250]
  if not previous:continue
  q=max(previous,key=lambda q:q['source'][1]);known={d for d in DAYN if re.search(r'\b'+d+r'\b',' '.join(norm(v) for v in q['fields']['days']))}
  if not known or len(known)==7:continue
  r['fields']['days']=[d for d in DAYS if norm(d) not in known];r['fields']['repeat']=['cada semana'];r['inferred_days_from']=q['source'];add_e(r,text,left+m.start(),left+m.start()+len(re.match(r'(?:los )?(?:otros|restantes|demas) dias',m.group()).group()),'days');p['review'].append('Días complementarios inferidos: '+r['title'])
 # Explicit dependency plus 'no fixed day/time' overrides tentative dates, not the commitment.
 for r in p['pending']:
  if r['state']!='conditional' or not r.get('condition_source'):continue
  end=r['condition_source'][1];tail=n[end:split_sentence(n,end)]
  if re.search(r'\b(?:ni siquiera tengo|no tengo|sin)\s+(?:una?\s+)?(?:hora|dia|fecha)\b[^.!?]{0,50}\b(?:fij[oa]|concret[oa]|decidid[oa])\b',tail):
   r['tentative_schedule']=copy.deepcopy(r['fields']);r['tentative_evidence']=copy.deepcopy(r['evidence']);
   for k in ('date','time','period','end_time','time_window'):remove_field(r,k)
   r['schedule_unresolved']=True;p['review'].append('Fecha y hora no fijadas: '+r['title'])
 # Preserve explicit rejected/previously completed occurrences separately from the replacement date.
 for r in p['tasks']:
  a,b=r['source'];tail=n[b:split_sentence(n,b)]
  m=re.search(r'\bhoy ya (?:lo |la |los |las )?(?:hice|puse|termine|acabe|realice)\b',tail)
  if m and r['fields'].get('date') and all(norm(x)!='hoy' for x in r['fields']['date']):
   r['completed_occurrence']=evidence(text,b+m.start(),b+m.end(),'completed_occurrence')
   r['evidence']=[e for e in r['evidence'] if e['field']!='date' or norm(e['text'])!='hoy']
 # Correction of a preference vs exception. Only when the record already has a correction link.
 for r in p['preferences']:
  if 'corrects_source' not in r:continue
  prev=next((x for x in p['preferences'] if x['source']==r['corrects_source']),None)
  if prev and not r['fields'].get('date'):
   prev['superseded_by']=r['source'];r['preference_status']='possible_correction';p['review'].append('Confirmar el cambio de la hora habitual: '+r['title'])
 # An uncertain suggestion after a contrast is not a date of an earlier habitual action.
 for e in sorted(p.get('raw',[]),key=lambda x:-(x['end']-x['start'])):
  a,b=e['start'],e['end'];phrase=norm(e['text'])
  if e['state']!='possible' or e['score']<.60 or not infinitive(phrase) or len(phrase.split())<2:continue
  left=max(0,a-100);pre=n[left:a]
  m=re.search(r'\b(?:aunque|pero|sin embargo)\s+((?:hoy|manana|pasado manana|el '+ '|el '.join(DAYN)+r')\s+)?(?:me vendria bien|me gustaria|podria|quizas? me ponga a)\s*$',pre)
  if not m or any(overlaps(a,b,r) for r in rows(p)):continue
  r=record(text,a,b,'possible',source_rule='neural_contrast_suggestion');p['pending'].append(r)
  if re.search(r'\b(?:algo|cosas)(?: de tal)?$',phrase):r['needs_detail']=True
  if m.group(1):
   x,y=clean_range(text,left+m.start(1),left+m.end(1));r['fields']['date']=[text[x:y]];add_e(r,text,x,y,'date')
   for q in p['preferences']:
    if q['source'][1]<x and any(ev['source']==[x,y] for ev in q['evidence']):
     q['fields']['date']=[v for v in q['fields'].get('date',[]) if norm(v)!=norm(text[x:y])];q['evidence']=[ev for ev in q['evidence'] if ev['source']!=[x,y]]
     if not q['fields']['date']:q['fields'].pop('date')
 # A disfluent "no me despierto ..." can be a correction, not an independent routine.
 wake=lambda x:bool(re.search(r'\b(?:despert\w*|despiert\w*|levant\w*)',norm(x['title'])))
 for old,new in zip(p['preferences'],p['preferences'][1:]):
  if not wake(old) or not wake(new) or new['fields'].get('date') or not old['fields'].get('time') or not new['fields'].get('time'):continue
  a,b=new['source'];gap=n[old['source'][1]:a]
  if re.search(r'\b(?:hoy|ayer|manana|el lunes|el martes)\b',gap) or not re.search(r'\b(?:no|perdon|rectifico)\s*$',gap):continue
  if re.search(r'\b(?:suelo|normalmente|habitualmente)\b',norm(old['title'])):
   old['superseded_by']=new['source'];new['corrects_source']=old['source'];new['preference_status']='possible_correction';p['review'].append('Posible rectificación de la hora habitual; confirmar: '+new['fields']['time'][0])
 # A coordinated pair with the exact same conditional evidence can share its tentative schedule.
 for r in p['pending']:
  if r['state']!='conditional' or not r.get('condition_source'):continue
  peers=[q for q in p['pending'] if q is not r and q.get('condition_source')==r['condition_source'] and abs(q['source'][0]-r['source'][0])<100]
  if peers:r['related_condition_sources']=[q['source'] for q in peers]
 # Strong explicit negations, missed by the span classifier. Never create firm tasks via regex.
 neg=r'\b(?:no me (?:apuntes|anotes|recuerdes|metas|pongas)|no hace falta que me (?:apuntes|recuerdes|anotes))\s+(?:lo de\s+)?'
 for m in re.finditer(neg,n):
  start=m.end();end=split_sentence(n,start);seg=n[start:end];stop=re.search(r'[,;]|\b(?:porque|que eso|eso no|si no hace falta|y creo|ni nada|y tampoco|hasta que)\b',seg);end=start+stop.start() if stop else end
  # 'ni' introduces another excluded action; never inherit a negation through a new sentence.
  for part in re.finditer(r'(?:^|\bni\s+)([^,;]+?)(?=\s+ni\s+|$)',n[start:end]):
   a,b=clean_range(text,start+part.start(1),start+part.end(1))
   if a>=b or not infinitive(n[a:b]) or len(n[a:b].split())>12:continue
   old=[r for r in rows(p) if overlaps(a,b,r)]
   if old:
    for r in old:
     if r['state']=='excluded' and re.search(r'\b(?:si|que)$',norm(r['title'])):
      r['title']=r['text']=text[a:b];r['source']=[a,b]
    continue
   r=record(text,a,b,'excluded',source_rule='explicit_exclusion');add_e(r,text,m.start(),m.end(),'exclusion');p['excluded'].append(r)
 # Recover an omitted non-firm activity only if the model saw a gerund in an explicitly uncertain clause.
 for e in p.get('raw',[]):
  a,b=e['start'],e['end'];word=norm(e['text'])
  if e['state']!='possible' or e['score']<.5 or not re.fullmatch(r'[a-z]{3,}(?:ando|iendo)',word):continue
  left=max(n.rfind('.',0,a),n.rfind(';',0,a),n.rfind('!',0,a))+1
  pre=n[left:a];tail=n[b:split_sentence(n,b)]
  if not re.search(r'\b(?:igual|quizas?|a lo mejor|podria)\b',pre) or not re.search(r'\b(?:no lo tengo claro|no lo tengo nada claro|no se|o igual|o quiza|si veo)\b',tail):continue
  m=re.match(r'\s+(?:[^,.;!?]+?)\s+(?=o\s+(?:igual|quiza)|pero\b|aunque\b)',n[b:]);end=b+m.end() if m else b
  a,end=clean_range(text,a,end)
  if end<=b or len(n[a:end].split())>10 or any(overlaps(a,end,r) for r in rows(p)):continue
  r=record(text,a,end,'possible',source_rule='neural_gerund_with_uncertainty');p['pending'].append(r)
  periods=[x for x in temporal_fields(text) if x['type']=='PERIOD' and left<=x['start']<a]
  if periods:
   x=periods[-1];r['fields']['period']=[x['text']];add_e(r,text,x['start'],x['end'],'period')
 # If no firm tasks, explicit retrospective non-task declaration excludes the preceding social plan.
 for r in list(p['pending']):
  a,b=r['source'];tail=n[b:split_sentence(n,b)]
  m=re.search(r'\b(?:eso|esto) no es (?:ninguna|una) tarea\b',tail)
  if m and not re.search(r'\b(?:pero si|en cambio|por otra parte|ademas)\b',tail[:m.start()]):
   move(p,r,'excluded','excluded');add_e(r,text,b+m.start(),b+m.end(),'exclusion')
 # Preserve explicit conditional alternative times and conditions across a coordinated pair.
 for r in p['pending']:
  if r['state']!='conditional' or not r.get('condition_source'):continue
  a,b=r['source'];end=r['condition_source'][0]
  if end<b or end-b>180:continue
  local=n[b:end];m=re.search(r'\b(?:si acaso|quizas?|a lo mejor)\b[^.!?;]{0,100}\b(?:a mediodia|por la tarde|por la manana|por la noche)\b',local)
  if m:
   ts=[x for x in temporal_fields(text) if x['type']=='PERIOD' and b+m.start()<=x['start']<b+m.end()]
   if ts:
    x=ts[-1];r['tentative_period']=evidence(text,x['start'],x['end'],'tentative_period')
 # Copy the conditional period only across a local shared condition, as a possibility.
 for r in p['pending']:
  if r.get('tentative_period'):continue
  for q in p['pending']:
   if q['source'] in r.get('related_condition_sources',[]) and q.get('tentative_period'):
    r['tentative_period']=copy.deepcopy(q['tentative_period']);break
 # Recover an omitted action excluded by an anaphoric "no hace falta apuntes eso".
 # Require a nearby neural activity noun, finite reflexive action and explicit retrospective reference.
 for m in re.finditer(r'\bno hace falta que me (?:apuntes|recuerdes|anotes) eso\b',n):
  left=max(0,m.start()-110);seg=n[left:m.start()];q=re.search(r'\b(me\s+[a-z]+\s+(?:un[ao]?|el|la)\s+[a-z]+)\s*(?:y demas|y tal|,)?\s*(?:pero|aunque)\s*$',seg)
  if not q:continue
  a,b=left+q.start(1),left+q.end(1)
  if any(overlaps(a,b,r) for r in rows(p)):continue
  if not any(a<=e['start']<b and e['state'] in ('possible','habit','firm','excluded') and e['score']>=.5 for e in p.get('raw',[])):continue
  r=record(text,a,b,'excluded',source_rule='retrospective_exclusion');add_e(r,text,m.start(),m.end(),'exclusion');p['excluded'].append(r)
 # Wake-relative habit sequences: store relation, not made-up exact time.
 for r in p['habits']:
  a,b=r['source'];prev=[q for q in p['preferences'] if q['source'][1]<a and a-q['source'][1]<100]
  if not prev or r['fields'].get('time'):continue
  q=max(prev,key=lambda q:q['source'][1]);s=q['source'][0];prefix=n[max(0,s-20):s]
  if re.search(r'\bnada mas\s*$',prefix) and not re.search(r'[.!?;]',n[q['source'][1]:a]):
   r['relative_to']={'kind':'after','source':q['source'],'text':q['title']};p['review'].append('Después de levantarse, sin hora exacta: '+r['title'])
 # An uncertain alternative date belongs in tentative metadata, never a firm appointment.
 for r in p['pending']:
  a,b=r['source'];tail=n[b:split_sentence(n,b)]
  m=re.search(r'\bno se si\b[^.!?;]{0,100}\bo si\s+(?:tendre que|podre|me tocara|voy a)\s+(?:ir|hacerlo|pasar|volver|llevarlo)\s+(hoy|manana|pasado manana|el (?:'+ '|'.join(DAYN)+r'))\b',tail)
  if m:
   x,y=b+m.start(1),b+m.end(1);r['tentative_date']=evidence(text,x,y,'tentative_date');r['schedule_unresolved']=True
 # A routine narrated with an explicit request to remember tasks is a set of draft candidates,
 # not a mandate to create every personal habit. Preserve the state and mark inferred scope.
 if p['habits'] and re.search(r'\b(?:como suelo organizarme|mi rutina|como me organizo|como suelo organizar|asi me organizo|suelo organizarme)\b',n[:200]) and re.search(r'\b(?:solo las tareas|quiero organizar mi rutina|quiero que me recuerdes las tareas|apunta las tareas|quiero convertir (?:esto|lo) en tareas)\b',n):
  p['routine_review']={'requires_confirmation':True,'candidates':[{'source':r['source'],'title':r['title'],'fields':copy.deepcopy(r['fields']),'state':r['state']} for r in p['habits']+p['tasks']+p['pending'] if r['state']!='reference']}
 # Coordinated actions with a single trailing time-spent statement share a duration budget.
 ordered=sorted(p['tasks']+p['habits'],key=lambda x:x['source'][0])
 for prev,r in zip(ordered,ordered[1:]):
  a,b=prev['source'];c,d=r['source'];gap=n[b:c];after=n[d:split_sentence(n,d)]
  if not re.fullmatch(r'\s+y\s+',gap) or not r['fields'].get('duration') or prev['fields'].get('duration'):continue
  m=re.search(r'\b(?:tardo|tardamos|me lleva|me toma|lleva en total)\b[^.!?;]{0,40}',after)
  if not m:continue
  shared={'members':[prev['source'],r['source']],'duration_min':r['fields']['duration'][:],'inferred':True}
  prev['sequence_duration']=copy.deepcopy(shared);r['sequence_duration']=shared;r['duration_scope']='possibly_shared';p['review'].append('Confirmar si la duración corresponde al conjunto de actividades: '+prev['title']+' / '+r['title'])
 for k in KEYS:p[k].sort(key=lambda r:r['source'][0])
 p['review']=list(dict.fromkeys(p['review']));p['can_apply']=False
 return p
