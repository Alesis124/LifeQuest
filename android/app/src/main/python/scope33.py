"""Conservative uncertainty scope. Preserve source evidence; never promote doubt."""
import re
from copy import deepcopy
from scoped import fold_offsets
from discourse_dev import record, overlaps, infinitive, move
from scope31 import allrows
PREFIX=r'(?:puede que (?:tenga|tengamos) que|(?:igual|quizas?|tal vez|a lo mejor) (?:tengo|tenga|tendre) que|no (?:se|tengo claro) si (?:tengo que|debo|deberia)|no estoy segur[oa] de si (?:tengo que|debo|deberia))'
PAT=re.compile(r'\s*'+PREFIX+r'\s+(?P<act>[a-z][a-z0-9 ]{2,110}?)(?:\s+(?P<c>(?:si|cuando|en cuanto|siempre que)\s+[a-z0-9][a-z0-9 ]{2,120}))?\s*')
BLOCK=re.compile(r'\b(?:no|ni|tampoco|pero|aunque|sino|o|y|dijo|dice|segun|ella|ellos|ellas|usted|ustedes|nosotros|vosotros|hoy|manana|ayer|cada|durante|despues|antes|sobre|hasta|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b')
REPORT=re.compile(r'\b(?:dijo|dice|comento|segun|ella|ellos|ellas|usted|cuenta)\b[^.!?;]*$')
def refine(text,p):
 if not text or len(text)>12000 or re.search(r'[¿?"«»“”]',text):return p
 n=fold_offsets(text);p=deepcopy(p)
 for clause in re.finditer(r'[^.!?;\n]+',n):
  m=PAT.fullmatch(clause.group())
  if not m or not infinitive(m['act']) or BLOCK.search(m['act']) or (m['c'] and BLOCK.search(m['c'])):continue
  if re.search(r'\b(?:a las|por la|todos los)\b',m['act']):continue
  if REPORT.search(n[:clause.start()].rstrip(' .;\n')):continue
  a,b=(clause.start()+i for i in m.span('act'));rs=[r for r in allrows(p) if overlaps(clause.start(),clause.end(),r)]
  state='conditional' if m['c'] else 'possible'
  if not rs:
   r=record(text,a,b,state,source_rule='explicit_uncertainty33');p.setdefault('pending',[]).append(r)
  elif len(rs)==1 and rs[0]['source']==[a,b] and (rs[0] in p.get('tasks',[]) or rs[0] in p.get('pending',[])):
   r=rs[0]
   if any(r.get(k) for k in ('alternatives','condition','suggested_time')):
    if r.get('condition') and r in p.get('tasks',[]):move(p,r,'pending','conditional')
    continue
   move(p,r,'pending',state)
  else:continue
  if m['c']:
   x,y=(clause.start()+i for i in m.span('c'));r.update(condition=text[x:y],condition_source=[x,y])
  r['uncertainty_source']=[clause.start()+m.start(),a]
 p['pending'].sort(key=lambda r:r['source'])
 return p
