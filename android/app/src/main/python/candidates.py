"""General Spanish candidate lattice; learned verifier chooses spans and states.
No fixed task titles, no matching benchmark templates, no persistence.
"""
import re,bisect
from text_features import norm,tokens
from engine import temporal_fields
INF=re.compile(r'^[a-záéíóúñü]{2,}(?:ar|er|ir)(?:me|te|se|lo|la|los|las|nos)?$',re.I)
# Function words with infinitive-looking endings, plus discourse verbs frequently used metalinguistically.
NONVERBS=set('lugar celular hogar taller lunar popular particular regular similar cualquier mujer ayer ayer comer? decir? mejor peor mayor menor alrededor exterior interior entender? saber? ser estar haber tener poder querer deber ver hacer'.replace('?','').split())
# Do not exclude ordinary verbs except when used as auxiliaries. "hacer" is valid with an object.
NONVERBS-=set('hacer ver decir entender saber comer tener querer deber poder estar ser'.split())
ENDWORDS=set('el la los las un una unos unas de del al a con que y o por para en mi mis su sus ese esa eso este esta estos estas'.split())
STOP=set('pero aunque porque pues entonces luego además vale eh bueno digamos claro osea todavía tampoco igual quizá quizás mientras cuando donde hasta durante sobre después antes mañana hoy ayer a diario todos cada'.split())
STOP.discard("a")
DISCOURSE=re.compile(r'\b(?:no me|no lo|no la|no quiero|no hace falta|no necesito|lo que sí|lo que si|lo único|lo unico|lo de|eso de|eso no|es que|que me|que no|y luego|y después|y tambien|y también|me toca|tengo que|debo|quiero|me gustaría|necesito|apunta|apúntame|ponme|sin falta|sin repetir|en plan|en fin|otra cosa|un rato|con calma|eso fijo|eso solo|eso sí)\b',re.I)
PREFIX=re.compile(r'\b(?:tengo que|tendré que|debo|debería|quiero|necesito|me toca|hay que|apunta(?:me)?|apúnta(?:me)?|anota(?:me)?|recuerda(?:me)?|recuérda(?:me)?|me gustaría|me interesa|voy a|me pongo a|puedo|podría|pasar a|pensado|idea de|pendiente|se me ocurre|me da por|no me apuntes|no lo pongas|no necesito que me pongas|no hace falta que me recuerdes|lo de|eso de)\s+(?:lo de\s+|digamos\s+|también\s+)?$',re.I)

def expand(text,es,bc,verifier,mode='lattice'):
 ts=tokens(text);ws=[norm(w) for w,_,_ in ts];positions=[a for _,a,b in ts];times=temporal_fields(text);stops={bisect.bisect_left(positions,x['start']) for x in times};cuts=set(bisect.bisect_left(positions,m.start()) for m in DISCOURSE.finditer(text));out=[];occupied=[];by={}
 for e in es:
  i=bisect.bisect_left(positions,e['start']);j=bisect.bisect_left(positions,e['end']);by.setdefault(i,[]).append((j,e))
 starts=set(by)
 if mode in ('lattice','consensus_lattice'):
  for i,w in enumerate(ws):
   if INF.fullmatch(w) and w not in NONVERBS and (PREFIX.search(text[max(0,positions[i]-100):positions[i]]) or any(0<=i-x<=1 for x in by)):
    starts.add(i)
 for i in sorted(starts):
  if i>=len(ts) or i in stops:continue
  orig=by.get(i,[]);w=ws[i];isverb=bool(INF.fullmatch(w) and w not in NONVERBS);origbest=max(orig,key=lambda z:z[1]['score'])[1] if orig else None
  # Non-infinitive candidates are kept for habit, personal context and references,
  # but require verifier support if the network claims they are firm tasks.
  ends={j for j,e in orig}
  if isverb:
   maxend=min(len(ts),i+10)
   for j in range(i+1,maxend+1):
    if j>i+1 and (j-1 in stops or j-1 in cuts or ws[j-1] in STOP or re.fullmatch(r'[^\w]+',ws[j-1])):break
    if j>i+1 and INF.fullmatch(ws[j-1]) and ws[j-2] in ('y','o'):break
    if ws[j-1] not in ENDWORDS:ends.add(j)
   # Prefer candidates ending before new discourse, time or punctuation.
  candidates=[]
  for j in ends:
   if not i<j<=len(ts) or j-i>20:continue
   if ws[j-1] in ENDWORDS:continue
   a,b=ts[i][1],ts[j-1][2];cand={'start':a,'end':b,'text':text[a:b],'state':origbest['state'] if origbest else 'possible','score':origbest['score'] if origbest else .7}
   prob=verifier.classify(text,cand);state=max((k for k in prob if k!='invalid'),key=prob.get);quality=1-prob['invalid'];confidence=prob[state];
   if quality<.45 or confidence<.22:continue
   if mode.startswith('consensus') and state=='firm' and (not origbest or origbest['state']!='firm'):
    # Allow a high-confidence explicit instruction, but preserve disagreement for review.
    if confidence<.80 or not PREFIX.search(text[max(0,a-100):a]):state='possible'
   if state=='firm' and not isverb and (not origbest or origbest['state']!='firm' or confidence<.68):state='possible'
   # Do not silently interpret a noun-only span as a firm action.
   if state=='firm' and not isverb and origbest and origbest['state']=='firm' and confidence<.78:state='possible'
   bonus=.06 if j in {x[0] for x in orig} else 0
   # Incomplete endings with following complement should be penalized.
   if j<len(ws) and ws[j] in ('de','del','al') and j not in stops:bonus-=.08
   candidates.append((quality+confidence*.65+bonus,j,{**cand,'state':state,'score':max(.51,confidence),'verifier_state':state,'verifier_score':confidence,'validity':quality}))
  if not candidates:continue
  _,j,best=max(candidates,key=lambda x:x[0]);out.append(best)
 # Merge overlapping predictions, favor complete, well-supported candidates.
 ranked=sorted(out,key=lambda a:(a.get('validity',0)*a.get('verifier_score',0),a['end']-a['start']),reverse=True);selected=[]
 for a in ranked:
  if not any(a['start']<b['end'] and b['start']<a['end'] for b in selected):selected.append(a)
 return sorted(selected,key=lambda a:a['start'])
