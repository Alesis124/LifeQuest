"""LifeQuest AI 0.4.2: local, read-only research console. No external model or network."""
import argparse,json,time,re
from pathlib import Path
from neural import load,predict_hidden
from engine_v2 import propose as baseline
from engine_v3 import propose,STATES_ES
from verifier import Verifier
from candidates import expand
from text_features import tokens,norm
from pack_path import ROOT
MODES={
 'local042':('model2.pt','verifier3.npz','local042'),
 'adaptive':('model2.pt','verifier3.npz','adaptive'),
 'adaptive_guard':('model2.pt','verifier3.npz','adaptive_guard'),
 'new_model':('model4.pt','verifier3.npz','strict'),
 'new_both':('model4.pt','verifier4.npz','strict'),
 'scoped':('model2.pt','verifier3.npz','scoped'),
 'balanced':('model2.pt','verifier3.npz','strict'),
 'narrative':('model3.pt','verifier3.npz','strict'),
 'review':('model2.pt','verifier3.npz','review'),
 'original':('model2.pt','verifier.npz','strict'),
 'narrative_original':('model3.pt','verifier.npz','strict'),
 'repair':('model3.pt','verifier3.npz','consensus'),
 'learned':('model2.pt','verifier.npz','learned'),
 'strict':('model2.pt','verifier.npz','baseline'),
 'plain':('model2.pt',None,'plain'),
}
class Lab:
 def __init__(self,mode='balanced',model=None,alternate_core=None):
  self.mode=mode;mp,vp,self.method=MODES[mode];self.model=load(model or ROOT/mp);self.verifier=Verifier(ROOT/vp) if vp else None;self.linker=None
  if self.method=='scoped':self.second=load(ROOT/'model3.pt')
  if self.method in ('adaptive','adaptive_guard','local042'):
   from selector import Selector
   self.models={'model2.pt':self.model,'model3.pt':load(ROOT/'model3.pt'),'model4.pt':load(alternate_core or ROOT/'model4.pt')};self.verifiers={'verifier3.npz':self.verifier,'verifier4.npz':Verifier(ROOT/'verifier4.npz')};self.selector=Selector(ROOT/'selector.npz')
  if self.method=='learned':
   if model:raise ValueError('La cabeza de relaciones solo es compatible con los pesos originales model2.pt.')
   from linker import Linker
   self.linker=Linker(ROOT/'linker.pt')
 def analyze(self,text):
  if not text.strip():return {'tasks':[],'preferences':[],'pending':[],'habits':[],'modifications':[],'excluded':[],'review':[],'unassigned':[],'can_apply':False,'raw':[],'active':[]}
  if len(tokens(text))>2048:raise ValueError('Texto superior a 2048 tokens léxicos: no se ha truncado ni procesado.')
  es,bc,h=predict_hidden(self.model,[text])[0]
  if self.method in ('adaptive','adaptive_guard','local042'):
   from selector import plans
   from scoped import recover,propose as scoped_propose
   from review041 import candidate_review,guard
   outputs={k:predict_hidden(m,[text])[0] for k,m in self.models.items() if k!='model2.pt'};outputs['model2.pt']=(es,bc,h)
   pp=plans(text,outputs,self.verifiers);key,rank=self.selector.choose(text,pp);p=pp[key];p=guard(text,p,pp) if self.method in ('adaptive_guard','local042') else p
   alt=scoped_propose(text,recover(text,[r[0] for r in outputs.values()],self.verifier),bc)
   if self.method=='local042':
    from repair042 import local_anchors,repair_local,choose
    raw_sets=[r[0] for r in outputs.values()];anchor_sets=[outputs[k][0] for k in ('model2.pt','model3.pt')];local=repair_local(text,scoped_propose(text,local_anchors(text,anchor_sets,self.verifier),bc),raw_sets,p);p,route=choose(text,p,local);p['repair_route']=route;alt=local
   p['review_candidates']=candidate_review(text,p,pp,alt);p['selected_mode']=key;p['raw']=[e for r in outputs.values() for e in r[0]];p['active']=self.verifiers['verifier3.npz'].revise(text,es,'strict');p['mode']=self.mode;return p
  if self.method=='scoped':
   from scoped import recover,propose as scoped_propose
   es2,bc2,h2=predict_hidden(self.second,[text])[0]
   active=recover(text,[es,es2],self.verifier);p=scoped_propose(text,active,bc);p['raw']=es+es2;p['active']=active;p['mode']=self.mode;return p
  if self.method=='plain':active=es
  elif self.method=='consensus':active=expand(text,es,bc,self.verifier,'consensus')
  else:active=self.verifier.revise(text,es,'strict')
  if self.method=='baseline':p=baseline(text,active,bc)
  elif self.method=='learned':p=propose(text,active,bc,self.linker,h,.65)
  elif self.method=='review':p=propose(text,active,bc,retain_raw=es)
  else:p=propose(text,active,bc)
  p['raw']=es;p['active']=active;p['mode']=self.mode;return p

