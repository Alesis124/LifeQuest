"""Evidence-bound conversational planning; no production writes or invented durations."""
import re
from itertools import combinations
from conversation26 import render as old_render,title,detail,groups
from text_features import norm

def clock(s):
    if not isinstance(s,str) or not re.fullmatch(r'(?:[01]\d|2[0-3]):[0-5]\d',s):return None
    h,m=map(int,s.split(':'));return h*60+m

def interval(row):
    f=row.get('fields',{});d=detail(row)
    if d.get('suggested_time'):
        start=clock(d['suggested_time']);return (start,start,True) if start is not None else None
    if len(f.get('time_window',[]))==2:
        a,b=map(clock,f['time_window']);return (a,b,True) if a is not None and b is not None and a<=b else None
    if len(f.get('time',[]))!=1:return None
    a=clock(f['time'][0]);b=None
    if a is None:return None
    if len(f.get('end_time',[]))==1:b=clock(f['end_time'][0])
    elif len(f.get('duration',[]))==1 and not d.get('sequence_duration') and isinstance(f['duration'][0],int):b=a+f['duration'][0]
    return a,b if b is not None and a<b<1440 else a,False

def days(row):
    f=row.get('fields',{});n=norm(' '.join(f.get('days',[])))
    return {i for i,x in enumerate(('lunes','martes','miercoles','jueves','viernes','sabado','domingo')) if re.search(r'\b'+x+r's?\b',n)}

def compatible(a,b):
    fa,fb=a.get('fields',{}),b.get('fields',{})
    da,db=set(fa.get('date',[])),set(fb.get('date',[]))
    if da and db and not da&db:return False
    wa,wb=days(a),days(b)
    if wa and wb and not wa&wb:return False
    # Without resolved dates this is only a potential conflict, never an assertion.
    return a.get('origin_turn')==b.get('origin_turn') or bool(da and db and da&db)

def conflicts(rows):
    result=[]
    for a,b in combinations([q for q in rows if q.get('status') in ('draft','confirmed')],2):
        if not compatible(a,b):continue
        x,y=interval(a),interval(b)
        if x is None or y is None:continue
        overlap=(max(x[0],y[0])<min(x[1],y[1]) or x[0]==y[0] or x[0]<=y[0]<x[1] or y[0]<=x[0]<y[1])
        if overlap:result.append((a,b))
    return result

def render(result,text=''):
    if result.get('kind')=='support':return result['message']
    s=old_render(result);n=norm(text);rows=result.get('items',[]);changed=set(result.get('changed',[]));recent=[q for q in rows if q.get('id') in changed]
    if result.get('kind') in ('add','no_tasks') and result.get('analysis'):
        pending=[q for q in recent if q.get('status')=='pending'];firm=[q for q in recent if q.get('status')=='draft'];habits=[q for q in recent if q.get('status')=='habit']
        if pending and not firm and not habits:
            if re.search(r'\b(?:pereza|cero ganas|sin ganas|agobiad\w*|agotad\w*)\b',n):
                intro='Parece que ahora mismo no tienes muchas ganas de planificar. Podemos dejarlo abierto, sin convertir tus ideas en obligaciones.'
                ending='Si te apetece avanzar, podemos elegir un primer paso pequeño; si no, dejamos todo sin confirmar.'
            elif any(detail(q).get('condition') for q in pending):
                intro='Hay actividades que dependen de otras circunstancias. Las mantengo como posibilidades, sin fijarlas todavía.'
                ending='Cuando se cumplan las condiciones, podemos decidir qué quieres añadir.'
            else:
                intro='Todavía tienes varias opciones abiertas. No voy a decidir por ti cuáles se convierten en tareas.'
                ending='¿Quieres concretar alguna de estas opciones o prefieres dejarlas para más adelante?'
            s=s.replace('Por ahora no daría ninguna actividad por confirmada. Estas son las opciones que has mencionado.',intro).replace('Podemos dejarlo pendiente y concretarlo cuando tengas más información.',ending)
        elif habits:
            s=s.replace('He preparado una propuesta con las actividades que tienes claras.','He separado las tareas concretas de los hábitos que podríamos organizar en una rutina.')
        # Context constraints stay visible, but no unsupported scheduling inference.
        ctx=[q for q in recent if q.get('status')=='context' and not detail(q).get('superseded_by')]
        if ctx:
            notes=[]
            for q in ctx:
                f=q.get('fields',{});d=detail(q)
                if f.get('time') and d.get('preference_status')!='possible_correction':notes.append(title(q)+' · '+ ' / '.join(f['time'])+(' · '+ ' / '.join(f['date']) if f.get('date') else ''))
            if notes:s=s.replace('\n\nNo he guardado','\n\nContexto que tendré en cuenta: '+ '; '.join(notes)+'.\n\nNo he guardado')
        pairs=[(a,b) for a,b in conflicts(rows) if a['id'] in changed or b['id'] in changed]
        if pairs:
            a,b=pairs[0];note='Posible cruce de horarios si coinciden el mismo día: '+title(a)+' y '+title(b)+'. ¿Quieres dejar ambas horas así o ajustar alguna?'
            s=s.replace('\n\nNo he guardado','\n\n'+note+'\n\nNo he guardado')
        # Preserve selectable IDs internally, remove only list suffixes from ordinary display.
        s=re.sub(r' \[#\d+(?: \+ #\d+)*\](?=\n|$)','',s)
    return s
