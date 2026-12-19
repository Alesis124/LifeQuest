"""Own numeric selector of read-only whole-document proposals.
Trained on labeled synthetic documents; never sees expected output in inference.
A separate, unselected scoped recovery is shown as review rather than silently applied.
"""
import re,math,collections
from pathlib import Path
from pack_path import ROOT
import numpy as np
from text_features import norm,tokens
from engine_v3 import propose
from engine_v4 import propose as alternative_plan
from benchmark_massive import key,predfields

MODES=('balanced','narrative','new_model','new_both','new_verifier','old_v4')
CONFIGS={'balanced':('model2.pt','verifier3.npz',propose),'narrative':('model3.pt','verifier3.npz',propose),'new_model':('model4.pt','verifier3.npz',propose),'new_both':('model4.pt','verifier4.npz',propose),'new_verifier':('model3.pt','verifier4.npz',propose),'old_v4':('model2.pt','verifier3.npz',alternative_plan)}
PATTERNS=(r'\b(?:no|ni|tampoco)\b',r'\b(?:igual|quiza|podria|no se|no tengo claro|a lo mejor)\b',r'\b(?:tengo que|debo|quiero|necesito|apunta|apuntame)\b',r'\b(?:luego|despues|ademas|otra cosa)\b',r'\b(?:mejor|rectifico|perdon|dejalo|dejala)\b',r'\b(?:si|cuando|en cuanto|depende)\b',r'\b(?:todos los dias|cada dia|a diario|cada manana|todas las mananas)\b',r'\b(?:hoy|manana|pasado manana)\b',r'\b(?:otra vez|eso mismo|tercera vez|segunda vez)\b',r'\d{1,2}:\d{2}',r'\b(?:suelo|normalmente|me levanto|me despierto)\b',r'[.!?;]')
KEYS=('tasks','habits','pending','preferences','excluded','modifications')

def plans(text,outputs,vs):
 return {k:fn(text,vs[vp].revise(text,outputs[mp][0],'strict'),outputs[mp][1]) for k,(mp,vp,fn) in CONFIGS.items()}

def signatures(p):return collections.Counter(key(x['title'],predfields(x['fields'])) for x in p['tasks'])
def titles(p):return collections.Counter(norm(x['title']).strip() for x in p['tasks'])
def fv(text,predictions,mode):
 p=predictions[mode];n=norm(text);ts=tokens(text);base=[float(mode==m) for m in MODES]+[math.log1p(len(ts)),len(text)/1000]+[min(20,len(re.findall(q,n))) for q in PATTERNS];base+=[len(p[k]) for k in KEYS];base+=[len(p['review']),len(p['unassigned'])]
 tsks=p['tasks'];base += [sum(len(x['fields']) for x in tsks),sum(len(x.get('evidence',[])) for x in tsks),sum(len(x['fields'].get('time',[]))>1 for x in tsks),sum(len(x['fields'].get('date',[]))>1 for x in tsks),sum(len(x['fields'].get('period',[]))>1 for x in tsks),sum(bool(x.get('reference')) for x in tsks),sum(not x['fields'] for x in tsks),sum(x.get('score',0) for x in tsks)/max(1,len(tsks)),sum(len(x['title'].split()) for x in tsks)/max(1,len(tsks))]
 a=signatures(p);at=titles(p)
 for m in MODES:
  b=signatures(predictions[m]);bt=titles(predictions[m]);over=sum((a&b).values());tover=sum((at&bt).values());base += [len(predictions[m]['tasks']),over,tover,over/max(1,sum(a.values())+sum(b.values())-over),float(a==b),float(at==bt)]
 return np.asarray(base,np.float32)

class Selector:
 def __init__(self,path=None):
  p=np.load(path or ROOT.joinpath('selector.npz'),allow_pickle=False);self.mean=p['mean'];self.scale=p['scale'];self.w=p['coef'];self.b=float(p['intercept'][0]);self.bias=p['bias']
 def choose(self,text,predictions):
  x=np.stack([fv(text,predictions,m) for m in MODES]);z=((x-self.mean)/self.scale)@self.w+self.b+self.bias;i=int(np.argmax(z));return MODES[i],{m:float(v) for m,v in zip(MODES,z)}
