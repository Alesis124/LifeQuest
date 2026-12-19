"""Experimental generic slot association. No benchmark-specific task dictionary."""
import re,copy
from planner import temporal,find,PREF,time_value,duration,clean_action,overlaps,span_dist,clause_bounds
from text_features import norm

def propose_v2(text,es):
 ts=temporal(text)
 # Expand the supported written duration vocabulary with explicit spans.
 for m in re.finditer(r'\b(?:hora y media|cuarenta y cinco minutos|quince minutos|un par de horas)\b',text,re.I):
  ts=[t for t in ts if not overlaps(t,{'start':m.start(),'end':m.end()})];ts.append({'type':'DURATION','text':m.group(),'start':m.start(),'end':m.end()})
 ts.sort(key=lambda t:t['start'])
 actions=[x for e in es if (x:=clean_action(e,ts,text)) is not None]
 prefs=find(PREF,text,'PREFERENCE');owners=actions+prefs
 records=[{'title':a['text'],'source':[a['start'],a['end']],'fields':{},'evidence':[]} for a in actions]
 precords=[{'text':a['text'],'source':[a['start'],a['end']],'fields':{}} for a in prefs]
 cuts=clause_bounds(text)
 # Also isolate contrast, speculative transitions and explicit references.
 cuts=sorted(set(cuts+[m.start() for m in re.finditer(r'\b(?:lo de|eso de|igual|quizá|no me|no quiero|no hace falta|olvídate|si me|en teoría|ahora bien|lo que sí|la tercera vez|una tercera vez)\b',text,re.I)]))
 def segment(i):
  import bisect
  return bisect.bisect_right(cuts,i)-1
 def val(t):
  k=t['type'];s=norm(t['text']);v={'hora y media':90,'cuarenta y cinco minutos':45,'quince minutos':15,'un par de horas':120}.get(s)
  if k=='TIME':return time_value(t['text'])
  if k=='DURATION':return v if v is not None else duration(t['text'])
  return t['text']
 def add(rec,t,key=None):
  k=key or t['type'].lower();v=val(t)
  if v is not None and v not in rec['fields'].setdefault(k,[]):rec['fields'][k].append(v)
 un=[];review=[]
 for t in ts:
  cand=[(span_dist(a,t),i,a) for i,a in enumerate(owners) if segment(a['start'])==segment(t['start']) and not overlaps(a,t)]
  if not cand:
   # Explicit correction scope can refer back to the last firm task.
   prev=[(i,a) for i,a in enumerate(actions) if a['end']<=t['start'] and t['start']-a['end']<180]
   if prev:
    i,a=prev[-1];between=norm(text[a['end']:t['start']]);local=norm(text[max(a['end'],t['start']-55):t['start']])
    correction=re.search(r'\b(?:mejor|rectifico|perdon|dejalo|dejala|pasalo|pasala|muevelo|muevela)\b',local)
    if correction and t['type'] in ('TIME','DATE') and not re.search(r'[.!?]\s+\w',local[correction.end():]):
     records[i]['fields'].pop(t['type'].lower(),None);add(records[i],t);continue
   un.append(t['text']);continue
  cand.sort(key=lambda x:x[0]);d,i,a=cand[0]
  if d>85:un.append(t['text']);continue
  rec=records[i] if i<len(actions) else precords[i-len(actions)]
  if t['type']=='TIME' and re.search(r'\bhasta\s+las?\s*$',norm(text[max(0,t['start']-18):t['start']])):add(rec,t,'end_time')
  elif t['type']=='TIME' and 'time' in rec['fields'] and re.search(r'\b(?:mejor|rectifico|perdon)\b',norm(text[max(a['end'],t['start']-40):t['start']])):rec['fields'].pop('time',None);add(rec,t)
  else:add(rec,t)
 # Avoid promoting context to a task; preserve conflicts for explicit review.
 for r in records:
  f=r['fields']
  if len(f.get('time',[]))>1:review.append('Varias horas sin resolver: '+r['title'])
  if len(f.get('date',[]))>1:review.append('Varias fechas sin resolver: '+r['title'])
  if re.search(r'\b(?:algo|cosas)\b',r['title'],re.I):review.append('Actividad vaga: '+r['title'])
 return {'tasks':records,'preferences':precords,'review':review,'unassigned':un,'excluded':[],'can_apply':False,'status':'experimental_review'}
