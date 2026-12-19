"""Experimental scope-aware proposal layer. Uses existing own neural weights.
No external models, no writes. Scope and candidate repairs are deterministic.
"""
import re,copy,bisect
from text_features import norm,tokens
from engine_v2 import temporal_fields,value
from engine_v3 import propose as previous
from planner import overlaps,PREF,find
from candidates import INF,NONVERBS,ENDWORDS

# Explicit new instruction or discourse topic, not every 'y' or 'no'.
RESET=r'\b(?:y\s+)?(?:luego|ademas(?: de eso)?|aparte de eso|por otra parte|otra cosa|lo que si|lo unico que si|tambien tengo que|tambien quiero|tengo que|debo|quiero|en plan|digamos que)\b'
NEG=r'\b(?:no (?:me |lo |la |te |nos ){0,2}(?:apuntes|pongas|metas|anotes|recuerdes|anadas|hace falta|necesito|quiero)|no hace falta|no es (?:una tarea|faena|obligatorio)|tampoco (?:me |lo |la )?(?:apuntes|des por hecho|necesito)|no lo des por (?:seguro|hecho))\b'
MAYBE=r'\b(?:igual|a lo mejor|quiza(?:s)?|podria|no se si|no tengo claro|no esta confirmado|no lo des por seguro|no lo des por hecho|no he decidido|a ver si|se me (?:ha )?pasado por la cabeza|no se cuando|no tengo nada decidido)\b'
COND=r'\b(?:si me (?:da tiempo|confirman|contestan)|cuando me (?:llegue|manden|contesten)|en cuanto (?:tenga|me llegue|me manden)|si (?:escampa|termino antes)|depende de que)\b'
FIRM=r'\b(?:tengo que|debo|quiero|necesito|me toca|hay que|apuntame|apunta|anotame|recuerdame|me pongo a|me gustaria que me recordaras)\b'
# Do not split correction clauses, so the prior activity can own the correction.
CUT=r'[.!?;]+|\n+|\b(?:luego|ademas de eso|aparte de eso|por otra parte|otra cosa|lo que si|lo unico que si|en plan)\b|\b(?:y\s+)?(?:por la (?:tarde|noche|manana)|a mediodia|antes de dormir)\b(?=\s*[, ]*\s*(?:a las|sobre|tipo|tengo|quiero|debo|me |los |voy|igual))|\by\s+(?=(?:a las|sobre las|antes de dormir|tengo que|quiero|debo|tambien tengo|tambien quiero|despues))'
FILL=set('eh vale bueno digamos pues claro osea basicamente aproximadamente'.split())
STOP=r'\b(?:es (?:algo|una tarea)|que (?:es|me|no|te|se)|aunque|pero|porque|asi que|ya que|y creo|y en cuando|tardo|tarda|que me lleva|un rato|por la|a la hora|a las|sobre las|todos los|cada |los lunes|los martes|los miercoles|los jueves|los viernes|los sabados|los domingos|no hace falta|no me |eso |luego|vale|eh|y luego|y despues|en plan|yo me|me suelo|no te|y no se|algun que otro|y demas|ni tampoco|ni)\b'
# Common grammatical verb forms for recovering candidate boundaries; not a list of task titles.
FINITE=set('tomo lavo levanto despierto desayuno ceno cocino como estudio repaso riego saco cargo ducho estiro entreno limpio preparo abro cierro leo escribo reviso ordeno compro recojo llevo llamo hago pongo guardo envio entrego voy'.split())

def fold_offsets(text):
 # Normalize accents without changing character offsets, even for combining marks.
 return ''.join(norm(c)[:1] or ' ' for c in text)

def chunks(text):
 n=fold_offsets(text); cuts=[0]+[m.start() for m in re.finditer(CUT,n)]+[len(text)];cuts=sorted(set(cuts));return [(a,b) for a,b in zip(cuts,cuts[1:]) if text[a:b].strip(' .,!;?\n')]

