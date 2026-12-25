"""Three-way snapshot reconciliation. Conflicts preserve both copies by rejecting."""
import json
MISSING=object()
def merge(base, local, remote, path=''):
    if local==remote:return local
    if local==base:return remote
    if remote==base:return local
    if path.startswith('/completions/') and base is MISSING and isinstance(local,dict) and isinstance(remote,dict):
        # Both phones completed the same occurrence. Keep one server timestamp
        # and award experience once when the records otherwise agree.
        if {k:v for k,v in local.items() if k!='at'}=={k:v for k,v in remote.items() if k!='at'}:return remote
    if path.startswith('/checks/') and isinstance(local,list) and isinstance(remote,list) and (base is MISSING or isinstance(base,list)):
        prior=set() if base is MISSING else set(base)
        return sorted((set(local)|set(remote))-(prior-set(local))-(prior-set(remote)))
    # Logros y pases del perfil: la primera vez que aparecen no hay base.
    if path in ('/showcase','/showcase/earned') and base is MISSING:
        base={} if path=='/showcase' else []
    if isinstance(base,dict) and isinstance(local,dict) and isinstance(remote,dict):
        out={}
        for k in sorted(base.keys()|local.keys()|remote.keys()):
            v=merge(base.get(k,MISSING),local.get(k,MISSING),remote.get(k,MISSING),path+'/'+k)
            if v is not MISSING:out[k]=v
        return out
    if path=='/quests' and all(isinstance(x,list) for x in (base,local,remote)):
        return list(merge(*({q['id']:q for q in x} for x in (base,local,remote)),path+'/by_id').values())
    if path in ('/claimed','/passes','/showcase/earned') and all(isinstance(x,list) for x in (base,local,remote)):
        return sorted((set(local)|set(remote))-(set(base)-set(local))-(set(base)-set(remote)))
    raise ValueError('Concurrent edit: '+path)
