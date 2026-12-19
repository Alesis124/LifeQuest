import numpy as np, re, hashlib, unicodedata
from pathlib import Path
from pack_path import ROOT
from functools import lru_cache
LABELS=('accept','reject','defer','other'); DIM=4096
def normalize(t):return ''.join(c for c in unicodedata.normalize('NFKD',t.lower()) if not unicodedata.combining(c))
@lru_cache(maxsize=60000)
def idx(s):return int.from_bytes(hashlib.blake2b(s.encode(),digest_size=4).digest(),'little')%DIM
def features(t):
 w=re.findall(r'\w+|[?¿]',normalize(t));f=np.zeros(DIM,np.float32);s=' '.join(['^']+w+['$'])
 for k in (1,2,3):
  for i in range(len(w)-k+1):f[idx('w'+str(k)+':'+ ' '.join(w[i:i+k]))]+=1
 for k in (3,4,5):
  for i in range(len(s)-k+1):f[idx('c'+s[i:i+k])]+=.45
 return f/max(float(np.linalg.norm(f)),1.)
class Intent13:
 def __init__(self,path=None):
  with np.load(path or ROOT.joinpath('intent13_weights.npz'),allow_pickle=False) as z:self.w={k:z[k] for k in z.files}
 def predict(self,t):
  x=features(t);w=self.w;y=np.maximum(x@w['w1']+w['b1'],0)@w['w2']+w['b2'];y=np.exp(y-y.max());p=y/y.sum();i=int(p.argmax());return LABELS[i],float(p[i]),{k:float(v) for k,v in zip(LABELS,p)}
@lru_cache(maxsize=1)
def model():return Intent13()
