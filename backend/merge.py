"""Three-way snapshot reconciliation. Conflicts preserve both copies by rejecting."""
import json
MISSING=object()
def merge(base, local, remote, path=''):
    if local==remote:return local
    if local==base:return remote
    if remote==base:return local
    if isinstance(base,dict) and isinstance(local,dict) and isinstance(remote,dict):
        out={}
        for k in sorted(base.keys()|local.keys()|remote.keys()):
            v=merge(base.get(k,MISSING),local.get(k,MISSING),remote.get(k,MISSING),path+'/'+k)
            if v is not MISSING:out[k]=v
        return out
    if path=='/quests' and all(isinstance(x,list) for x in (base,local,remote)):
        return list(merge(*({q['id']:q for q in x} for x in (base,local,remote)),path+'/by_id').values())
    if path in ('/claimed','/passes') and all(isinstance(x,list) for x in (base,local,remote)):
        return sorted((set(local)|set(remote))-(set(base)-set(local))-(set(base)-set(remote)))
    raise ValueError('Concurrent edit: '+path)
