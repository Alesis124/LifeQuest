"""Preserve local explicit evidence on existing rows; no promotion of uncertainty."""
import re
from copy import deepcopy
from scoped import fold_offsets
from scope31 import allrows, VERBS, MAYBE_BLOCK
from discourse_dev import record, overlaps

WEEK=r'(?P<repeat>todos los (?P<day>lunes|martes|miercoles|jueves|viernes|sabados|domingos)|cada (?P<single>lunes|martes|miercoles|jueves|viernes|sabado|domingo))'
CONDITION=re.compile(r'\s+(?P<c>(?:si|cuando|en cuanto|siempre que)\s+[a-z0-9][a-z0-9 ,]{2,130})\s*')
FRONT=re.compile(r'\s*(?P<c>(?:si|cuando|en cuanto)\s+[^,;.!?]{3,110}),\s*(?:quiza[s]?|tal vez|a lo mejor)\s+(?P<act>(?:'+'|'.join(VERBS)+r')\s+[a-z0-9][a-z0-9 ]{2,100})\s*')
BAD=re.compile(r'\b(?:pero|aunque|sino|tampoco|quizas?|igual|tal vez|o|y|dijo|dice|comento|segun|ella|ellos|ellas|usted|ustedes|nosotros|vosotros)\b')

def refine(text,p):
 if not text or len(text)>12000 or re.search(r'[¿?"«»“”]',text):return p
 n=fold_offsets(text);p=deepcopy(p)
 for s in re.finditer(r'[^.!?;\n]+',n):
  start,end=s.span();rs=[r for r in allrows(p) if overlaps(start,end,r)]
  if len(rs)==1:
   r=rs[0];a,b=r['source'];tail=n[b:end]
   if not start<=a<b<=end:continue
   if r in p.get('tasks',[]) and r.get('state')=='firm' and not any(r.get('fields',{}).get(k) for k in ('date','repeat','days')):
    m=re.fullmatch(r'\s+'+WEEK+r'\s*',tail)
    if m and not re.search(r'\b(?:no|ni|tampoco|si|cuando|o|aunque|pero|dijo)\b',n[start:a]):
     x,y=(b+v for v in m.span('repeat'));d,e=(b+v for v in m.span('day' if m['day'] else 'single'))
     r['fields'].update(days=[text[d:e]],repeat=['cada semana']);r.setdefault('evidence',[]).append({'field':'days','source':[d,e],'text':text[d:e]});r['evidence'].append({'field':'repeat','source':[x,y],'text':text[x:y]})
   elif r in p.get('pending',[]) and r.get('state') in ('conditional','possible') and not r.get('condition'):
    m=CONDITION.fullmatch(tail)
    if m and not BAD.search(m['c']):
     x,y=(b+v for v in m.span('c'));r.update(condition=text[x:y],condition_source=[x,y],state='conditional')
  elif not rs:
   m=FRONT.fullmatch(s.group())
   if not m or BAD.search(m['c']) or MAYBE_BLOCK.search(m['act']):continue
   if re.search(r'\b(?:dijo|dice|comento|segun|ella|ellos|ellas|usted)\b[^.!?;]*$',n[:start].rstrip(' .;\n')):continue
   if re.search(r'\b(?:a las|sobre las|cada|todos los|por la|durante)\b',m['act']):continue
   a,b=(start+v for v in m.span('act'));x,y=(start+v for v in m.span('c'))
   q=record(text,a,b,'conditional',source_rule='front_condition32');q.update(condition=text[x:y],condition_source=[x,y]);p.setdefault('pending',[]).append(q)
 p['pending'].sort(key=lambda r:r['source'])
 return p
