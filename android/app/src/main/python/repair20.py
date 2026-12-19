"""Bounded post-inference repairs. Preserve source evidence and never invent a task."""
import re
from copy import deepcopy
from text_features import norm
from discourse_dev import add_e,remove_field
from ownership19 import DETAILS

CLOCK=r'(?:[01]?\d|2[0-3]):[0-5]\d'
CORRECTION=re.compile(r'\s+(?:hoy|manana|pasado manana|el (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))?\s*a las?\s+('+CLOCK+r')\s*[,.;]?\s*(?:(?:bueno|espera|perdona?|rectifico)\s*[, ]+)*(?:no\s*[, ]+)(?:(?:espera|perdona?|rectifico)\s*[, ]+)*(?:mejor\s+)?a las?\s+('+CLOCK+r')\s*[,.;]?\s*y\s+(?:tambien\s+)?(?:tengo que|debo|necesito|me toca)\s+')
REPEAT_AFTER=re.compile(r'\s*(?:[,;]\s*)?(?:a diario|todos los dias|cada dia|cada noche|cada manana|todas las mananas)\b')
# A bounded lexical compound completion, not a general title generator.
COMPOUNDS={'bases':' de datos','redes':' sociales','seguridad':' social','recursos':' humanos','inteligencia':' artificial','cambio':' climatico','primeros':' auxilios','correo':' electronico'}

def repair(text,proposal):
 n=norm(text)
 if len(n)!=len(text):return proposal
 p=deepcopy(proposal);tasks=sorted(p.get('tasks',[]),key=lambda q:q['source']);changed=False
 for q in tasks:
  a,b=q['source'];f=q['fields']
  if text[a:b]!=q['title']:continue
  # 'también a diario' is recurrence connective, not part of task title.
  m=re.search(r'\s+tambien$',n[a:b])
  if m and REPEAT_AFTER.match(n[b:]) and f.get('repeat'):
   end=a+m.start();q.update(title=text[a:end],text=text[a:end],source=[a,end]);changed=True;b=end
  # Complete known compound only if the following text is immediately a schedule or clause boundary.
  last=n[a:b].split()[-1] if n[a:b].split() else ''
  suffix=COMPOUNDS.get(last)
  if suffix and n.startswith(suffix,b):
   end=b+len(suffix)
   if re.match(r'\s*(?:[,.;!?]|$|(?:que me lleva|durante|a las?|hoy|manana|todos los dias|cada dia)\b)',n[end:]) and not any(x is not q and b<x['source'][1] and x['source'][0]<end for group in ('tasks','pending','habits','preferences','excluded','modifications') for x in p.get(group,[])):
    q.update(title=text[a:end],text=text[a:end],source=[a,end]);changed=True
 # Reassign an explicit correction before a separately stated new obligation.
 for q,r in zip(tasks,tasks[1:]):
  a,b=q['source'];c,d=r['source'];m=CORRECTION.fullmatch(n[b:c]);
  if not m or any(x.get('state')!='firm' or any(x.get(k) for k in DETAILS) or set(x['fields'])-{'date','time'} for x in (q,r)):continue
  old,new=[(b+m.start(i),b+m.end(i),m[i].zfill(5)) for i in (1,2)]
  qe=[e for e in q['evidence'] if e['field']=='time'];revs=[e for e in r['evidence'] if e['field']=='time']
  if len(qe)!=1 or tuple(qe[0]['source'])!=old[:2] or q['fields'].get('time')!=[old[2]]:continue
  if len(revs)!=2 or not any(tuple(e['source'])==new[:2] for e in revs):continue
  rest=[e for e in revs if tuple(e['source'])!=new[:2]]
  if len(rest)!=1 or rest[0]['source'][0]<d or not re.fullmatch(CLOCK,n[slice(*rest[0]['source'])]):continue
  v=rest[0]['text'].zfill(5)
  if set(r['fields'].get('time',[]))!={new[2],v}:continue
  q['discarded_schedule']=qe;remove_field(q,'time');q['fields']['time']=[new[2]];add_e(q,text,*new[:2],'time')
  remove_field(r,'time');r['fields']['time']=[v];r['evidence'].append(rest[0]);q['source_rule_time']=r['source_rule_time']='correction_ownership20';changed=True
 return p if changed else proposal
