"""Development-only local anaphora and correction resolution. No model changes."""
import re,copy
from scope_next import apply as prior
from discourse_next import sent_bounds,set_field,times_in,source_start,STOP,DAY
from discourse_dev import rows,record,add_e,remove_field,move,clean_range,overlaps,KEYS
from reference_next import inf,attach
from scoped import fold_offsets
from engine_v2 import temporal_fields,value
from text_features import norm

def apply(t,base):
 p=prior(t,base);n=fold_offsets(t);ts=temporal_fields(t)
 for r in list(p['tasks'])+list(p['habits']):
  a,b=r['source'];l,u=sent_bounds(n,a,b);f=r['fields'];ev=[e for e in r['evidence'] if e['field']=='time']
  if len(ev)==1 and len(f.get('time',[]))==1:
   x,y=ev[0]['source'];m=re.match(r'\s+de la (manana|tarde|noche|madrugada)\s*,\s*(?:no|perdon|rectifico)\s*,?\s*(?:mejor\s+)?de la (manana|tarde|noche|madrugada)\b',n[y:u])
   if m and not re.search(r'\b(?:o|quizas?|igual|no se|tal vez)\b',n[y+m.end():u]):
    v=value({'type':'TIME','text':ev[0]['text']});h=int(v[:2]) if v else -1;period=m.group(2)
    if 1<=h<=12 and not (h==12 and period=='manana'):
     hh=h%12+(12 if period in ('tarde','noche') and h!=12 else 0)
     if h==12 and period=='tarde':hh=12
     r.setdefault('discarded_schedule',[]).extend(e for e in r['evidence'] if e['field']=='period');f['time']=[f'{hh:02d}'+v[2:]]
     x2,y2=y+m.start(2),y+m.end(2);x2=n.rfind('de la ',y,x2)+0;set_field(r,t,'period',t[x2:y2],x2,y2);add_e(r,t,y,y+m.end(),'correction')
  # One preceding activity, date replacement explicitly retaining its time.
  if len(f.get('time',[]))==1 and len(f.get('date',[]))==1 and len([q for q in rows(p) if l<=q['source'][0]<u])==1:
   m=re.match(r'\s*[.!?;]\s*(?:(?:espera|perdon|rectifico|no)\s*,?\s*)?mejor\s+((?:el (?:'+DAY+r')|hoy|manana|pasado manana))\s+a (?:esa|la) misma hora\b',n[u:])
   if m and not re.search(r'\b(?:no lo tengo claro|no se|no cambies|no (?:la|lo) cambies|no modifiques|quizas?|igual|tal vez)\b',n[u+m.end():min(len(n),u+m.end()+100)]):
    x,y=u+m.start(1),u+m.end(1);r.setdefault('discarded_schedule',[]).extend(e for e in r['evidence'] if e['field']=='date');set_field(r,t,'date',t[x:y],x,y)
 # Remove a duplicate clitic only when its schedule is already attached to one explicit antecedent.
 for r in list(p['tasks']):
  if norm(r['title']) not in ('hacerlo','hacerla','hacerlos','hacerlas'):continue
  a,b=r['source'];targets=[q for q in p['tasks'] if q is not r and q['source'][1]<a and any(e['field']=='duration_exclusion' for e in q['evidence']) and any(e['field']=='intent' and e['source'][0]<=a<e['source'][1] for e in q['evidence']) and q['fields']==r['fields']]
  if len(targets)==1:p['tasks'].remove(r);add_e(targets[0],t,a,b,'reference')
 # A concession about outside information does not cancel an explicitly affirmed commitment.
 for r in list(p['pending']):
  if r['state']!='possible' or r.get('condition') or r.get('not_user_task'):continue
  a,b=r['source'];l,u=sent_bounds(n,a,b)
  if not re.search(r'\b(?:tengo que|debo|necesito|quiero)\s*$',n[l:a]):continue
  if re.search(r'\b(?:igual|quizas?|a lo mejor|no se si|no tengo claro)\b',n[l:a]):continue
  if not re.search(r'\baunque no (?:sepa|sepamos)\b',n[b:u]):continue
  m=re.match(r'\s*[.!?]\s*eso si (?:es seguro|es fijo|lo hare)\b',n[u:])
  if m and re.match(r'\s*(?:[.!?;]|$)',n[u+m.end():]):move(p,r,'tasks','firm');add_e(r,t,u+1,u+m.end(),'intent')
 # A repeated literal activity with two explicit times is two distinct instances, not one conflict.
 for r in list(p['tasks']):
  a,b=r['source'];l,u=sent_bounds(n,a,b);f=r['fields'];ev=sorted([e for e in r['evidence'] if e['field']=='time'],key=lambda x:x['source'][0])
  if len(ev)!=2 or len(f.get('time',[]))!=2 or len(set(f['time']))!=2:continue
  m=re.search(r'\by (?:tambien\s+)?('+re.escape(n[a:b])+r')\s+a las\b',n[b:u]);
  if not m:continue
  x,y=b+m.start(1),b+m.end(1)
  if not ev[0]['source'][0]<x<ev[1]['source'][0] or any(overlaps(x,y,q) for q in rows(p) if q is not r):continue
  if not any(x<=e['start']<y and e['state']=='firm' and e['score']>=.70 for e in p.get('raw',[])):continue
  if any(k not in ('time',) for k in f):continue
  q=record(t,x,y,'firm',source_rule='distinct_repeated_activity');v1,v2=f['time'];set_field(r,t,'time',v1,*ev[0]['source']);set_field(q,t,'time',v2,*ev[1]['source']);p['tasks'].append(q)
 # Recover nominally introduced pending obligation only with explicit first-person anaphoric confirmation.
 for m in re.finditer(r'\btengo pendiente (?:lo de\s+)?([a-z]+)\b',n):
  a=m.start(1);l,u=sent_bounds(n,a,m.end());tail=n[m.end():u]
  if not inf(m.group(1)) or not re.search(r'\beso lo (?:tengo que|debo) hacer\s+(?:seguro|sin falta|si o si)\b',tail):continue
  if re.search(r'\b(?:no|igual|quizas?|a lo mejor)\s*$',n[l:m.start()]):continue
  stop=STOP.search(n,m.end(),u);b=stop.start() if stop else u;a,b=clean_range(t,a,b)
  if not 2<=len(n[a:b].split())<=12 or any(overlaps(a,b,q) for q in rows(p)):continue
  if not any(a<=e['start']<b and e['state'] in ('firm','modify','possible') and e['score']>=.55 for e in p.get('raw',[])):continue
  r=record(t,a,b,'firm',source_rule='confirmed_pending_reference');r['schedule_unresolved']=True;add_e(r,t,m.start(),a,'intent');p['tasks'].append(r)
 for k in KEYS:p[k].sort(key=source_start)
 p['can_apply']=False
 return p
