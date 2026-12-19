"""Experimental multi-turn proposal state. No application writes, no external services.
The existing neural Preview extracts new activities; explicit dialogue acts are handled
by a conservative Spanish grammar. Every edit is reversible and source-indexed by turn.
"""
from copy import deepcopy
import re
from text_features import norm, tokens
from engine_v2 import temporal_fields, value
from guards20 import reason as guard20, MESSAGES as GUARD20_MESSAGES

GROUPS=('tasks','habits','pending','preferences')
STOP=set('se le les al final pues pensandolo quiero hacerlo hacerla como esta estan el la los las un una unos unas de del al a en por para con y o que lo me mi mis tu su eso esa ese esta este tarea tareas numero num id sobre quiero tengo hay hacer haz mejor cambia cambiar cambialo cambiala cambiarlo cambiarla pon poner ponlo ponla pasa pasalo pasala mueve muevelo muevela deja dejalo dejala quita quitalo quitala elimina eliminalo eliminala borra borralo borrala cancela cancelalo cancelala recupera recuperalo recuperala restaura restauralo restaurala confirma confirmalo confirmala acepta aceptalo aceptala descarta descartalo descartala solo tambien anterior ultima ultimo primera primero segunda segundo tercera tercero cuarta cuarto hora fecha duracion dia dias mismo misma todas todos hoy manana tarde noche manana lunes martes miercoles jueves viernes sabado domingo'.split())
ORD={'primer':1,'primera':1,'primero':1,'segunda':2,'segundo':2,'tercera':3,'tercero':3,'cuarta':4,'cuarto':4,'quinta':5,'quinto':5}
EDIT=r'\b(?:cambia(?:lo|la|r)?|mueve(?:lo|la)?|mover(?:lo|la)?|pasa(?:lo|la)?|pasar(?:lo|la)?|pon(?:lo|la|le)?|poner(?:lo|la|le)?|deja(?:lo|la)?(?! de )|reprograma(?:lo|la)?|rectifica|mejor|corrige(?:lo|la)?|en vez de)\b'
CANCEL=r'\b(?:cancela(?:lo|la)?|borra(?:lo|la)?|elimina(?:lo|la)?|descarta(?:lo|la)?|quita(?:lo|la|r(?:lo|la)?)?|no (?:me )?(?:lo |la )?(?:apuntes|programes|metas)|olvida(?:lo|la)?)\b'
RESTORE=r'\b(?:recupera(?:lo|la)?|restaura(?:lo|la)?|vuelve a (?:poner|incluir|anadir)(?:lo|la)?)\b'
CONFIRM=r'\b(?:confirma(?:lo|la)?|acepta(?:lo|la)?|aprueba(?:lo|la)?|valida(?:lo|la)?)\b'
ADD=r'^(?:(?:y|vale|bueno|ademas)\s*[, ]+)*(?:anade|agrega|apunta|anota|incluye|tambien tengo que|tambien quiero|tambien debo)\b'
RISK=r'\b(?:me quiero suicidar|quiero suicidarme|me voy a suicidar|voy a suicidarme|quiero quitarme la vida|me quiero quitar la vida)\b'

# Explicit new commands must never be treated as answers to old target questions.
COMMAND_FILL=re.compile(r'^(?:(?:vale|bueno|oye|mira|pues|perdon|espera|rectifico|al final|pensandolo mejor|mejor|por favor|si|no)\b[, ]+)*')
DIRECT_COMMAND=re.compile(r'^(?:cambia(?:lo|la|r)?|modifica(?:lo|la|r)?|mueve(?:lo|la|r)?|pasa(?:lo|la|r)?|pon(?:lo|la|le|er)?|reprograma(?:lo|la|r)?|corrige(?:lo|la)?|cancela(?:lo|la|r)?|borra(?:lo|la|r)?|elimina(?:lo|la|r)?|descarta(?:lo|la|r)?|quita(?:lo|la|r|le)?|recupera(?:lo|la|r)?|restaura(?:lo|la|r)?|confirma(?:lo|la|r)?|acepta(?:lo|la|r)?|aprueba(?:lo|la|r)?|valida(?:lo|la|r)?|anade|agrega|apunta|anota|incluye)\b')
CONDITIONAL_ACTION=re.compile(r'\b(?:si|solo si|siempre que|a menos que|en caso de que|cuando|hasta que|depende de|no se si|tal vez|quiza|igual)\b')

