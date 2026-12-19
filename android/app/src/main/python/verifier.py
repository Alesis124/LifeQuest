"""Independent multi-state verifier, trained on synthetic annotated spans, with portable numeric weights."""
import argparse,random,re,json,time,math
from functools import lru_cache
from pathlib import Path
from pack_path import ROOT
import numpy as np
from text_features import tokens,norm,h
@lru_cache(maxsize=180000)
def cached_h(k):return h(k,DIM)
@lru_cache(maxsize=32)
def cached_tokens(t):return tokens(t)
from corpus import STATES,ACTS,EXTRA
from corpus2 import sample2
LABELS=['invalid']+STATES
DIM=32768

def vector(t,a,b):
 words=cached_tokens(t);i=next((k for k,(_,s,z) in enumerate(words) if s>=a),len(words));j=next((k for k,(_,s,z) in enumerate(words) if s>=b),len(words));left=[norm(w) for w,_,_ in words[max(0,i-24):i]];right=[norm(w) for w,_,_ in words[j:j+24]];inner=[norm(w) for w,_,_ in words[i:j]];f={'bias':1.,'length':min(len(inner),10)/5}
 for name,seq in [('L',left),('R',right),('I',inner)]:
  for n in (1,2,3):
   for k in range(len(seq)-n+1):
    g=seq[k:k+n];f[name+str(n)+':'+'_'.join(g)]=1.
 for k,w in enumerate(left[-8:][::-1]):f['Lpos'+str(k)+':'+w]=1.
 for k,w in enumerate(right[:8]):f['Rpos'+str(k)+':'+w]=1.
 for k,w in enumerate(inner[:2]):
  for n in (2,3,4):f['suffix'+str(k)+':'+w[-n:]]=1.
 if inner:
  f['first:'+inner[0]]=1.;f['last:'+inner[-1]]=1.;f['verb_inf']=float(bool(re.search(r'(?:ar|er|ir)(?:me|te|se|lo|la|los|las|nos)?$',inner[0])));f['last_function']=float(inner[-1] in 'el la los las un una unos unas de del al a con que y o'.split())
 for name,seq in [('L',left),('R',right)]:
  s=' '.join(seq);f[name+'neg']=float(bool(re.search(r'\b(?:no|ni|tampoco|olvida)\b',s)));f[name+'maybe']=float(bool(re.search(r'\b(?:igual|quiza|tal vez|a lo mejor|podria|no se|no tengo claro)\b',s)))
 out={}
 for k,v in f.items():
  idx=cached_h(k);out[idx]=out.get(idx,0)+v
 return out

def spans(t,y):
 out=[];cur=None
 for i,(_,a,b) in enumerate(tokens(t)):
  k=y[i]
  if not k:cur=None;continue
  state=LABELS[1+(k-1)//2]
  if k%2 or cur is None or cur[2]!=state:cur=[a,b,state];out.append(cur)
  else:cur[1]=b
 return out

def train(n=12000):
 from scipy.sparse import csr_matrix
 from sklearn.linear_model import SGDClassifier
 from sklearn.metrics import f1_score
 r=random.Random(741);data=[];indices=[];indptr=[0];labels=[];st=time.perf_counter();split=0
 def append(t,a,b,k):
  x=vector(t,a,b);indices.extend(x.keys());data.extend(x.values());indptr.append(len(indices));labels.append(LABELS.index(k))
 for i in range(n+1000):
  t,y,_=sample2(r,ACTS[:-12]+EXTRA if i<n else ACTS[-12:],i>=n);ts=tokens(t);gold=spans(t,y);gs={(a,b) for a,b,k in gold}
  for a,b,k in gold:append(t,a,b,k)
  # Explicit malformed action candidates and unrelated fragments.
  for a,b,k in gold:
   inside=[(s,e) for _,s,e in ts if a<=s and e<=b]
   if len(inside)>1 and r.random()<.7:
    aa,bb=r.choice([(inside[0][0],inside[-2][1]),(inside[1][0],inside[-1][1])]);append(t,aa,bb,'invalid')
  for _ in range(max(1,len(gold))):
   j=r.randrange(len(ts));last=min(len(ts)-1,j+r.randrange(0,4));a,b=ts[j][1],ts[last][2]
   if (a,b) not in gs:append(t,a,b,'invalid')
  if i==n-1:split=len(labels)
 x=csr_matrix((np.asarray(data,np.float32),np.asarray(indices,np.int32),np.asarray(indptr,np.int32)),shape=(len(labels),DIM));ys=np.asarray(labels);clf=SGDClassifier(loss='log_loss',alpha=.00003,max_iter=30,tol=1e-4,random_state=741,average=True,n_jobs=2);clf.fit(x[:split],ys[:split]);pred=clf.predict(x[split:]);np.savez_compressed('verifier.npz',coef=clf.coef_.astype(np.float32),intercept=clf.intercept_.astype(np.float32),classes=clf.classes_);report={'documents_train':n,'documents_validation':1000,'candidates_train':split,'candidates_validation':len(labels)-split,'macro_f1':float(f1_score(ys[split:],pred,average='macro')),'seconds':time.perf_counter()-st};Path('verifier.json').write_text(json.dumps(report,indent=2));print(report,flush=True)
class Verifier:
 def __init__(self,path=None):
  p=np.load(path or ROOT.joinpath('verifier.npz'),allow_pickle=False);self.w=p['coef'];self.b=p['intercept'];self.classes=p['classes']
 def classify(self,text,a):
  v=vector(text,a['start'],a['end']);ix=list(v);z=self.w[:,ix]@np.asarray(list(v.values()),np.float32)+self.b;pr=1/(1+np.exp(-np.clip(z,-40,40)));pr=pr/pr.sum();return {LABELS[int(k)]:float(x) for k,x in zip(self.classes,pr)}
 def revise(self,text,es,mode):
  out=[]
  for a in es:
   p=self.classify(text,a);state=max(p,key=p.get);b=dict(a);b['verifier_state']=state;b['verifier_score']=p[state]
   if state=='invalid' and p[state]>.40:continue
   if mode=='relabel' and state!='invalid' and p[state]>.52:b['state']=state
   if mode=='strict' and a['state']=='firm' and (state!='firm' or p['firm']<.45):b['state']=state if state not in ('invalid','firm') else 'possible'
   out.append(b)
  return out
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--n',type=int,default=12000);a=p.parse_args();train(a.n)
