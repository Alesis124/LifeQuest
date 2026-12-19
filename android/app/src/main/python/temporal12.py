"""Extend unambiguous time corrections; never inherit AM/PM across alternatives."""
import re
from temporal11 import clock_delta11, N, PART
from assistant10 import clean

def clock_delta12(text):
 n=clean(text)
 # If first clock gives a daypart and the user explicitly corrects only the number,
 # preserve that daypart. Reject competing dayparts, uncertain alternatives or dates.
 m=re.search(r'\ba las? ('+N+r')(?:\s+y\s+(?:media|cuarto))? ('+PART+r')\s*,\s*(?:no|perdon|mejor|rectifico)\s*,?\s*(?:mejor\s+)?(a las? ('+N+r')(?:\s+y\s+(?:media|cuarto))?)$',n)
 if m and not re.search(r'\b(?:o|no se si|quiza|igual)\b',n):
  return clock_delta11(m.group(3)+' '+m.group(2))
 return clock_delta11(text)