def command_head(n):
 return re.sub(r'^(?:puedes|podrias|me puedes|me podrias|quiero que)\s+', '',COMMAND_FILL.sub('',n.strip(' ¿?¡!.')))

def direct_command(n):
 return DIRECT_COMMAND.match(command_head(n)) is not None

def conditional_command(n):
 # A condition can also precede the command: 'Si llueve, cancela #1'.
 # Require a nonempty condition and punctuation so 'sí, confirma' stays affirmative.
 prefix=re.sub(r'^(?:(?:vale|bueno|oye|mira|pues)[, ]+)*','',n.strip(' ¿?¡!.'))
 lead=re.match(r'^(?:si|solo si|cuando|en caso de que|a menos que|siempre que)\s+[^,;]+[,;]\s*(.+)$',prefix)
 if lead and direct_command(lead[1]):return True
 head=command_head(n);m=DIRECT_COMMAND.match(head)
 if not m or re.match(ADD,head):return False
 return bool(CONDITIONAL_ACTION.search(head[m.end():]))

def new_narrative(n):
 """Long self-descriptions are not edits just because a subordinate clause contains 'mejor'.
 Explicit opening commands and named references still use the existing dialogue parser.
 """
 if len(n.split()) < 40 or re.match(r'^(?:que|como|cuando|cual|cuantas|por que)\b',n):return False
 head=re.sub(r'^(?:(?:oye|mira|bueno|vale|pues|a ver|hola|entonces)\b[, ]*)+', '',n)
 head=re.sub(r'^(?:puedes|podrias|me puedes|me podrias|quiero que)\s+', '',head)
 if re.match(EDIT,head) or re.match(CANCEL,head) or re.match(CONFIRM,head) or re.match(RESTORE,head) or re.match(r'^(?:no|lo de[l]?|la de[l]?|el de[l]?|esa|ese|eso|la tarea|el horario|la primera|la segunda|#|modifica\w*)\b',head):return False
 return bool(re.search(r'\b(?:suelo|normalmente|habitualmente|cada manana|todas las mananas|por las mananas|por las tardes|por las noches|mi rutina|como me organizo|como suelo organizarme)\b',n) or len(re.findall(r'\b(?:tengo que|debo|necesito|quiero|me toca|hay que)\b',n))>=2)

def words(s):
 return {w for w in re.findall(r'[a-z]+',norm(s)) if w not in STOP and len(w)>1}

def split_occurrences(text,row):
 """Split an explicit repeated occurrence, not an ambiguous list of candidate hours."""
 f=row.get('fields',{});ev=sorted([e for e in row.get('evidence',[]) if e['field']=='time'],key=lambda x:x['source'][0]);h=f.get('time',[])
 if len(h)!=2 or len(ev)!=2 or any(k in f for k in ('end_time','time_window','period','duration')):return [row]
 a,b=ev[0]['source'][1],ev[1]['source'][0]
 if a>=b or not re.fullmatch(r'\s*,?\s*y\s+(?:tambien|de nuevo|otra vez)\s+(?:a las?\s*)?',norm(text[a:b])):return [row]
 if any(value({'type':'TIME','text':e['text']})!=v for e,v in zip(ev,h)):return [row]
 out=[]
 for e,v in zip(ev,h):
  q=deepcopy(row);q['fields']['time']=[v];q['evidence']=[x for x in q['evidence'] if x['field']!='time']+[e];out.append(q)
 return out

