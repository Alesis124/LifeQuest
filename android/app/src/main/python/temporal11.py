"""Conservative spoken-clock corrections for catalog updates; not a full date parser."""
import re
from assistant10 import time_delta,clean,CLOCK
NUM={'una':1,'uno':1,'dos':2,'tres':3,'cuatro':4,'cinco':5,'seis':6,'siete':7,'ocho':8,'nueve':9,'diez':10,'once':11,'doce':12,'trece':13,'catorce':14,'quince':15,'veinte':20,'veinticinco':25}
N=r'\d{1,2}|'+ '|'.join(sorted(NUM,key=len,reverse=True))
PART=r'de la (?:manana|tarde|noche|madrugada)|del mediodia'
MINUS=re.compile(r'\ba las? ('+N+r') menos (cuarto|'+N+r') ('+PART+r')\b')
def number(t):return int(t) if t.isdigit() else NUM[t]
def hour(h,part):
 if not 1<=h<=12:return None
 if part=='del mediodia':return 12 if h==12 else None
 if part.endswith('manana'):return h if h<12 else None
 if part.endswith('madrugada'):return h%12 if h<=6 or h==12 else None
 if part.endswith('tarde'):return h%12+12
 if part.endswith('noche'):return 0 if h==12 else h+12 if h>=6 else None
 return None

def clock_delta11(text):
 n=clean(text)
 if re.search(r'\b(?:no se si|no tengo claro|tal vez|quiza|igual)\b',n):return 'ambiguous',None
 # Explicit replacement of a previously stated clock, not a list of times.
 corr=list(re.finditer(r'[,;]\s*(?:no|perdon|mejor|rectifico)(?:\s*[,;])?\s*(?:mejor\s+)?(?=a las?\s|sobre las?\s|\d{1,2}:\d{2})',n))
 if corr and re.search(r'\ba las?\b|'+CLOCK,n[:corr[-1].start()]):
  tail=n[corr[-1].end():]
  if not re.search(r'\b(?:o|y)\s+(?:a las?\s|\d{1,2}:\d{2})',tail):return clock_delta11(tail)
 # Preserve explicit 24-hour notation rather than silently reinterpret contradictions.
 # 1–12 values with a daypart are intentionally treated as colloquial clock values.
 for m in re.finditer(CLOCK+r'\s+('+PART+r')',n):
  h=int(m.group(1));p=m.group(3)
  if h==0 and not p.endswith(('noche','madrugada')):return 'ambiguous',None
  if h>=13 and (p.endswith(('manana','madrugada')) or p=='del mediodia' or p.endswith('noche') and h<18 or p.endswith('tarde') and h>=21):return 'ambiguous',None
 # Spoken subtraction with explicit daypart; do not assume unknown minutes.
 m=MINUS.search(n)
 if m:
  if len(re.findall(r'\ba las?\b',n))!=1 or re.search(r'\b(?:o|y)\s+(?:de la |a las? )',n):return 'ambiguous',None
  h=hour(number(m.group(1)),m.group(3));minutes=15 if m.group(2)=='cuarto' else number(m.group(2))
  if h is None or not 1<=minutes<=59:return 'ambiguous',None
  total=(h*60-minutes)%1440;return 'time',f'{total//60:02d}:{total%60:02d}'
 if re.search(r'\ba las?\s+[^,.]{0,40}\bmenos\b',n) and not re.search(r'\bmenos cuarto\b',n):return 'ambiguous',None
 return time_delta(text)
