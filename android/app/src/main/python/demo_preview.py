"""Local read-only preview: checkpoint 6 candidate and optional checkpoint 7 graph."""
import argparse
import copy
import json
import time
from pathlib import Path
from demo import Lab, show
from commitment_next import apply
from ownership_runtime import Ownership
from slot_joint import Runtime as JointRuntime
from text_features import tokens
from ownership19 import repair_explicit_clocks
from repair20 import repair as repair20
from scope20 import refine as scope20
from scope21 import refine as scope21, recurrence_ownership
from scope22 import refine as scope22
from scope23 import refine as scope23
from scope24 import refine as scope24
from scope25 import refine as scope25
from scope26 import refine as scope26
from scope27 import refine as scope27
from scope28 import refine as scope28
from scope31 import refine as scope31
from scope32 import refine as scope32
from scope33 import refine as scope33
from scope34 import refine as scope34
from scope35 import refine as scope35
from scope36 import refine as scope36
from scope37 import refine as scope37

class Preview:
    def __init__(self, mode='candidate', repair_v20=True, alternate_core=None, repair_v21=True, repair_v22=True, repair_v23=True, repair_v24=True, repair_v25=True, repair_v26=True, repair_v27=True, repair_v28=True, repair_v31=True, repair_v32=True, repair_v33=True, repair_v34=True):
        self.mode = mode
        self.repair_v20 = repair_v20
        self.repair_v21 = repair_v21
        self.repair_v22 = repair_v22
        self.repair_v23 = repair_v23
        self.repair_v24 = repair_v24
        self.repair_v25 = repair_v25
        self.repair_v26 = repair_v26
        self.repair_v27 = repair_v27
        self.repair_v28 = repair_v28
        self.repair_v31 = repair_v31
        self.repair_v32 = repair_v32
        self.repair_v33 = repair_v33
        self.repair_v34 = repair_v34
        self.lab = Lab('local042', alternate_core=alternate_core)
        if mode != 'original':
            self.ownership = Ownership(2)
            self.pointer = JointRuntime()
        if mode in ('graph', 'compare-all'):
            from graph_runtime7 import Runtime
            self.graph = Runtime()

    def proposals(self, text):
        start = time.perf_counter()
        original = self.lab.analyze(text)
        elapsed = time.perf_counter() - start
        if self.mode == 'original':
            return [('0.4.2 original', original, elapsed)]
        if not text.strip():
            candidate = original
        else:
            candidate = self.ownership.candidate(text, apply(text, copy.deepcopy(original)), .9)[0]
            candidate = self.pointer.candidate(text, candidate, .6, .35)[0]
            candidate = repair_explicit_clocks(text, candidate)
            if self.repair_v20: candidate = scope20(text, repair20(text, candidate))
            if self.repair_v21: candidate = recurrence_ownership(text, scope21(text, candidate))
            if self.repair_v22:
                candidate = scope22(text, candidate)
                if self.repair_v23:
                    candidate = scope23(text, candidate)
                    if self.repair_v24:
                        candidate = scope24(text, candidate)
                        if self.repair_v25:
                            candidate = scope25(text, candidate)
                            if self.repair_v26: candidate = scope26(text, candidate)
                            if self.repair_v26 and self.repair_v27: candidate = scope27(text, candidate)
                            if self.repair_v26 and self.repair_v27 and self.repair_v28: candidate = scope28(text, candidate)
                            if self.repair_v26 and self.repair_v27 and self.repair_v28 and self.repair_v31: candidate = scope31(text, candidate)
                            if self.repair_v26 and self.repair_v27 and self.repair_v28 and self.repair_v31 and self.repair_v32: candidate = scope32(text, candidate)
                            if self.repair_v26 and self.repair_v27 and self.repair_v28 and self.repair_v31 and self.repair_v32 and self.repair_v33: candidate = scope33(text, candidate)
                            if self.repair_v34: candidate = scope34(text, candidate)
                candidate = scope37(text, scope36(text, scope35(text, candidate)))
        results = [('Checkpoint 6', candidate, time.perf_counter()-start)]
        if self.mode in ('graph', 'compare-all'):
            from graph_runtime7 import conservative
            graph, changed = conservative(text, candidate, self.graph.predict(text), .95, .85, False)
            results.append(('Checkpoint 7 · grafo experimental' + (' (interviene)' if changed else ' (sin cambios)'), graph, time.perf_counter()-start))
        if self.mode in ('compare', 'compare-all'):
            results.insert(0, ('0.4.2 original', original, elapsed))
        return results[-1:] if self.mode == 'graph' else results

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--mode', choices=['candidate','original','compare','graph','compare-all'], default='candidate')
    p.add_argument('--json', action='store_true')
    p.add_argument('--raw', action='store_true')
    g=p.add_mutually_exclusive_group();g.add_argument('--text');g.add_argument('--file',type=Path)
    args=p.parse_args(); lab=Preview(args.mode)
    print('LifeQuest AI · Preview checkpoint 7 · offline · sin escritura · /salir')
    def run(text):
        try:
            for name, result, duration in lab.proposals(text):
                assert not result.get('can_apply'), 'La propuesta debe ser de solo lectura'
                print(f'\n=== {name} ===\n[IA] {duration:.3f} s acumulados | {len(tokens(text))} tokens léxicos')
                if args.json: print(json.dumps(result,ensure_ascii=False,indent=2))
                else:
                    show(result,args.raw)
                    for key in ('tasks','habits','pending','preferences','excluded','modifications'):
                        for row in result[key]:
                            details=[]
                            if row.get('alternatives'): details.append('Alternativas: '+' / '.join(a['text'] for a in row['alternatives']))
                            for k,label in [('relative_to','Referencia temporal'),('completed_occurrence','Ocurrencia realizada'),('tentative_period','Momento tentativo'),('tentative_date','Fecha tentativa'),('alternative_object','Objeto alternativo')]:
                                if row.get(k): details.append(label+': '+row[k]['text'])
                            if row.get('tentative_schedule'): details.append('Horario pendiente: '+json.dumps(row['tentative_schedule'],ensure_ascii=False))
                            if row.get('superseded_by'): details.append('Contexto posiblemente sustituido por una corrección posterior')
                            if row.get('preference_status')=='possible_correction': details.append('Posible corrección de la preferencia')
                            if row.get('sequence_duration'): details.append('Duración posiblemente compartida: '+str(row['sequence_duration']['duration_min'])+' min')
                            if row.get('schedule_unresolved'): details.append('Horario sin resolver')
                            if details: print('   [Detalle] '+row['title']+': '+'; '.join(details))
                    if result.get('routine_review'): print('   [Revisión] Rutina detectada; requiere confirmación del usuario.')
        except ValueError as ex: print('No se ha aplicado nada: '+str(ex))
    if args.file is not None: run(args.file.read_text(encoding='utf-8-sig'));return
    if args.text is not None: run(args.text);return
    while True:
        try: text=input('\nTú: ').strip()
        except (EOFError,KeyboardInterrupt): break
        if text.lower()=='/salir': break
        if text: run(text)
if __name__=='__main__':main()
