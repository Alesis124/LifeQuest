"""Read-only planning dialogue. Advice is based on current draft, not invented tasks.
This is deliberately scoped, deterministic advice, not a generative language model.
"""
import re
from datetime import date
from conversation26 import title, detail, groups
from conversation28 import clock
from text_features import norm

PREFIX=r'(?:(?:vale|bueno|entonces|oye|mira|y)[, ]+)*'
ADVICE=re.compile(PREFIX+r'(?:por donde (?:empiezo|empezamos)|que (?:hago|haria|deberia hacer|puedo hacer|me recomiendas hacer) primero|que me recomiendas(?: hacer)?|con que (?:empiezo|empezamos)|que priorizo)(?:[, ]+por favor)?')
PENDING=re.compile(PREFIX+r'(?:que (?:me |nos )?(?:falta|queda) por decidir|que (?:tengo|tenemos) sin decidir|que esta pendiente de confirmar)')

def label(row):
    return title(row).lower()

def condition(row):
    c=detail(row).get('condition')
    return c.get('text','') if isinstance(c,dict) else c or ''

def pending_groups(rows):
    return groups([r for r in rows if r.get('status')=='pending'])

def alternatives(row):
    return [x['text'] for x in detail(row).get('alternatives',[]) if isinstance(x,dict) and x.get('text')]

def priority_message(rows,resolved,today):
    """Never promote a possibility. Only sort known dates; no guesses about free time."""
    eligible=[]
    for r in rows:
        if r.get('status') not in ('draft','confirmed'):continue
        f=r.get('fields',{});d=detail(r);day=resolved.get(r['id'])
        if d.get('condition') or d.get('suggested_time') or d.get('schedule_unresolved') or d.get('alternatives'):continue
        if day and day<today:continue
        if f.get('date') and not day:continue
        times=f.get('time',[]);t=clock(times[0]) if len(times)==1 else None
        if day:eligible.append((day,t if t is not None else 1440,r))
    if eligible:
        eligible.sort(key=lambda x:(x[0],x[1]));day,t,r=eligible[0]
        date_label='hoy' if day==today else 'el '+date.fromisoformat(day).strftime('%d/%m/%Y')
        time_label=' a las '+r['fields']['time'][0] if t!=1440 else ''
        return 'De las propuestas con fecha resuelta, la primera es '+label(r)+', '+date_label+time_label+'. Es una referencia para organizarte, no una valoración de su urgencia.'
    firm=[r for r in rows if r.get('status') in ('draft','confirmed')]
    ambiguous=next((r for r in firm if detail(r).get('suggested_time')),None)
    if ambiguous:
        return 'Antes de ordenar el día, conviene concretar la hora de «'+label(ambiguous)+'»: ¿te refieres a las '+detail(ambiguous)['suggested_time']+'? No la he confirmado.'
    if firm:return 'Hay propuestas, pero no tengo fechas resueltas suficientes para ordenarlas con seguridad. ¿Cuál tiene más importancia para ti?'
    gs=pending_groups(rows)
    conditioned=next((g for g in gs if any(condition(r) for r in g)),None)
    if conditioned:
        r=next(r for r in conditioned if condition(r));c=condition(r)
        return 'Para «'+label(conditioned[0])+'», lo primero es aclarar esta condición: «'+c+'». Mientras tanto, la dejaría sin confirmar.'
    if gs:
        r=gs[0][0];alts=alternatives(r)
        if alts:return 'Podrías decidir primero entre '+ ' o '.join(alts)+'. Son posibilidades, no obligaciones; no voy a elegir por ti.'
        return 'Podrías empezar por decidir si vas a '+label(r)+'. No hace falta fijar una hora hasta que lo tengas claro.'
    if any(r.get('status')=='habit' for r in rows):return 'Podemos elegir primero qué hábito quieres incorporar a tu rutina. No los convertiré automáticamente en obligaciones.'
    return 'Todavía no tengo propuestas suficientes para recomendarte una actividad concreta. Cuéntame qué tienes pendiente y podemos decidir por dónde empezar.'

def answer(assistant,text):
    n=norm(text).strip(' ¿?¡!.')
    if not (ADVICE.fullmatch(n) or PENDING.fullmatch(n)):return None
    rows=assistant.dialogue.active()
    if ADVICE.fullmatch(n):
        resolved={r['id']:r['resolved_date'] for r in assistant.resolved_dates()}
        return priority_message(rows,resolved,assistant.today.isoformat())
    pending=pending_groups(rows)
    uncertain=[r for r in rows if r.get('status')=='draft' and detail(r).get('suggested_time')]
    messages=[]
    for g in pending:
        r=g[0];c=next((condition(x) for x in g if condition(x)),'')
        alts=alternatives(r)
        name=' / '.join(alts) if alts else label(r)
        d=detail(r)
        if d.get('alternative_object'):name+=' o '+d['alternative_object']['text']
        if d.get('alternative_exit'):name+=' o terminar antes '+d['alternative_exit']['condition']
        if d.get('clock_choices'):name+=' ('+' o '.join(d['clock_choices'])+', sin confirmar)'
        messages.append(name+((' («'+c+'»)') if c else ''))
    for r in uncertain:messages.append(label(r)+' (hora sugerida: '+detail(r)['suggested_time']+', sin confirmar)')
    for r in rows:
        if r.get('status')=='context' and detail(r).get('preference_status')=='possible_correction' and r.get('fields',{}).get('time'):
            messages.append('hora habitual de '+label(r)+' ('+' / '.join(r['fields']['time'])+', sin confirmar)')
    if not messages:return 'No veo posibilidades ni horas sugeridas pendientes de decidir en el borrador actual.'
    return 'Queda por concretar: '+ '; '.join(messages)+'. No he confirmado ninguna de estas propuestas.'
