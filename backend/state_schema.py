"""Validation shared by incoming and reconciled snapshots."""
import json,re
from datetime import date

def check(ok):
    if not ok: raise ValueError('Invalid state')

def day(v):
    check(isinstance(v,str) and len(v)==10)
    d=date.fromisoformat(v)
    check(d.isoformat()==v and 1900<=d.year<=2200)
    return d

def integer(v,lo,hi):
    check(type(v) is int and lo<=v<=hi)

def strings(v):
    check(isinstance(v,list) and all(isinstance(s,str) for s in v))

def key(k):
    check(isinstance(k,str) and k.count('@')==1)
    name,stamp=k.split('@')
    check(bool(name))
    day(stamp)
    return name,stamp

def validated_json(state):
    raw=json.dumps(state,ensure_ascii=False,allow_nan=False,separators=(',',':'))
    if len(raw.encode('utf8'))>2_000_000:raise OverflowError('Snapshot too large')
    check(isinstance(state,dict) and isinstance(state.get('quests'),list))
    seen=set()
    for q in state['quests']:
        check(isinstance(q,dict))
        i=q.get('id')
        check(isinstance(i,str) and 0<len(i)<=128 and '@' not in i and i not in seen)
        seen.add(i)
        check(isinstance(q.get('title'),str) and 0<len(q['title'].strip())<=512)
        start=day(q.get('start'))
        if q.get('end','')!='': check(day(q['end'])>=start)
        check(q.get('frequency','once') in ('once','repeat','interval'))
        for field in ('time','deadline'):
            v=q.get(field,'')
            check(isinstance(v,str) and (not v or re.fullmatch(r'(?:[01]\d|2[0-3]):[0-5]\d',v)))
        if q.get('time') and q.get('deadline'):check(q['deadline']>=q['time'])
        for field in ('medication','required'):check(type(q.get(field,False)) is bool)
        check(isinstance(q.get('category',''),str))
        for field,maximum in [('weekdays',7),('monthDays',31),('months',12)]:
            v=q.get(field,[])
            check(isinstance(v,list))
            for n in v:integer(n,1,maximum)
            check(len(set(v))==len(v))
        strings(q.get('items',[]))
        integer(q.get('interval',1),1,1000000)
        integer(q.get('xp',25),0,100000)
    check(isinstance(state.get('completions'),dict))
    for k,v in state['completions'].items():
        _,stamp=key(k)
        check(isinstance(v,dict) and v.get('date')==stamp)
        integer(v.get('xp'),0,100000)
    moves=state.get('moved',{})
    checks=state.get('checks',{})
    check(isinstance(moves,dict) and isinstance(checks,dict))
    for k,v in moves.items():
        key(k)
        day(v)
    for k,v in checks.items():
        key(k)
        check(isinstance(v,list))
        for n in v:integer(n,0,100000)
        check(len(set(v))==len(v))
    for field in ('notes','passes','claimed'):strings(state.get(field,[]))
    for v in state.get('claimed',[]):check(re.fullmatch(r'T-?\d+\|[0-8]\|\d{4}(?:–\d\d)?',v))
    check(state.get('frame','default')=='default' or state['frame'] in state.get('claimed',[]))
    integer(state.get('spent',0),0,10**9)
    return raw