def boundary(text,a,b,temporal):
 # Recover cut-off objects only from a contiguous source span and never cross a new event.
 ws=tokens(text[a:min(len(text),a+130)]); n=fold_offsets(text[a:]);
 if not ws:return b
 first=norm(ws[0][0]);second=norm(ws[1][0]) if len(ws)>1 else ''
 if not (INF.fullmatch(first) and first not in NONVERBS or first in FINITE or first in ('ir','ver') or first=='me' and second in FINITE):return b
 limit=min(len(text),a+100)
 for t in temporal:
  if a<t['start']<limit:limit=t['start']
 for m in re.finditer(STOP,n):
  if m.start()>0 and a+m.start()<limit:limit=a+m.start();break
 # Punctuation and a conjunction introducing another verb.
 for m in re.finditer(r'[,.;!?]|\b(?:y|o)\s+(?:me\s+)?([a-z]+)',n):
  if m.start()<=0:continue
  word=m.group(1) or ''
  if not word or word in FINITE or (INF.fullmatch(word) and word not in NONVERBS):limit=min(limit,a+m.start());break
 end=a
 for w,s,e in ws[:12]:
  if a+e>limit:break
  if re.fullmatch(r'[^\w]+',w):break
  end=a+e
 if end<=a:return b
 while end>a and norm(text[a:end].split()[-1]) in ENDWORDS|FILL:end=a+len(text[a:end].rsplit(None,1)[0]) if ' ' in text[a:end] else a
 return end if end>a else b

def crop(text,a,b):
 # Local verifier sees the event, not an unrelated negative sentence.
 n=fold_offsets(text);resets=[m.start() for m in re.finditer(RESET,n) if not re.search(r'\bno\s+(?:(?:me|te|lo|la|nos)\s+)?$',n[max(0,m.start()-24):m.start()])];cuts=sorted(set([0,len(text)]+[m.start() for m in re.finditer(CUT,n)]+resets))
 left=max(x for x in cuts if x<=a);right=min(x for x in cuts if x>=b)
 return left,right

def state_for(text,e,state):
 a,b=e['start'],e['end']; l,r=crop(text,a,b);before=norm(text[l:a]);after=norm(text[b:r]);near=before+' '+after
 # 'no hace falta ...' after a distinct activity does not cancel later instructions.
 neg=list(re.finditer(NEG,before));pos=list(re.finditer(FIRM,before));lastneg=neg[-1].start() if neg else -1;lastpos=pos[-1].start() if pos else -1
 if lastneg>=0 and lastneg>=lastpos:return 'excluded'
 if re.search(r'^\s*[, ]*(?:eso )?no (?:me |lo |la ){0,2}(?:apuntes|pongas|metas|recuerdes|es (?:una tarea|faena))',after):return 'excluded'
 if re.search(COND,near) and state not in ('context','done','excluded'):return 'conditional'
 if re.search(MAYBE,near) and state not in ('context','done','excluded'):return 'possible'
 if state=='excluded' and lastneg<0 and (lastpos>=0 or re.search(r'\b(?:en plan|luego|ademas)\b',before)) and not re.search(NEG,after):return 'firm' if lastpos>=0 else 'habit'
 if state in ('possible','unresolved','habit') and lastpos>=0 and lastpos>lastneg and not re.search(MAYBE,near):return 'firm'
 return state