def describe_fields(f):
 labels={'date':'fecha','time':'hora','end_time':'hasta','time_window':'franja aproximada','period':'momento','repeat':'frecuencia','days':'días','duration':'duración (min)'}
 return ' · '.join(labels.get(k,k)+': '+(' a '.join(map(str,v)) if k=='time_window' else ', '.join(map(str,v))) for k,v in f.items()) or 'sin horario o fecha asociados'

def show(p,raw=False):
 if p.get('selected_mode'):print('Configuración seleccionada: '+p['selected_mode'])
 if p.get('repair_route'):print('Ruta de resolución: '+p['repair_route'])
 for key,title in [('tasks','TAREAS FIRMES PROPUESTAS (no guardadas)'),('habits','HÁBITOS (no son órdenes confirmadas)'),('pending','POSIBILIDADES / CONDICIONES / DUDAS'),('modifications','POSIBLES MODIFICACIONES'),('preferences','CONTEXTO PERSONAL'),('excluded','EXCLUIDAS O YA REALIZADAS')]:
  if p[key]:
   print('\n'+title)
   for e in p[key]:
    print(' - '+e['title']+' | '+STATES_ES.get(e['state'],e['state'])+' | '+describe_fields(e['fields']))
    if e.get('condition'):print('   Condición: '+e['condition'])
    if e.get('suggested_time'):print('   ? Hora sugerida (no confirmada): '+e['suggested_time'])
    f=e['fields'];periods=' '.join(f.get('period',[]));h=f.get('time',[])
    if key=='tasks' and not periods and any(1<=int(x[:2])<=6 for x in h):print('   ? Hora literal de madrugada: confirma si querías decir la hora de la tarde.')
    if key=='tasks' and 'mañana' in periods.lower() and re.search(r'comer|mediodía|tarde|noche',periods,re.I):print('   ? Momentos del día en conflicto; revisa la asociación.')
 if not p['tasks']:print('\nNo se han identificado tareas firmes con esta configuración.')
 if p.get('review_candidates'):
  print('\nLECTURAS ALTERNATIVAS (no son órdenes; pueden estar equivocadas)')
  for x in p['review_candidates']:
   print(' ? '+x['title']+' | '+STATES_ES.get(x['alternative_state'],x['alternative_state'])+' | '+describe_fields(x['fields'])+' | '+x['alternative_origin'])
   if x['selected_reading']:print('   Contrasta con: '+ '; '.join(y['title']+' / '+STATES_ES.get(y['state'],y['state'])+' / '+describe_fields(y['fields']) for y in x['selected_reading']))
 if p['unassigned']:print('\nDATOS NO ASOCIADOS: '+'; '.join(dict.fromkeys(p['unassigned'])))
 for r in p['review']:print(' ? '+r)
 if raw:
  print('\nETIQUETAS NEURONALES SIN FILTRO')
  for x in p.get('raw',[]):print(' - '+x['state']+' | '+x['text']+' | '+str(round(x['score'],3)))
 print('\nNo se han creado, editado ni guardado tareas o preferencias. Propuesta experimental no confirmable.')

def main():
 p=argparse.ArgumentParser();p.add_argument('--mode',choices=list(MODES)+['compare','compare-old'],default='local042');p.add_argument('--model',type=Path);p.add_argument('--raw',action='store_true');p.add_argument('--json',action='store_true');g=p.add_mutually_exclusive_group();g.add_argument('--text');g.add_argument('--file',type=Path);a=p.parse_args()
 if a.mode in ('compare','compare-old','scoped','adaptive','adaptive_guard','local042') and a.model:p.error('--model no se combina con modos que cargan varios modelos')
 labs=([Lab('adaptive_guard'),Lab('local042')] if a.mode=='compare' else [Lab('balanced'),Lab('narrative')] if a.mode=='compare-old' else [Lab(a.mode,a.model)])
 print('LifeQuest AI 0.4.2 · modelos propios · sin escritura · modo '+a.mode+' · /salir')
 def run(text):
  for lab in labs:
   try:
    if len(labs)>1:print('\n=== '+lab.mode.upper()+' ===')
    t=time.perf_counter();out=lab.analyze(text);print(f'[IA] {time.perf_counter()-t:.3f} s | {len(tokens(text))} tokens léxicos')
    if a.json:print(json.dumps(out,ensure_ascii=False,indent=2))
    else:show(out,a.raw)
   except ValueError as ex:print('No se ha aplicado nada: '+str(ex))
 if a.file:run(a.file.read_text(encoding='utf-8-sig'));return
 if a.text is not None:run(a.text);return
 while True:
  try:text=input('\nTú: ').strip()
  except (EOFError,KeyboardInterrupt):break
  if text.lower()=='/salir':break
  if text:run(text)
if __name__=='__main__':main()
