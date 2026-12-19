"""Opt-in JSON session file. Does not access LifeQuest database, network or credentials."""
import json,os,tempfile
from pathlib import Path
from copy import deepcopy
MAX_BYTES=16*1024*1024
STATUSES={'draft','confirmed','pending','habit','context','cancelled'}
FORMAT='lifequest-dialogue-experimental-8'

def _index(mapping):
 if not isinstance(mapping,dict):raise ValueError('Índice de sesión inválido')
 return {int(k):v for k,v in mapping.items()}

def _snapshot(raw):
 if not isinstance(raw,dict):raise ValueError('Borrador inválido')
 items=_index(raw['items']);next_id=raw['next_id'];focus=raw['focus']
 if not isinstance(next_id,int) or next_id<=max(items,default=0):raise ValueError('IDs inválidos')
 if focus is not None and focus not in items:raise ValueError('Referencia de foco inválida')
 for i,x in items.items():
  if i<1 or x.get('id')!=i or not isinstance(x.get('title'),str) or x.get('status') not in STATUSES or not isinstance(x.get('fields'),dict) or not isinstance(x.get('changes'),list):raise ValueError('Actividad inválida')
 return {'items':items,'next_id':next_id,'focus':focus}

def save(d,path):
 p=Path(path);p.parent.mkdir(parents=True,exist_ok=True)
 if p.exists():
  # Refuse to overwrite non-session files even if caller selects a wrong path.
  if p.stat().st_size>MAX_BYTES:raise ValueError('Archivo de sesión demasiado grande')
  try: old=json.loads(p.read_text(encoding='utf-8'))
  except (ValueError,OSError) as exc:raise ValueError('No se sobrescribe un archivo ajeno al laboratorio') from exc
  if not isinstance(old,dict) or old.get('format')!=FORMAT:raise ValueError('No se sobrescribe un archivo ajeno al laboratorio')
 payload={'format':FORMAT,'snapshot':d.snapshot(),'turn':d.turn,'turns':d.turns,'history':d.history,'waiting':d.waiting}
 content=json.dumps(payload,ensure_ascii=False,indent=2).encode('utf-8')
 if len(content)>MAX_BYTES:raise ValueError('Sesión demasiado grande; no se ha escrito')
 fd,tmp=tempfile.mkstemp(prefix='.lifequest-dialogue-',dir=str(p.parent))
 try:
  with os.fdopen(fd,'wb') as f:f.write(content);f.flush();os.fsync(f.fileno())
  os.replace(tmp,p)
 finally:
  if os.path.exists(tmp):os.unlink(tmp)

def load(d,path):
 p=Path(path)
 if p.stat().st_size>MAX_BYTES:raise ValueError('Archivo de sesión demasiado grande')
 raw=json.loads(p.read_text(encoding='utf-8'))
 if not isinstance(raw,dict) or raw.get('format')!=FORMAT:raise ValueError('Formato de sesión desconocido')
 s=_snapshot(raw['snapshot']);turn=raw['turn'];turns=_index(raw['turns']);history=[_snapshot(x) for x in raw['history']];w=raw['waiting']
 if not isinstance(turn,int) or turn<0 or set(turns)!=set(range(1,turn+1)) or any(not isinstance(v,str) for v in turns.values()):raise ValueError('Historial de mensajes inválido')
 if w is not None and (not isinstance(w,dict) or w.get('act') not in ('edit','cancel','restore','confirm') or any(i not in s['items'] for i in w.get('ids',[]))):raise ValueError('Aclaración inválida')
 for snap in [s]+history:
  for x in snap['items'].values():
   if x.get('origin_turn') not in turns or x.get('last_turn') not in turns or any(c.get('turn') not in turns for c in x['changes']):raise ValueError('Referencia de mensaje inválida')
 d.items=s['items'];d.focus=s['focus'];d.next_id=s['next_id'];d.turn=turn;d.turns=turns;d.history=history;d.waiting=w
 return d
