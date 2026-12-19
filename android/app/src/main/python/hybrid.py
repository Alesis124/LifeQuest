"""Conservative fusion of two independently trained LifeQuest checkpoints and scoped recovery.
Rules do not promote unsupported activities to firm tasks; uncertain items remain inspectable.
"""
import re,copy
from text_features import norm
from planner import overlaps
from scoped import FIRM,NEG,MAYBE,COND,crop
from engine_v2 import temporal_fields

KEYS=('tasks','habits','pending','preferences','excluded','modifications')

def same(a,b):
 sa,sb=a['source'],b['source']
 return max(sa[0],sb[0])<min(sa[1],sb[1]) and (not a.get('reference') or bool(b.get('reference'))) and (not b.get('reference') or bool(a.get('reference')))
def full(a):return norm(a['title']).strip(' ,.;:')
def same_title(a,b):return same(a,b) and full(a)==full(b)
def near(text,r):
 a,b=r['source'];l,rgt=crop(text,a,b);return norm(text[l:a]),norm(text[b:rgt])
def explicitly_requested(text,r):
 # A marker immediately before the action supports intent, not just a distant nearby word.
 left,right=near(text,r);m=list(re.finditer(FIRM,left))
 if not m:return False
 if len(left[m[-1].end():].split())>5:return False
 if re.search(NEG+'|'+MAYBE+'|'+COND,left+' '+right):return False
 # Full sentence may have uncertainty before the instruction (e.g. "a ver si tengo que").
 a,b=r['source'];start=max([0]+[x.end() for x in re.finditer(r'[.!?;]',text[:a])]);prefix=norm(text[max(start,a-100):a]);
 if re.search(r'\b(?:a ver si|no se si|igual|a lo mejor|quiza|no tengo claro)\b',prefix):return False
 return True

def clean_fields(r,text):
 r=copy.deepcopy(r);f=r['fields'];ev=r.get('evidence',[])
 # Never claim relative tomorrow where the only evidence is a phrase meaning morning.
 dates=[]
 for x in ev:
  if x['field']!='date':continue
  a,b=x['source'];p=norm(text[max(0,a-24):a]);v=norm(x['text']);
  if v=='manana' and re.search(r'\b(?:por|de|toda|durante|en|a|esta|cada|la|las)\s+(?:la\s+)?$',p) and re.search(r'\b(?:por la|de la|toda la|durante la|en la|a la)\s*$',p):dates.append(x['text'])
 if dates:
  f['date']=[x for x in f.get('date',[]) if x not in dates]
  if not f['date']:f.pop('date')
  r['evidence']=[x for x in ev if not (x['field']=='date' and x['text'] in dates)]
 return r

def conflict(r):
 f=r['fields'];return len(f.get('time',[]))>1 or len(f.get('date',[]))>1 or len(f.get('period',[]))>1

def fuse(text,a,b,c):
 out=copy.deepcopy(a);out['review']=list(a['review']);out['unassigned']=list(a['unassigned']);out['tasks']=[clean_fields(x,text) for x in out['tasks']]
 # Keep the existing firm decision, but repair a conflicting field using the same evidence anchor.
 for i,x in enumerate(out['tasks']):
  match=[y for y in c['tasks'] if same(x,y) and (full(y).startswith(full(x)) or full(y)==full(x))]
  if len(match)==1:
   y=match[0]
   if conflict(x) and not conflict(y) and y['fields'].get('time') and x['fields'].get('time') and set(y['fields']['time']).issubset(x['fields']['time']):
    out['tasks'][i]=copy.deepcopy(y)
   elif x.get('reference') and y.get('reference') and x['fields'].get('time_window')==y['fields'].get('time_window') and x['fields'].get('time_window') and len(x['fields'].get('period',[]))>1 and len(y['fields'].get('period',[]))==1:
    out['tasks'][i]=copy.deepcopy(y)
   # Complete truncated source titles only with a shared explicit command and unchanged attributes.
   elif full(y).startswith(full(x)+' ') and y['fields']==x['fields'] and explicitly_requested(text,y):out['tasks'][i]=copy.deepcopy(y)
 # Recover a missing task only with strong direct linguistic evidence or agreement of independent checkpoints.
 for y in c['tasks']:
  if any(same(x,y) for x in out['tasks']):continue
  supported=any(same_title(x,y) for x in b['tasks'])
  if y.get('reference'):continue
  if any(same(x,y) for x in a['excluded']+a['preferences']):continue
  if explicitly_requested(text,y) and not conflict(y) and (supported or y.get('score',0)>.94):
   out['tasks'].append(copy.deepcopy(y))
  elif supported and not conflict(y) and not any(same(x,y) for x in a['pending']+a['habits']):
   # A single checkpoint plus scoped repair is still a hypothesis, not a firm order.
   pass
 # Recover a habit if the local scope supports it; never automatically turn it into a task.
 for k in ('habits','pending','preferences','excluded','modifications'):
  for y in c[k]:
   if any(same(x,y) for z in KEYS for x in out[z]):continue
   if k=='habits' and y.get('score',0)<.85:continue
   if k=='preferences' and not y['fields']:continue
   if k in ('habits','pending') and not y['fields'] and len(y['title'].split())==1:continue
   out[k].append(copy.deepcopy(y))
 # Repair a locally excluded habit only when no explicit negation in its own scope; keep it non-firm.
 for y in c['habits']:
  for x in list(out['excluded']):
   if same(x,y):
    left,right=near(text,y)
    if not re.search(NEG+'|'+MAYBE,left+' '+right):
     out['excluded'].remove(x);out['habits'].append(copy.deepcopy(y))
 # Expose candidate activities not supported enough to be firm as review, without silently discarding them.
 for y in c['tasks']:
  if not any(same(x,y) for z in KEYS for x in out[z]):
   z=copy.deepcopy(y);z['state']='unresolved';out['pending'].append(z)
 # Keep all task hypotheses source-ordered; fields never saved automatically.
 for k in KEYS:out[k].sort(key=lambda x:x['source'][0])
 out['can_apply']=False;out['status']='experimental_review';return out
