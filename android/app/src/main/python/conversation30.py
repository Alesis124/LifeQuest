"""Evidence-bound dialogue improvements. No task mutation or generative model.
Advice is a suggestion, not an extracted task. Keep existing uncertainty and exclusions.
"""
import re
from conversation28 import render as previous_render
from conversation26 import title, detail
from text_features import norm

# Broad linguistic cues for unresolved responsibility, not a particular task title.
ROLE_UNKNOWN = re.compile(r'\b(?:no se|no tengo claro|no sabemos|no esta claro|desconozco)\b[^.!?;]{0,80}\b(?:que|cual)\s+(?:parte|tarea|apartado|responsabilidad|funcion)\b[^.!?;]{0,60}\b(?:me toca|me corresponde|me han asignado|tengo que hacer|debo hacer|nos toca|nos corresponde)\b')
RECEIPT = re.compile(r'^(?:en cuanto|cuando|una vez que|hasta que)\s+(?:tenga|reciba|me lleguen|me llegue|me manden|me envien|nos lleguen|nos manden|nos envien|lleguen|llegue)\b')
AVAIL = re.compile(r'\b(?:no se si|si)\s+(?:estara|estaran|esta|estan|puede|pueden)\b')

def next_step(rows, text):
    n = norm(text)
    if not any(r.get('status')=='pending' for r in rows):
        return None
    if ROLE_UNKNOWN.search(n):
        return 'Como aún no tienes claro qué parte te corresponde, empezaría por aclarar el reparto. Después podrás decidir si merece la pena ponerte hoy o dejarlo para otro momento, sin comprometerte todavía.'
    for r in rows:
        if r.get('status')!='pending': continue
        c=detail(r).get('condition','')
        if isinstance(c,dict): c=c.get('text','')
        if c and RECEIPT.search(norm(c)):
            return 'Antes de fijar «'+title(r).lower()+'», esperaría a que se cumpla la condición que has indicado: '+c+'. No hace falta reservar una hora hasta que tengas lo necesario.'
    for r in rows:
        if r.get('status')!='pending': continue
        c=detail(r).get('condition','')
        if isinstance(c,dict): c=c.get('text','')
        if c and AVAIL.search(norm(c)):
            return 'Para «'+title(r).lower()+'», comprobaría antes la disponibilidad de la otra persona. No hace falta fijar la visita ni la actividad mientras siga en duda.'
    return None


def one_question(s):
    # Keep the first direct clarification and preserve later ones as unresolved notes.
    matches=list(re.finditer(r'¿([^?\n]+)\?',s))
    if len(matches)<2: return s
    for m in reversed(matches[1:]):
        q=m.group(1)
        if q.startswith('Quieres dejar ambas horas'):
            repl='Podemos ajustar esos horarios después.'
        elif q.startswith('te refieres a las '):
            repl='queda por confirmar si te refieres a las '+q[len('te refieres a las '):]+'.'
        else:
            repl='Queda pendiente aclarar si '+q[:1].lower()+q[1:]+'.'
        s=s[:m.start()]+repl+s[m.end():]
    return s


def render(result,text=''):
    s=previous_render(result,text)
    if result.get('kind') not in ('add','no_tasks') or not result.get('analysis'): return s
    changed=set(result.get('changed',[])); recent=[r for r in result.get('items',[]) if r.get('id') in changed]
    if not any(r.get('status') in ('draft','habit') for r in recent):
        step=next_step(recent,text)
        if step:
            for old in ('Si te apetece avanzar, podemos elegir un primer paso pequeño; si no, dejamos todo sin confirmar.', 'Cuando se cumplan las condiciones, podemos decidir qué quieres añadir.', '¿Quieres concretar alguna de estas opciones o prefieres dejarlas para más adelante?'):
                if old in s:
                    s=s.replace(old,step,1); break
    return one_question(s)
