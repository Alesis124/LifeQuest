"""Read-only questions over the active draft; not commands or confirmations."""
import re
from conversation26 import title, detail, groups, line
from conversation30 import next_step
from coaching29 import answer as previous_answer, ADVICE
from text_features import norm

PREFIX=r'(?:(?:vale|bueno|entonces|oye|mira|y)[, ]+)*'
FIRM=re.compile(PREFIX+r'(?:que (?:tareas|actividades|cosas) (?:tengo|tenemos|hay) (?:claras|firmes|confirmadas)|que (?:esta|tengo) claro|cuales (?:son las tareas firmes|estan confirmadas))')
CONDITIONS=re.compile(PREFIX+r'(?:de que dependen (?:las tareas|las actividades|las propuestas|esas tareas|esas actividades)|que condiciones (?:faltan|hay|quedan|tengo)|que (?:me |nos )?falta para (?:decidir|empezar|confirmar))')
ADVICE_EXTRA=re.compile(PREFIX+r'(?:por cual (?:empiezo|empezamos)|que seria (?:lo primero|mejor hacer primero)|cual seria el primer paso|como (?:me organizo|nos organizamos)|que puedo hacer ahora)')

def answer(assistant,text):
    n=norm(text).strip(' ¿?¡!.')
    if not (FIRM.fullmatch(n) or CONDITIONS.fullmatch(n) or ADVICE_EXTRA.fullmatch(n) or ADVICE.fullmatch(n)):
        return previous_answer(assistant,text)
    rows=assistant.dialogue.active()
    if FIRM.fullmatch(n):
        firm=[r for r in rows if r.get('status') in ('draft','confirmed')];accepted=[r for r in firm if r['status']=='confirmed'];draft=[r for r in firm if r['status']=='draft']
        if 'confirmadas' in n or n.startswith('cuales estan confirmadas'):
            return ('En la simulación has aceptado: '+', '.join(title(r) for r in accepted)+'.' if accepted else 'Todavía no has aceptado ninguna tarea en la simulación.')+' No hay tareas reales guardadas.'
        if not firm:return 'No hay actividades firmes en el borrador. Las posibilidades y los hábitos siguen sin confirmarse.'
        def listing(rs):return '\n'.join(re.sub(r' \[#\d+(?: \+ #\d+)*\]$','',line(g)) for g in groups(rs))
        parts=[]
        if draft:parts.append('Tienes estas propuestas firmes, aún sin aceptar:\n'+listing(draft))
        if accepted:parts.append('Aceptadas en la simulación:\n'+listing(accepted))
        return '\n\n'.join(parts)
    if CONDITIONS.fullmatch(n):
        conditions=[]
        for r in rows:
            if r.get('status') not in ('pending','draft'):continue
            c=detail(r).get('condition','');c=c.get('text','') if isinstance(c,dict) else c
            if c:conditions.append(title(r)+': '+c)
            if detail(r).get('alternative_exit'):
                conditions.append('Terminar antes en vez de '+title(r).lower()+' '+detail(r)['alternative_exit']['condition'])
        if not conditions:return 'No veo condiciones explícitas pendientes en el borrador. Puede haber otras decisiones o fechas sin concretar.'
        return 'Estas son las condiciones que has mencionado:\n- '+'\n- '.join(conditions)+'. No las doy por cumplidas.'
    if not any(r.get('status') in ('draft','confirmed') for r in rows):
        # Only consult the origin of currently active pending rows, not unrelated old turns.
        for turn in sorted({r.get('origin_turn') for r in rows if r.get('status')=='pending' and isinstance(r.get('origin_turn'),int)},reverse=True):
            source=assistant.dialogue.turns.get(turn,'')
            step=next_step([r for r in rows if r.get('origin_turn')==turn],source)
            if step:return step
    return previous_answer(assistant,'¿Por dónde empiezo?' if ADVICE_EXTRA.fullmatch(n) else text)
