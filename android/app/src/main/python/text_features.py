from functools import lru_cache
import re, unicodedata, hashlib
from pathlib import Path
TYPES=['ACTION','NEG_ACTION','PREFERENCE','REFERENCE','TIME','PERIOD','REPEAT','DAYS','DURATION','DATE','CORRECTION']
LABELS=['O']+[p+'-'+t for t in TYPES for p in ('B','I')]
TOKEN=re.compile(r'\d{1,2}:\d{2}|\w+|[^\w\s]',re.UNICODE)
def tokens(text): return [(m.group(),m.start(),m.end()) for m in TOKEN.finditer(text)]
@lru_cache(maxsize=65536)
def norm(w): return ''.join(c for c in unicodedata.normalize('NFD',w.lower()) if unicodedata.category(c)!='Mn')
def h(s,n): return 1+int.from_bytes(hashlib.blake2b(s.encode(),digest_size=4).digest(),'little')%(n-1)
@lru_cache(maxsize=32768)
def features(w):
    w=norm(w); raw='^'+w+'$'; grams=[raw[i:i+3] for i in range(len(raw)-2)]
    return [h(w,4096)]+([h(g,2048) for g in grams][:12]+[0]*12)[:12]
def encode(text): return [features(w) for w,_,_ in tokens(text)]
def decode(text,ids,probs):
    spans=[]; current=None
    for i,((w,a,b),idx) in enumerate(zip(tokens(text),ids)):
        tag=LABELS[idx]
        if tag=='O': current=None; continue
        prefix,kind=tag.split('-',1)
        if prefix=='B' or current is None or current['type']!=kind:
            current={'type':kind,'start':a,'end':b,'text':text[a:b],'score':float(probs[i])}; spans.append(current)
        else:
            current['end']=b; current['text']=text[current['start']:b];current['score']=min(current['score'],float(probs[i]))
    return spans