def schedule(text, start=0):
 """Return proposed field delta and uncertainty. All changes require explicit target."""
 n=norm(text); f={}; ev=[]; clear=[]
 for m in re.finditer(r'\b(?:sin|quita(?:le)?|no (?:le |me )?pongas|borra(?:le)?)\s+(?:la |una |el |un )?(hora|fecha|duracion|frecuencia|repeticion)\b',n):
  clear.append({'hora':'time','fecha':'date','duracion':'duration','frecuencia':'repeat','repeticion':'repeat'}[m.group(1)])
 ts=[e for e in temporal_fields(text) if e['start']>=start]
 # 'al viernes' / bare singular weekday in a reschedule denotes one date, not a recurrence.
 for e in ts:
  if e['type']=='DAYS' and re.fullmatch(r'(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)',norm(e['text'])) and not re.search(r'\b(?:cada|todos los|los)\s*$',n[:e['start']]):
   e['type']='DATE'
 # Preserve only the final explicit correction, not two alternative values.
 corrections=list(re.finditer(r'[,;]\s*(?:no\s*,?\s*(?:espera\s*,?\s*)?|perdon\s*,?|rectifico\s*,?)',n))
 if corrections:
  cut=corrections[-1].end();after=[e for e in ts if e['start']>=cut]
  if after:
   types={e['type'] for e in after};ts=[e for e in ts if e['start']>=cut or e['type'] not in types]
 for e in ts:
  k=e['type'].lower(); v=value(e)
  if v is None or k not in ('time','period','date','days','repeat','duration'):continue
  # 'mañana' in 'de la mañana' is not a new date.
  if k=='date' and norm(str(v))=='manana' and re.search(r'de la\s*$',n[:e['start']]):continue
  if v not in f.setdefault(k,[]):f[k].append(v)
  ev.append({'field':k,'text':e['text'],'source':[e['start'],e['end']]})
 if f.get('time') and len(f['time'])==1 and len(f.get('period',[]))==1:
  h=f['time'][0];hour=int(h[:2]);p=norm(f['period'][0]);
  if 'noche' in p and hour==12:hour=0
  elif ('tarde' in p or 'noche' in p) and 1<=hour<=11:hour+=12
  elif 'manana' in p and hour==12:hour=0
  f['time']=[f'{hour:02d}'+h[2:]]
 if f.get('days') and 'repeat' not in f:f['repeat']=['cada semana']
 if re.search(r'\b(?:solo (?:esta|esa) vez|no (?:quiero que )?(?:se repita|sea recurrente))\b',n):clear+=['repeat','days']
 if 'time' in clear:clear+=['period','end_time','time_window']
 if 'repeat' in clear:clear+=['days']
 uncertain=any(len(f.get(k,[]))>1 for k in ('date','time','duration','period')) or bool(re.search(r'\b(?:no se si|no tengo claro|tal vez|quiza|igual)\b',n))
 return f, list(dict.fromkeys(clear)), ev, uncertain

