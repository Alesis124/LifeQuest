"""Review of semantic disagreement, independent of the selected plan's scoring.
All proposals remain non-confirmable; no persistence or third party models.
"""
import copy,re
from text_features import norm
from scoped import MAYBE,COND,NEG,crop
from hybrid import same,full,explicitly_requested
from planner import overlaps
KEYS=('tasks','habits','pending','preferences','excluded','modifications')

def candidate_review(text,chosen,plans,scoped):
 """Offer alternative readings without silently changing selected tasks or metrics."""
 out=[];selected=[(k,x) for k in KEYS for x in chosen[k]]
 # Use the longest sourced alternative with a full phrase, preserve different state and field values.
 alts=[(k,x,'recuperación contextual') for k in ('tasks','habits','pending') for x in scoped[k]]
 for name,p in plans.items():
  for k in ('tasks','habits','pending'):
   for x in p[k]:alts.append((k,x,name))
 alts.sort(key=lambda t:(len(t[1]['title'].split()),t[1].get('score',0)),reverse=True)
 for k,x,origin in alts:
  if len(out)>=20:break
  title=full(x);words=title.split();src=x['source']
  if not words or title in ('otra vez','eso mismo','lo mismo','me','ir','hacer','ver','esperar','pasar','poner','buscar','comprar','sacar','reclamar','mirar','abrir','cerrar','dormir','estar') or title.startswith(('como ','cómo ','liarnos ')):continue
  if x.get('reference') or x['state']=='reference' or re.match(r'^estar\s+\w+(?:andolo|iendolo|andola|iendola)$',title):continue
  if x.get('score',0)<.70:continue
  related=[(j,y) for j,y in selected if same(x,y)]
  if any(k==j and full(y)==title and all(set(v).issubset(y['fields'].get(f,[])) for f,v in x['fields'].items()) for j,y in related):continue
  if k=='pending' and not related and not x['fields'] and len(words)<3:continue
  if any(same(x,y) for y in out):continue
  if related and k=='pending' and not any(j=='tasks' for j,y in related):continue
  if k=='tasks' and any(j=='excluded' for j,y in related):
   a,b=x['source'];prefix=norm(text[max(0,a-75):a]);
   if re.search(r'\bno (?:me )?(?:quiero que (?:me )?(?:apuntes|pongas|metas|anotes)|apuntes|pongas|metas|anotes|recuerdes)\s+(?:lo de\s+)?$',prefix):continue
  if k=='tasks' and not related and not x['fields'] and not explicitly_requested(text,x) and origin=='recuperación contextual':continue
  r=copy.deepcopy(x);r['alternative_state']=x['state'];r['state']='unresolved';r['alternative_origin']=origin;r['selected_reading']=[{'title':y['title'],'state':y['state'],'fields':y['fields']} for j,y in related];out.append(r)
 return sorted(out,key=lambda r:r['source'][0])

def guard(text,selected,plans):
 """Downgrade firm activity only if alternative models disagree and the same sentence
 expresses uncertainty, and no strong, separate positive command supports it."""
 out=copy.deepcopy(selected)
 for r in list(out['tasks']):
  if r.get('reference'):continue
  a,b=r['source'];l=max([0]+[m.end() for m in re.finditer(r'[.!?;]',text[:a])]);end=next((m.start()+b for m in re.finditer(r'[.!?;]',text[b:])),len(text));prefix=norm(text[max(l,a-120):a]);suffix=norm(text[b:min(end,b+150)]);sentence=prefix+' '+suffix
  if not re.search(MAYBE,sentence):continue
  if explicitly_requested(text,r):continue
  firm_votes=sum(any(same(r,x) for x in p['tasks']) for p in plans.values());doubt_votes=sum(any(same(r,x) for x in p['pending']+p['excluded']) for p in plans.values())
  if firm_votes<=2 and doubt_votes>=2:
   out['tasks'].remove(r);r['state']='possible';out['pending'].append(r);out['review'].append('Modelos en desacuerdo y lenguaje de incertidumbre: '+r['title'])
 out['can_apply']=False;return out
