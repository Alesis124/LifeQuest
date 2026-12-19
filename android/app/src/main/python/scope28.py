"""Preserve explicit availability uncertainty for a pending visit or meeting.
Only adjacent, source-backed clauses. Never promotes a possibility or chooses a date.
"""
import re
from copy import deepcopy
from scoped import fold_offsets

VISIT=re.compile(r'^(?:pasar por|ir a ver|visitar|quedar con|reunirme con|ver a|acercarme a casa de)\b')
AVAIL=re.compile(r'\s*,?\s*(?:pero\s+|aunque\s+)?no se si\s+(?P<condition>(?:(?:ella|el|ellos|ellas)\s+)?(?:estara|estaran|esta|estan|podra|podran|puede|pueden)(?:\s+(?:ella|el|ellos|ellas|en casa|disponible[s]?|libre[s]?|atenderme|recibirme|venir))?)\b(?=\s*(?:$|[,.!?;]|o si\b))')

def refine(text,proposal):
    n=fold_offsets(text);p=deepcopy(proposal)
    for r in p.get('pending',[]):
        if r.get('state')!='possible' or r.get('condition') or r.get('alternatives') or not VISIT.match(fold_offsets(r['title'])):continue
        end=r['source'][1];obj=r.get('alternative_object')
        if obj and isinstance(obj.get('source'),list) and obj['source'][0]>=end and re.fullmatch(r'\s+o\s+',n[end:obj['source'][0]]):end=obj['source'][1]
        m=AVAIL.match(n,end)
        if not m:continue
        x,y=m.span('condition')
        # Keep the uncertainty wording verbatim; it is not evidence that the person is available.
        start=n.rfind('no se si',end,x)
        if start<0:continue
        if any(q is not r and q['source'][0]<y and end<q['source'][1] for k in ('tasks','habits','pending','excluded','preferences','modifications') for q in p.get(k,[])):continue
        r['condition']=text[start:y];r['condition_source']=[start,y];r['state']='conditional'
    return p