def recover(text,raws,verifier):
 ts=temporal_fields(text);all_es=[];prefs=find(PREF,text,'PREFERENCE')
 for raw in raws:
  for e in raw:
   a,b=e['start'],e['end'];s=e['state'];first=norm(e['text'].split()[0]) if e['text'].split() else ''
   if not first or e['score']<.45:continue
   if s=='reference':continue
   if any(overlaps(e,x) for x in prefs) and not any(e['start']==x['start'] and e['end']==x['end'] for x in prefs):continue
   if first in ('normalmente','como','mismo') and (first!='como' or norm(e['text'])!='como' or s!='habit'):continue
   if s=='context' and norm(e['text']) in ('me','yo','te','o','en','normalmente'):continue
   if re.match(r'^estar\s+\w+(?:andolo|iendolo|andola|iendola)$',norm(e['text'])):continue
   if first in ('saco','hago','repito') and re.match(r'^\s+(?:una|dos|tres)\s+vez',norm(text[b:])):continue
   if s not in ('reference','context') and not (first in FINITE or first in ('ir','ver') or first=='me' or (INF.fullmatch(first) and first not in NONVERBS)):continue
   if any(t['start']<=a<t['end'] for t in ts):continue
   if s not in ('reference','context'):b=boundary(text,a,b,ts)
   if first=='me' and len(text[a:b].split())<2:continue
   if first=='me' and norm(text[a:b].split()[1]) not in FINITE and s!='context':continue
   if re.search(r'\b(?:nada no|nada porque|comprar nada)\b',norm(text[a:b])):continue
   while b>a and norm(text[a:b].split()[-1]) in ENDWORDS|FILL:
    m=re.search(r'\s+\S+$',text[a:b]);b=a+m.start() if m else a
   if b<=a:continue
   e={**e,'end':b,'text':text[a:b]};l,r=crop(text,a,b);loc={**e,'start':a-l,'end':b-l};p=verifier.classify(text[l:r],loc);g=verifier.classify(text,e); best=max(p,key=p.get);globalbest=max(g,key=g.get)
   local_state=best if best!='invalid' and p[best]>.35 else s
   if globalbest!='invalid' and g[globalbest]>.65 and best=='invalid':local_state=globalbest
   chosen=state_for(text,e,local_state)
   if s=='firm' and chosen=='possible' and not re.search(MAYBE,norm(text[l:r])) and re.search(r'\b(?:en plan|digamos que)\b',norm(text[l:a])) and g.get('excluded',0)>.5:chosen='habit'
   if chosen=='possible' and s=='excluded' and not re.search(NEG+'|'+MAYBE,norm(text[l:r])) and re.search(r'\ben plan\b',norm(text[l:a])):chosen='habit'
   if s=='habit' and local_state=='invalid' and e['score']>.85:chosen='habit'
   if chosen=='firm' and s in ('possible','conditional') and not re.search(FIRM,norm(text[l:a])):chosen=s
   if p['invalid']>.65 and g['invalid']>.65 and e['score']<.85:continue
   if p['invalid']>.80 and g['invalid']>.80 and chosen not in ('habit','firm','excluded') and s!='context':continue
   # Raw, unsupported strong candidates only if grammatically plausible; preserve uncertainty.
   if chosen=='habit' and s=='habit' and p['invalid']>.80 and g['invalid']>.80 and not (first in FINITE or first=='me'):continue
   if chosen=='firm' and p['invalid']>.70 and g['invalid']>.70 and not re.search(FIRM,norm(text[l:a])):chosen='unresolved'
   if chosen=='context' and not (first=='me' or first in ('levantarme','despertarme','acostarme','suelo','normalmente') or p.get('context',0)>.45 or g.get('context',0)>.45):continue
   if first in ('hacer','poner','ir','pasar','ver','mirar','buscar','comprar','sacar','abrir','reclamar','llevar') and len(e['text'].split())==1 and chosen=='firm':chosen='unresolved'
   if any(e['start']==x['start'] and e['end']==x['end'] for x in prefs):chosen='context'
   e['state']=chosen;e['score']=max(.51,e['score']);e['quality']=max(1-p['invalid'],1-g['invalid']);all_es.append(e)
 # Keep high-quality longer candidates, without overlapping source spans.
 selected=[]
 for e in sorted(all_es,key=lambda e:(e['quality']+.10*min(1,len(e['text'].split())/4)+.05*e['score'],e['end']-e['start']),reverse=True):
  if not any(overlaps(e,a) for a in selected):selected.append(e)
 return sorted(selected,key=lambda e:e['start'])

def propose(text,es,bc):
 # Add strong barriers to the existing planner. No cross-clause negation after proposal.
 cuts=[a for a,b in chunks(text)]
 from engine_v4 import propose as scoped_plan
 return scoped_plan(text,es,sorted(set(bc+cuts)))
