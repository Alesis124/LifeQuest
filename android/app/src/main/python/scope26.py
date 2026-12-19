"""Conservative discourse links: preserve the original activities and uncertainty.
Links are advisory; never promote an item, change an ID or set a calendar time.
"""
from copy import deepcopy
import re
from scoped import fold_offsets

def refine(text,proposal):
 p=deepcopy(proposal);n=fold_offsets(text)
 # Coordinated activities within the same conditional event share a decision,
 # only when the previous layer explicitly linked their source spans.
 pending=sorted(p.get('pending',[]),key=lambda q:q['source'][0])
 for a,b in zip(pending,pending[1:]):
  if a.get('state')!=b.get('state') or a.get('state')!='conditional':continue
  if not a.get('condition') or a['condition']!=b.get('condition'):continue
  if a.get('condition_source')!=b.get('condition_source') or not a.get('condition_source'):continue
  if b['source'] not in a.get('related_condition_sources',[]) or a['source'] not in b.get('related_condition_sources',[]):continue
  if not re.fullmatch(r'\s*(?:y|e)\s*',n[a['source'][1]:b['source'][0]]):continue
  if any(a['fields'].get(k) and b['fields'].get(k) and a['fields'][k]!=b['fields'][k] for k in set(a['fields'])|set(b['fields'])):continue
  if a.get('alternatives') or b.get('alternatives'):continue
  link={'members':[a['source'],b['source']],'kind':'shared_condition','requires_confirmation':True}
  a['activity_link']=deepcopy(link);b['activity_link']=deepcopy(link)
 # A communication method offered as an alternative to deferring a conversation
 # is not an unrelated firm action. Preserve separate records and link their purpose.
 for a,b in zip(pending,pending[1:]):
  if a.get('state')!='possible' or b.get('state')!='possible':continue
  if a.get('activity_link') or b.get('activity_link'):continue
  if not re.match(r'^(?:hablar|comentar|consultar|contactar|conversar|tratar)\b',fold_offsets(a['title'])):continue
  if not re.fullmatch(r'(?:hacer|realizar) (?:una |la )?(?:video)?llamada',fold_offsets(b['title'])):continue
  gap=n[a['source'][1]:b['source'][0]]
  if not re.fullmatch(r'\s*[,;]?\s*(?:pero\s+)?no se si\s+(?:merece la pena|conviene|es mejor|vale la pena)\s*',gap):continue
  if not any(re.match(r'^(?:dejarlo|aplazarlo|posponerlo|esperar)\b',fold_offsets(v['text'])) for v in b.get('alternatives',[])):continue
  if a.get('fields') or b.get('fields') or a.get('condition') or b.get('condition'):continue
  link={'members':[a['source'],b['source']],'kind':'communication_method','requires_confirmation':True}
  a['activity_link']=deepcopy(link);b['activity_link']=deepcopy(link)
 return p
