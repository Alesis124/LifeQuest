"""Conservative, span-preserving corrections. Never issue catalog commands."""
from copy import deepcopy
import re
from scoped import fold_offsets
from discourse_dev import add_e, move, remove_field, record, overlaps, infinitive
from guards20 import REPORT

DAY=r'(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)'
TRIGGER=r'(?:tengo que|debo|necesito|me toca|quiero|voy a)'
COND=r'(?:solo si|siempre que|siempre y cuando|a menos que|salvo que|en caso de que|en cuanto|una vez que|hasta que|cuando|si)'
PREFIX=re.compile(r'(?:^|[,;.!?\n])\s*(?P<c>'+COND+r'\s+[^,.;!?\n]{2,130}?)\s*,?\s+(?:(?:entonces|luego)\s+)?'+TRIGGER+r'\s+$')
POST=re.compile(r'\b(?P<c>'+COND+r'\s+[^,.;!?\n]{2,125}?)(?=\s+(?:pero|aunque|y (?:luego|despues|'+TRIGGER+r')|o si|asi que)\b|[,.;!?\n]|$)')
INTERVAL=re.compile(r'\b(?:de(?: las)?|desde las)\s+(?P<t1>\d{1,2}(?::\d\d)?)\s*(?:h\s+)?(?:a|hasta)(?: las)?\s+(?P<t2>\d{1,2}(?::\d\d)?)(?![\d:])')
MISSING=re.compile(r'(?:^|[.;!\n])\s*(?P<c>'+COND+r'\s+[^,.;!?\n]{2,110}?)\s*,\s*(?:entonces\s+)?'+TRIGGER+r'\s+(?P<a>[a-z][a-z ]{1,88}?)(?=,|[.;!\n]|$)')
EXCEPT=re.compile(r'\b(?:excepto|salvo|menos)\s+(?:los\s+)?(?:festivos|dias festivos|fines de semana|'+DAY+r'(?:\s+y\s+'+DAY+r')?)\b')
CUT=re.compile(r'[.!?;\n]|\b(?:y luego|despues|y '+TRIGGER+r'|tambien '+TRIGGER+r'|pero no me|y por la (?:tarde|noche))\b')

def attach(text,p,row,a,b):
    if row.get('condition') or re.match(r'sí\b',text[a:b],re.I):
        return
    row['condition']=text[a:b].strip()
    add_e(row,text,a,b,'condition')
    move(p,row,'pending','conditional')

def clock(value):
    h,_,m=value.partition(':')
    return f"{int(h):02}:{int(m or '0'):02}" if int(h)<24 and int(m or '0')<60 else None

def retitle(row,title):
    old=row['title']
    if title and title!=old:
        row['title']=title
        row.setdefault('normalizations',[]).append({'field':'title','from':old,'to':title,'reason':'horario ya estructurado'})

def schedule(text,n,r,a,end):
    f=r['fields']
    bound=n[a:end]
    m=INTERVAL.search(bound)
    if m and not r.get('suggested_time') and not f.get('end_time'):
        start,finish=(clock(m[k]) for k in ('t1','t2'))
        suffix=bound[m.end():]
        if (start and finish and start<finish and not re.match(
                r'\s*(?:minutos?|horas?|veces|dias?|semanas?|meses?|euros?|paginas?|km|kg|personas?|de la (?:tarde|noche))\b',suffix)
                and (':' in m[1] or ':' in m[2] or re.search(r'\b(?:estudiar|trabajar|entrenar|repasar|leer|clase|reunion|correr|dormir|practicar|descansar)\b',bound[:m.start()]))
                and (not f.get('time') or set(f['time'])<={start,finish})
                and (not f.get('time_window') or f['time_window']==[start,finish])):
            for field in ('time','time_window'):
                remove_field(r,field)
            for key,group,val in [('time','t1',start),('end_time','t2',finish)]:
                f[key]=[val]
                add_e(r,text,a+m.start(group),a+m.end(group),key)
    if f.get('days'):
        days=fold_offsets(' '.join(f['days']))
        match=re.search(r'\s+(?:los |cada )?('+DAY+r'(?:\s*(?:,|y)\s*'+DAY+r')*)$',fold_offsets(r['title']))
        if match and all(day in days for day in re.findall(DAY,match[1])):
            retitle(r,r['title'][:match.start()].rstrip())
    if f.get('end_time') and m:
        mt=INTERVAL.search(fold_offsets(r['title']))
        if mt and mt.end()==len(r['title']) and mt[0]==m[0]:
            retitle(r,r['title'][:mt.start()].strip())

