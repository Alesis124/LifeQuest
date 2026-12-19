"""Local temporal scope refinement for explicitly independent, simple clauses.
All activity anchors must already occur in the neural proposal. The repair never
promotes a possibility or an exclusion; the source grammar only reassigns fields.
"""
import re
from copy import deepcopy
from collections import Counter
from scoped import fold_offsets
from dialogue8 import schedule
from ownership19 import DETAILS
from text_features import norm

WEEKDAY=r'(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)'
DATE=rf'(?:pasado manana|hoy|manana|ayer|el {WEEKDAY}|\d{{4}}-\d{{2}}-\d{{2}})'
REPEAT=r'(?:a diario|todos los dias|cada dia|cada manana|cada noche|todas las mananas|todas las noches)'
WEEK=rf'(?:(?:los|cada) {WEEKDAY}(?:s)?(?:\s*(?:,|y)\s*{WEEKDAY}(?:s)?)*)'
PERIOD=r'(?:por la (?:manana|tarde|noche)|a mediodia|antes de dormir)'
TIME=r'(?:a las? (?:[01]?\d|2[0-3]):[0-5]\d)'
DURATION=r'(?:\d+ (?:minutos?|horas?)|(?:cinco|diez|quince|veinte|treinta|cuarenta y cinco) minutos|media hora|una hora y media|hora y media|una hora|dos horas|un par de horas|un cuarto de hora)'
SLOT=rf'(?:{WEEK}|{REPEAT}|{PERIOD}|{TIME}|{DATE})'
DURSLOT=rf'(?:(?:que me lleva|me lleva|tardo|durante|por)\s+{DURATION})'
# Head prefix may contain scheduling qualifiers but not arbitrary text or conditions.
HEAD=re.compile(rf'(?<!\w)(?P<prefix>(?:{SLOT}\s*[, ]+){{0,3}})(?P<cue>(?:lo que si (?:quiero apuntar es|necesito es|quiero es)|lo unico que si es fijo es|si que tengo que|tengo que|debo|necesito|me toca|quiero|apuntame|anotame))\s+')
SUFFIX=re.compile(rf'\s*(?:[, ]*(?:tambien\s+)?(?:{SLOT}|{DURSLOT}))*\s*[, ]*')
# Only independently signalled boundaries. A conjunction by itself is not a boundary.
CUT=re.compile(r'[.!?;]|\n|\b(?:luego|despues|ademas|por otra parte|en cambio|y otra cosa|no (?:me )?(?:apuntes|pongas|metas|hace falta)|lo de |y tambien (?:tengo|quiero|debo)|igual algun dia|lo que si)\b')
NEG_BEFORE=re.compile(r'\b(?:no|ni|tampoco|quizas?|igual|si|cuando|aunque|a lo mejor|podria|no se si|me han dicho que|dice que|dijo que)\s*(?:\w+\s+){0,3}$')
FORBID=re.compile(r'\b(?:no se|no he decidido|depende|si puedo|si me|aunque|en caso|hasta que|quiza|igual|tal vez|o a las|o manana|pero|mejor|rectifico|perdon|otra vez|eso mismo)\b')
FIELDS={'date','time','period','repeat','days','duration'}

def refine(text,proposal):
 tasks=proposal.get('tasks',[])
 if len(tasks)<2 or len(text)>12000:return proposal
 n=fold_offsets(text);p=deepcopy(proposal);tasks=p['tasks'];heads=list(HEAD.finditer(n));title_counts=Counter(norm(x['title']) for x in tasks);modified=False
 for q in tasks:
  a,b=q['source'];f=q['fields']
  if q.get('state')!='firm' or title_counts[norm(q['title'])]>1 or any(q.get(k) for k in DETAILS) or set(f)-FIELDS or text[a:b]!=q['title']:continue
  matches=[m for m in heads if m.end()==a]
  if not matches:continue
  h=matches[-1];l=h.start();prefix=n[l:a];before=n[max(0,l-65):l]
  # A prefix may begin with a preceding task's trailing recurrence when punctuation
  # was omitted. Do not steal it from that task or resolve an ambiguous ownership.
  if any(r is not q and r['source'][1]<=l and any(l<=e['source'][0]<h.start('cue') and e['field'] in FIELDS for e in r.get('evidence',[])) for r in tasks):continue
  # A negated, quoted, conditional or interrogative instruction cannot establish scope.
  if NEG_BEFORE.search(before) and not re.search(r'[.!?;]\s*$',before):continue
  if text.lstrip().startswith('¿') or FORBID.search(prefix):continue
  # Trim a temporal suffix swallowed by the neural title, with literal title evidence.
  title_end=b
  tail=re.search(rf'\s+(?={DURSLOT}\b)',n[a:b])
  if tail:title_end=a+tail.start()
  if title_end<=a or len(n[a:title_end].split())>14:continue
  # Limit right edge to a following independently stated instruction or clause.
  # Punctuation preceding a duration is handled by SUFFIX rather than by CUT.
  cuts=[m.start() for m in heads if m.start()>=title_end and m.end()!=a]
  cuts.extend(m.start()+title_end for m in CUT.finditer(n[title_end:]))
  end=min(cuts+[len(n)])
  # A 'luego' accidentally included in the old title is already an independent boundary.
  if end<b and not tail:continue
  raw=n[title_end:end]
  # If another instruction starts with 'y', consume only the conjunction separating them.
  raw=re.sub(r'\s+(?:y|y tambien)\s*$', '',raw)
  right=title_end+len(raw)
  if not SUFFIX.fullmatch(raw) or FORBID.search(raw):continue
  if any(right<=e['source'][0]<right+25 and any(h2.start()<=e['source'][0]<h2.start('cue') for h2 in heads if h2.start()>=right) and e['field'] in FIELDS for e in q.get('evidence',[])):continue
  if any(r is not q and r['source'][0]<right and l<r['source'][1] for r in tasks):continue
  # Prevent an explicit later correction from being discarded by local parsing.
  after=n[end:min(len(n),end+100)]
  if re.match(r'\s*[,.;]?\s*(?:no\s*,|perdon|rectifico|mejor|pero|aunque|eso mismo|otra vez|lo mismo)',after):continue
  seg=text[l:right];local,clear,ev,unc=schedule(seg)
  if not local or clear or unc or set(local)-FIELDS:continue
  # Recompute only when scope is explicitly set by a temporal prefix or duration/repeat.
  # A single date/time in an unqualified conjunction can be inherited by design.
  if not h['prefix'] and not set(local)&{'duration','repeat','days','period'}:continue
  if any(k not in local and not [e for e in q.get('evidence',[]) if e['field']==k] for k in f):continue
  # Existing fields absent locally must have all evidence outside the clause; if evidence
  # is inside it, the local parser may simply have failed and must not overwrite it.
  if any(k not in local and any(l<=e['source'][0]<right for e in q.get('evidence',[]) if e['field']==k) for k in f):continue
  old={k:deepcopy(v) for k,v in f.items()};new_e=[{**e,'source':[e['source'][0]+l,e['source'][1]+l]} for e in ev]
  if old==local and title_end==b:continue
  q['scope20_previous']={'fields':old,'source':q['source'],'evidence':deepcopy(q.get('evidence',[]))}
  q['fields']=local;q['evidence']=[e for e in q.get('evidence',[]) if e['field'] not in FIELDS]+new_e
  if title_end!=b:q.update(source=[a,title_end],title=text[a:title_end],text=text[a:title_end])
  q['source_rule_scope']='independent_temporal_clause20';modified=True
 return p if modified else proposal