class Dialogue:
 def __init__(self,analyze):
  self.analyze=analyze;self.items={};self.next_id=1;self.turn=0;self.focus=None;self.history=[];self.waiting=None;self.turns={}
 def snapshot(self):return deepcopy({'items':self.items,'focus':self.focus,'next_id':self.next_id})
 def remember(self):self.history.append(self.snapshot())
 def active(self, statuses=None):return [r for r in self.items.values() if r['status'] in (statuses or {'draft','confirmed','pending','habit','context'})]
 def result(self,kind,message,changed=(),**extra):
  return {'kind':kind,'message':message,'changed':list(changed),'items':deepcopy(list(self.items.values())),'can_apply':False,'turn':self.turn,**extra}
 def targets(self,text,pool,allow_focus=True,qualify=False):
  n=norm(text); ids=[]
  for m in re.finditer(r'(?:#|\b(?:tarea|numero|id)\s+)(\d+)\b',n):ids.append(int(m.group(1)))
  if re.fullmatch(r'\s*\d+\s*',n):ids.append(int(n))
  if ids:
   chosen=[r['id'] for r in pool if r['id'] in ids]
   return chosen if set(chosen)==set(ids) else []
  for o,i in ORD.items():
   if re.search(r'\b(?:la |el |tarea )'+o+r'\b',n):return [pool[i-1]['id']] if i<=len(pool) else []
  if re.search(r'\b(?:la ultima|el ultimo)\b',n):return [pool[-1]['id']] if pool else []
  if re.search(r'\b(?:todas|todos|todo|las dos|los dos|ambas|ambos)\b',n) and not re.search(r'\b(?:todos los|todas las) (?:dias|mananas|tardes|noches|lunes|martes|miercoles|jueves|viernes|sabados|domingos)\b',n):return [r['id'] for r in pool]
  # Ignore time/date/duration words when resolving activity titles.
  stripped=list(text)
  for e in temporal_fields(text):stripped[e['start']:e['end']]=' '*(e['end']-e['start'])
  w=words(''.join(stripped)); matches=[]
  for r in pool:
   title=words(r['title']);over=w&title
   # Limited nominal/verb variant matching, only when no exact overlap.
   if not over:
    # Prefix abbreviations such as 'bici' are accepted only as a unique best match.
    over={a for a in w if any(len(a)>=4 and len(b)>=5 and (b.startswith(a) or (qualify and a[:4]==b[:4] and a.endswith(('ada','ido','ida','ado','acion')) and b.endswith(('ar','er','ir')))) for b in title)}
   if over:matches.append((len(over),len(over)/max(1,len(title)),r['id']))
  if matches:
   best=max((a,b) for a,b,_ in matches);chosen=[i for a,b,i in matches if (a,b)==best]
   if qualify and len(chosen)>1:
    attrs=schedule(text)[0];times=attrs.get('time',[]);periods=attrs.get('period',[])
    if times or periods:
     subset=[i for i in chosen if (not times or any(t in self.items[i]['fields'].get('time',[]) for t in times)) and (not periods or any(norm(p).split()[-1]==norm(q).split()[-1] for p in periods for q in self.items[i]['fields'].get('period',[])))]
     return subset or chosen
   return chosen
  # Explicitly named unknown subjects must not fall through to a pronoun or sole item.
  if qualify and re.search(r'\b(?:la|el) de las?\b',n):
   attrs=schedule(text)[0];times=attrs.get('time',[]);periods=attrs.get('period',[])
   if times or periods:
    selected=[r['id'] for r in pool if (not times or any(t in r['fields'].get('time',[]) for t in times)) and (not periods or any(norm(p).split()[-1]==norm(q).split()[-1] for p in periods for q in r['fields'].get('period',[])))]
    if selected:return selected
  named=re.search(r'\b(?:lo de|la de|el de|la tarea de)\s+([a-z]+)',n)
  if named and named.group(1) not in ('antes','anterior'):return []
  if w-{'vale','bueno','oye','mira','perdon','espera','rectifico','corrige','corrigelo','corrigela','reprograma','reprogramalo','reprogramala','vez','ponle','pensandolo','mejor','hacerlo','hacerla','quiero','hacer','final','pues','bro','eso','antes','ponle','le','les','poner','ponerlo','ponerla','ponerle','bah','repite','repita','repetir','recurrente','sea','vez','solo','mover','moverlo','moverla','pasarlo','pasarla','vuelve','incluir','incluirlo','incluirla','ponerlo','ponerla','anadirlo','anadirla','quitar','quitarlo','quitarla','quitarle','quitale','borrale','repeticion','frecuencia','sin','pongas','apuntes','programes','metas','no','si','despues','antes','sobre','durante','aproximadamente','tipo','actual','anterior','puedes','podrias','favor','porfa','gracias','esa','ese'}:return []
  # When multiple tasks exist, a bare edit is ambiguous unless a target was just selected.
  if allow_focus and self.focus is not None and any(r['id']==self.focus for r in pool):return [self.focus]
  if len(pool)==1:return [pool[0]['id']]
  return []
 def clarify(self,act,text,pool,delta=None):
  self.waiting={'act':act,'text':text,'ids':[r['id'] for r in pool],'delta':delta,'turn':self.turn}
  return self.result('clarify','¿A cuál te refieres? Indica el número o el nombre.',choices=[{'id':r['id'],'title':r['title'],'fields':r['fields']} for r in pool])
 def apply(self,act,ids,delta=None):
  if not ids:return self.result('clarify','No encuentro esa actividad. Indica su nombre o número.')
  if act in ('confirm','edit') and any(self.items[i].get('details',{}).get('clock_choices') for i in ids):
   return self.result('clarify','Indica el nombre o número de la actividad y una hora en formato de 24 horas para resolver la duda.')
  if act=='confirm' and any(self.items[i].get('details',{}).get('suggested_time') for i in ids):
   return self.result('clarify','Hay una hora sin confirmar. Indica una hora explícita antes de aceptar la propuesta.',choices=[{'id':i,'title':self.items[i]['title'],'fields':self.items[i]['fields']} for i in ids if self.items[i].get('details',{}).get('suggested_time')])
  self.remember();self.waiting=None
  for i in ids:
   r=self.items[i]
   if act=='edit':
    fields,clear,ev,uncertain,source_turn=delta
    for k in clear:r['fields'].pop(k,None)
    if 'time' in fields:
     for k in ('end_time','time_window','period'): 
      if k not in fields:r['fields'].pop(k,None)
    for k,v in fields.items():r['fields'][k]=deepcopy(v)
    if len(fields.get('time',[]))==1 or 'time' in clear:r.get('details',{}).pop('suggested_time',None)
    r['changes'].append({'turn':source_turn,'fields':deepcopy(fields),'clear':clear,'evidence':ev})
    if r['status']=='confirmed':r['status']='draft'
   elif act=='cancel':r['previous_status']=r['status'];r['status']='cancelled'
   elif act=='restore':r['status']=r.pop('previous_status','draft');r['status']='draft' if r['status']=='confirmed' else r['status']
   elif act=='confirm':r['status']='confirmed'
   r['last_turn']=self.turn
  self.focus=ids[0] if len(ids)==1 else None
  return self.result(act,{'edit':'He actualizado la propuesta.','cancel':'Retirado del borrador; puedes recuperarlo.','restore':'Recuperado en el borrador.','confirm':'Marcado como aceptado en la simulación; no se ha guardado en LifeQuest.'}[act],ids)
 def handle(self,text):
  self.turn+=1;self.turns[self.turn]=text;n=norm(text).strip();n=re.sub(r'^[¿¡]+|[.?!]+$','',n).strip()
  if not n:return self.result('chat','Dime qué quieres organizar.')
  if re.search(RISK,n):
   self.waiting=None;return self.result('support','No convertiré esto en una tarea. Si expresa cómo te sientes, busca apoyo de alguien cercano; en España puedes llamar al 024 o al 112 ante peligro inmediato.')
  why=guard20(text, bool(self.waiting))
  if why and why!='negative':return self.result('clarify' if why in ('condition','uncertain_selection') else 'chat',GUARD20_MESSAGES[why])
  if re.match(r'^no (?:quiero que |me |lo |la )?(?:cambies|modifiques|muevas|confirmes|borres|canceles|elimines|toques|recuperes|restaures|aceptes|apruebes|valides|descartes|quites|reprogrames|corrijas)\b',n):
   self.waiting=None;return self.result('chat','De acuerdo, mantengo el borrador sin cambios.')
  if why=='negative':
   self.waiting=None;return self.result('chat',GUARD20_MESSAGES[why])
  if re.fullmatch(r'(?:deshaz(?:lo)?|deshacer|anula el ultimo cambio|vuelve atras|undo)',n):
   if not self.history:return self.result('chat','No hay cambios que deshacer.')
   s=self.history.pop();self.items=s['items'];self.focus=s['focus'];self.next_id=max(self.next_id,s['next_id']);self.waiting=None;return self.result('undo','He deshecho el último cambio del borrador.')
  if re.fullmatch(r'(?:que (?:tengo|hay|hemos apuntado|tenemos apuntado)(?: pendiente| para hacer)?|muestra(?:me)? (?:las |mis )?tareas|ver (?:las |mis )?tareas|lista(?: de tareas)?|resumen|que habiamos apuntado|como queda(?: todo)?)',n):return self.result('list','Este es el estado de tu borrador.')
  if re.fullmatch(r'(?:como|que|hola|buenas|gracias|vale|ok|de acuerdo|perfecto|no entiendo|que puedes hacer)',n):return self.result('chat','Puedo mostrar, modificar, retirar o recuperar las propuestas. No guardaré nada automáticamente.')
  if re.fullmatch(r'cuantas tareas (?:tengo|hay|tenemos)(?: pendientes)?',n):
   drafts=self.active({'draft'});confirmed=self.active({'confirmed'});return self.result('chat',f'Tienes {len(drafts)} tareas propuestas y {len(confirmed)} aceptadas en la simulación. No he guardado ninguna en LifeQuest.')
  if re.match(r'^(?:que|como|por que|cuando|cuantas|cuantos|cuales|cual|donde)\b',n) and not re.search(r'\b(?:apunta|anade|agrega|incluye|anota)\b',n) and not (re.match(r'^cuando\s+.{2,110},\s*(?:tengo que|debo|necesito|quiero|me toca|voy a)\s+',n) and '?' not in text and '¿' not in text):
   return self.result('chat','Puedo mostrar el borrador y aclarar sus propuestas. Para consultar las tareas, dime «qué tengo».')
  if conditional_command(n):return self.result('clarify','La instrucción depende de una condición. No he cambiado nada; confirma qué quieres hacer cuando se cumpla.')
  if self.waiting and direct_command(n):self.waiting=None
  if self.waiting:
   w=self.waiting;pool=[self.items[i] for i in w['ids'] if i in self.items];ids=self.targets(text,pool,False,qualify=True)
   if len(ids)==1:return self.apply(w['act'],ids,w['delta'])
   if not re.search(ADD,n) and not re.search(r'\b(?:tengo que|debo|necesito)\b',n):return self.result('clarify','Sigo necesitando saber a qué actividad te refieres.',choices=[{'id':r['id'],'title':r['title'],'fields':r['fields']} for r in pool])
   self.waiting=None
  if new_narrative(n) and not re.search(ADD,n):return self.add_dictation(text,n,False)
  explicit_add=bool(re.search(ADD,n)); f,clear,ev,uncertain=schedule(text)
  # Distinguish an exclusion within a fresh dictation from a dialogue edit.
  start_action=re.match(r'^(?:(?:no|si|y|bah|vale|bueno|oye|mira|pues|bro|eso|al final|pensandolo mejor)\s*[, ]+)*',n).end()
  head=n[start_action:]
  head=re.sub(r'^(?:puedes|podrias|me puedes|me podrias|quiero que)\s+', '',head)
  # Support a target before the edit verb, e.g. 'la del informe de las 9 cámbiala a las 10'.
  target_text=text;edit_match=re.search(EDIT,n)
  # When a user explicitly preserves one item and contrasts a second edit, only parse the latter.
  preserve=re.search(r'\b(?:deja(?:lo|la)? como est[aá]|no (?:lo |la )?cambies)\s*,?\s*pero\s+',n)
  if preserve:
   start_action=preserve.end();head=n[start_action:];edit_match=re.search(EDIT,n[start_action:]);
   if edit_match:edit_match=re.compile(EDIT).search(n,start_action)
   target_text=text[start_action:]
  # A subordinate explicit explanation of inability is not the replacement date.
  reason=re.search(r',\s*(?:que|porque)\s+[^,.!?]{0,40}\bno (?:voy a poder|puedo|podre)\b',n)
  if reason and re.match(EDIT,head):
   target_text=text[:reason.start()];f,clear,ev,uncertain=schedule(target_text)
  if edit_match and re.match(r'^(?:lo de|la de|el de|la del|el del|la tarea|#|la |el )',head) and edit_match.start()>start_action:
   target_text=text[start_action:edit_match.start()];f,clear,ev,uncertain=schedule(text,edit_match.end())
  direct_cancel=bool(re.match(CANCEL,head) or (re.match(r'^(?:lo de antes|lo de[l]? |eso|lo anterior)\b',head) and re.search(CANCEL,n)) or re.search(r'^(?:al final |pues |mira |bueno )*no (?:quiero (?:hacer|tener|programar)|(?:me )?(?:lo |la )?(?:apuntes|programes|metas))\b',n))
  act=None
  restore_decision=bool(re.fullmatch(r'(?:pensandolo mejor\s*,?\s*)?si quiero (?:hacerlo|hacerla|recuperarlo|recuperarla)',n) and self.focus in self.items and self.items[self.focus]['status']=='cancelled')
  fresh=bool(re.match(r'^(?:tengo que|debo|necesito|quiero|me toca|hay que)\b',head)) and not direct_cancel and not restore_decision and not (clear and re.match(r'^no (?:quiero que )?(?:se repita|sea recurrente)\b',n))
  batch_date=bool(re.match(r'^(?:las dos|los dos|ambas|ambos|todas|todos)\s+(?:para|el|a)\b',head) and (f or clear))
  if not explicit_add and not fresh:
   if restore_decision or re.match(RESTORE,head):act='restore'
   elif re.match(CONFIRM,head):act='confirm'
   elif direct_cancel and self.active() and not (clear and re.search(r'\b(?:hora|fecha|duracion|frecuencia)\b',n)):act='cancel'
   elif batch_date or ((re.match(EDIT,head) or re.match(r'^(?:lo de|la de|el de|la tarea|#|la |el )',head) and re.search(EDIT,n)) and (f or clear)) or (clear and (re.match(r'^(?:sin|quita|quitale|no (?:le |me )?pongas|borra|borrale|no (?:quiero que )?(?:se repita|sea recurrente))\b',n) or self.active() and len(tokens(text))<=18)) or (self.active() and re.fullmatch(r'(?:el |este |para el )?(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo|hoy|manana)(?: a (?:esa|la) misma hora)?',head)) or (self.active() and re.match(r'^(?:a las? |sobre las? |durante |por la )',n) and (f or clear) and not re.search(r'\b(?:tengo que|quiero|debo|necesito)\b',n)):act='edit'
  if act:
   pool=self.active({'cancelled'} if act=='restore' else {'draft','confirmed','pending','habit'} if act!='confirm' else {'draft','habit','pending'})
   if act=='confirm' and re.search(r'\b(?:todas|todo|todos)\b',n):pool=[r for r in pool if r['status']=='draft']
   if act=='edit' and uncertain:return self.result('clarify','Hay varias interpretaciones del horario. Dime cuál quieres utilizar; mantengo el borrador sin cambios.')
   if act=='edit' and not (f or clear):return self.result('clarify','¿Qué dato quieres modificar?')
   delta=(f,clear,ev,uncertain,self.turn) if act=='edit' else None
   ids=self.targets(target_text,pool,qualify=act!='edit' or bool(edit_match and edit_match.start()>start_action and re.match(r'^(?:lo de|la de|el de|la del|el del|la tarea|#|la |el )',head)))
   explicit_multi=bool(re.search(r'\b(?:todas|todos|todo|las dos|los dos|ambas|ambos)\b',n) and not re.search(r'\b(?:todos los|todas las) (?:dias|mananas|tardes|noches|lunes|martes|miercoles|jueves|viernes|sabados|domingos)\b',n) or len(re.findall(r'(?:#|\b(?:tarea|numero|id)\s+)(\d+)\b',n))>1)
   if re.search(r'\b(?:las dos|los dos|ambas|ambos)\b',n) and len(ids)!=2:return self.clarify(act,text,pool,delta)
   if len(ids)==1 or (ids and explicit_multi):return self.apply(act,ids,delta)
   if not pool:return self.result('clarify','No hay actividades de ese tipo en el borrador.')
   # Explicit unknown target is not an implicit selection.
   return self.clarify(act,text,[r for r in pool if not ids or r['id'] in ids],delta)
  # Unrecognised follow-up edits never enter the neural planner as new activities.
  if self.active() and (re.search(EDIT,n) or re.search(r'^\s*(?:no,|eso|lo de|la de|el de)\b',n)) and not explicit_add and not re.search(r'\b(?:tengo que|debo|necesito|quiero)\b',n):return self.result('clarify','¿Quieres modificar una propuesta anterior? Indica cuál y qué dato.')
  return self.add_dictation(text,n,explicit_add)
 def add_dictation(self,text,n,explicit_add=False):
  p=self.analyze(text);new=[]
  for group in getattr(self,'group_order',GROUPS):
   for row in p.get(group,[]):
    if group=='pending' and row.get('state')=='reference':continue
    if group=='habits' and explicit_add and not re.search(r'\b(?:suelo|normalmente|cada|todos los|todas las|si|igual|quiza|no)\b',n):
     row=deepcopy(row);row['state']='firm';new.append(('tasks',row));continue
    new.extend((group,q) for q in (split_occurrences(text,row) if group=='tasks' else [row]))
  if not new:return self.result('no_tasks','No he encontrado actividades nuevas.',analysis=p)
  self.remember();self.waiting=None;added=[]
  for group,row in new:
   i=self.next_id;self.next_id+=1
   self.items[i]={'id':i,'title':row['title'],'fields':deepcopy(row['fields']),'status':{'tasks':'draft','habits':'habit','pending':'pending','preferences':'context'}[group],'state':row['state'],'origin_turn':self.turn,'last_turn':self.turn,'source':deepcopy(row.get('source')),'evidence':deepcopy(row.get('evidence',[])),'changes':[],'details':{k:deepcopy(row[k]) for k in ('condition','alternatives','schedule_unresolved','suggested_time','relative_to','sequence_duration','tentative_schedule','completed_occurrence','referent_source','reference','superseded_by','preference_status','tentative_period','tentative_date','alternative_object','activity_link','clock_choices','method_options','linked_sources','alternative_exit','short_clock','unspecified_days','no_fixed_date') if k in row}}
   added.append(i)
  actionable=[i for i in added if self.items[i]['status'] in ('draft','pending','habit')];self.focus=actionable[0] if len(actionable)==1 else None
  return self.result('add','He incorporado las propuestas al borrador de esta conversación.',added,analysis=p)
