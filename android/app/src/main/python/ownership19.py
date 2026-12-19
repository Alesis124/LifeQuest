"""Conservative clock ownership repair for explicit, independently scheduled clauses.
No inference of new tasks or dates; only reassign literal clocks after recognized spans.
"""
import re
from copy import deepcopy
from text_features import norm
from discourse_dev import add_e, remove_field

DATE=r'(?:hoy|manana|pasado manana|(?:el )?(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)|\d{4}-\d{2}-\d{2})'
CLOCK=r'(?P<clock>(?:[01]?\d|2[0-3]):[0-5]\d)'
SLOT=rf'\s+(?:{DATE}\s+)?a las?\s+{CLOCK}(?:\s+{DATE})?'
BETWEEN=re.compile(SLOT+r'\s*(?:,?\s+y|;|\.)\s+(?:(?:tambien\s+)?(?:tengo que|debo|necesito|me toca)\s+|tambien\s+)?')
LAST=re.compile(SLOT+r'\s*[.!]?\s*')
LEAD=re.compile(r'\s*(?:(?:oye|mira|bueno|vale),\s*)?(?:tengo que|debo|necesito|me toca)\s+')
DETAILS=('condition','alternatives','schedule_unresolved','suggested_time','relative_to','sequence_duration','tentative_schedule','completed_occurrence','referent_source','reference','superseded_by','tentative_period','tentative_date','alternative_object')

def repair_explicit_clocks(text, proposal):
 tasks=proposal.get('tasks',[])
 if not 2<=len(tasks)<=5 or any(proposal.get(k) for k in ('habits','pending','preferences','excluded','modifications','routine_review')):return proposal
 if any(q.get('state')!='firm' or set(q.get('fields',{}))-{'date','time'} or any(q.get(k) for k in DETAILS) for q in tasks):return proposal
 ordered=sorted(tasks,key=lambda q:q['source']);spans=[q['source'] for q in ordered]
 if any(not 0<=a<b<=len(text) or text[a:b]!=q['title'] for (a,b),q in zip(spans,ordered)):return proposal
 if not LEAD.fullmatch(norm(text[:spans[0][0]])):return proposal
 clocks=[]
 for i,(a,b) in enumerate(spans):
  end=spans[i+1][0] if i+1<len(spans) else len(text)
  if b>=end:return proposal
  raw=text[b:end];normalized=norm(raw)
  # The offsets must refer to the original string, even with combining accents.
  if len(raw)!=len(normalized):return proposal
  m=(BETWEEN if i+1<len(spans) else LAST).fullmatch(normalized)
  if not m:return proposal
  x,y=m.span('clock');clocks.append((b+x,b+y,m['clock'].zfill(5)))
 # This repair only corrects existing misassignments; don't invent clocks the prior pipeline missed entirely.
 observed={tuple(e['source']) for q in ordered for e in q.get('evidence',[]) if e['field']=='time'}
 if observed!={(a,b) for a,b,v in clocks}:return proposal
 if all(q['fields'].get('time')==[v] and {tuple(e['source']) for e in q.get('evidence',[]) if e['field']=='time'}=={(a,b)} for q,(a,b,v) in zip(ordered,clocks)):return proposal
 out=deepcopy(proposal)
 for q,(a,b,v) in zip(sorted(out['tasks'],key=lambda q:q['source']),clocks):
  remove_field(q,'time');q['fields']['time']=[v];add_e(q,text,a,b,'time');q['source_rule_time']='explicit_clause_clock_ownership19'
 return out
