"""Recover a literal, ordered start/end pair on an existing activity.
No inference of new tasks, dates, overnight ranges or uncertain commitments.
"""
import re
from copy import deepcopy
from scoped import fold_offsets
from discourse_dev import add_e, remove_field
from ownership19 import DETAILS

CLOCK=r'(?:[01]\d|2[0-3]):[0-5]\d'
PAIR=re.compile(rf'\s+desde\s+(?:las?\s+)?(?P<start>{CLOCK})\s+hasta\s+(?:las?\s+)?(?P<end>{CLOCK})(?![\d:])')
AFTER=re.compile(r'^\s*(?:$|[.;!\n]|,\s*(?:con calma\b|sin prisa\b|luego\b|despues\b|ademas\b)|(?:y\s+)?(?:luego|despues|ademas)\b)')
RISK=re.compile(r'^\s*[,.;! ]*\b(?:si|cuando|aunque|pero|o|no|mejor|rectifico|perdon|salvo|excepto|a menos que)\b')
TRAIL=re.compile(r'^\s*,\s*(?:con calma|sin prisa)\b')


def refine(text, proposal):
    if len(text)>12000 or re.search(r'[¿?"«»“”]',text):
        return proposal
    n=fold_offsets(text);p=deepcopy(proposal)
    all_rows=[r for k in ('tasks','habits','pending','excluded','preferences','modifications') for r in p.get(k,[])]
    for r in p.get('tasks',[]):
        a,b=r['source'];f=r['fields']
        if r.get('state')!='firm' or r['title']!=text[a:b] or any(r.get(k) for k in DETAILS):continue
        m=PAIR.match(n,b)
        if not m or m['start']>=m['end']:continue
        tail=n[m.end():];qualifier=TRAIL.match(tail)
        if qualifier:tail=tail[qualifier.end():]
        if not AFTER.match(tail) or RISK.match(tail):continue
        if f.get('time') not in ([m['start']], [m['start'],m['end']]):continue
        if f.get('end_time') or f.get('time_window') or f.get('period') or f.get('duration'):continue
        x,y=m.span('start');u,v=m.span('end')
        if not any(e['field']=='time' and e['source']==[x,y] for e in r.get('evidence',[])):continue
        if any(e['field']=='time' and e['source'] not in ([x,y],[u,v]) for e in r.get('evidence',[])):continue
        # No other task may own either clock or overlap the range.
        if any(s is not r and (s['source'][0]<v and b<s['source'][1] or any(e['field'] in ('time','end_time','time_window') and e['source'][0]<v and x<e['source'][1] for e in s.get('evidence',[]))) for s in all_rows):continue
        remove_field(r,'time');f['time']=[m['start']];f['end_time']=[m['end']]
        add_e(r,text,x,y,'time');add_e(r,text,u,v,'end_time')
    return p
