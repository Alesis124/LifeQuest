"""Human-readable output, preserving the structured draft for follow-ups."""
import re
from conversation30 import render as old_render

def tasks_only(text):
    return bool(re.search(r'\b(?:s[oó]lo|[uú]nicamente|solamente) (?:las )?tareas\b',text,re.I))

def render(result,text=''):
    answer=old_render(result,text)
    if tasks_only(text) and result.get('kind')=='add':
        parts=answer.split('\n\n')
        subset=[s for s in parts if s.startswith(('Propuesta de tareas','No he incluido','Posible cruce','No he guardado'))]
        if subset and any(s.startswith('Propuesta de tareas') for s in subset):
            answer='\n\n'.join(subset)
    answer=re.sub(r'cada mañana / todos los días','cada mañana',answer,flags=re.I)
    answer=re.sub(r'Comprar algo de tal\b','Compra por concretar',answer,flags=re.I)
    answer=re.sub(r'(?m)^(- [^·\n]+?)( · [^\n]+?) · (o (?:un|una|unos|unas) [^·\n]+)$',r'\1 \3\2',answer)
    return answer