def split_span(text,n,p,r):
    # Only split an existing firm span containing two explicit schedules.
    a,b=r['source']
    m=INTERVAL.search(n[a:b])
    if not m or r.get('state')!='firm' or set(r['fields'])!={'time'} or r.get('condition') or r.get('alternatives'):
        return
    join=re.match(r'\s+y\s+(?P<verb>[a-z]+(?:ar|er|ir))\b',n[a+m.end():b])
    if not join or not re.match(r'\s+a las \d{1,2}:\d\d\b',n[b:]) or not re.fullmatch(r'(?:tengo que|debo|quiero|necesito) ',n[:a]):
        return
    if not re.fullmatch(r'(?:estudiar|repasar|trabajar|leer|entrenar)(?: [a-z ]+)?',n[a:a+m.start()].strip()):
        return
    if any(v in n for v in (' si ',' cuando ',' no ','?',' o ',' pero ')) or not (clock(m[1]) and clock(m[2]) and clock(m[1])<clock(m[2])):
        return
    right=a+m.end()+join.start('verb')
    extra=record(text,right,b,'firm',source_rule='bounded_second_task')
    extra['fields']['time']=r['fields']['time']
    extra['evidence']=[e for e in r['evidence'] if e['field']=='time']
    remove_field(r,'time')
    left=a+m.start()
    while left>a and text[left-1].isspace():left-=1
    r.update(title=text[a:left],text=text[a:left],source=[a,left])
    p['tasks'].append(extra)

def refine(text,proposal):
    if not text or len(text)>16000:
        return proposal
    p=deepcopy(proposal)
    n=fold_offsets(text)
    groups=('tasks','habits','pending')
    if len(p.get('tasks',[]))==1 and p['tasks'][0].get('source'):
        split_span(text,n,p,p['tasks'][0])
    rows=[r for k in groups for r in p.get(k,[]) if r.get('source')]
    allrows=rows+[r for k in ('preferences','excluded','modifications') for r in p.get(k,[]) if r.get('source')]
    if not re.search(r'[¿?"«»“”#]',text):
        for m in MISSING.finditer(n):
            a,b=m.span('a')
            title=m['a'].strip()
            if (not infinitive(title) or re.search(r'\b(?:no|ni|y|o|si|pero|cuando|hoy|manana|a las|por la|cada|todos|los '+DAY+r'|cancelar|borrar|eliminar|modificar|quitar|confirmar|cambiar)\b',title)
                or REPORT.search(n[max(0,m.start()-80):a]) or any(overlaps(a,b,x) for x in allrows)
                or re.match(r'sí\b',text[m.start('c'):],re.I)):
                continue
            r=record(text,a,b,'conditional',source_rule='fronted_condition')
            p['pending'].append(r)
            rows.append(r);allrows.append(r)
    starts=sorted({r['source'][0] for r in allrows})
    for r in rows:
        a,b=r['source']
        if not (0<=a<b<=len(text)) or r.get('state') in ('reference','excluded','done'):
            continue
        end=min(next((x for x in starts if x>=b),len(text)),b+170)
        cut=CUT.search(n,b,end)
        if cut:end=cut.start()
        schedule(text,n,r,a,end)
        if r.get('condition') or r.get('alternatives') or r.get('activity_link') or r.get('sequence_duration'):
            continue
        first=max(0,a-175)
        m=PREFIX.search(n[first:a])
        if m:
            attach(text,p,r,first+m.start('c'),first+m.end('c'))
            continue
        suffix=n[b:end]
        x=EXCEPT.search(suffix)
        if x and (r['fields'].get('repeat') or r['fields'].get('days')):
            attach(text,p,r,b+x.start(),b+x.end())
            continue
        m=POST.search(suffix)
        if m and not re.search(r'\b(?:no se|ver|averiguar|preguntar|saber|comprobar|decidir|recordar|mirar|confirmar|revisar|consultar|por|que)\s*$',n[a:b+m.start('c')]) and not re.search(r'\b(?:porque|aunque|para|igual|dudo|veo|se|toca|mejor|tambien|y|no|que|necesito|todavia)\b',suffix[:m.start('c')]):
            attach(text,p,r,b+m.start('c'),b+m.end('c'))
    for k in groups:
        p[k].sort(key=lambda r:r.get('source',[len(text)])[0])
    return p
