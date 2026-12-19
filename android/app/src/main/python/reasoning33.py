"""Read-only conflict analysis with resolved dates. No guessed task lengths."""
from itertools import combinations
from conversation28 import interval,days,conflicts
from conversation26 import title
from datetime import date

def pairs(a,rows):
 resolved={r['id']:r['resolved_date'] for r in a.resolved_dates()}
 definite=[];possible=[]
 historical={(x['id'],y['id']) for x,y in conflicts(rows)}
 for x,y in combinations([r for r in rows if r.get('status') in ('draft','confirmed')],2):
  i,j=interval(x),interval(y)
  if i is None or j is None:continue
  if not (max(i[0],j[0])<min(i[1],j[1]) or i[0]==j[0] or i[0]<=j[0]<i[1] or j[0]<=i[0]<j[1]):continue
  dx,dy=resolved.get(x['id']),resolved.get(y['id']);wx,wy=days(x),days(y)
  if dx and dy:
   if dx==dy:
    # Exact overlapping intervals (not approximate windows or start-only estimates).
    (definite if not i[2] and not j[2] and i[1]>i[0] and j[1]>j[0] else possible).append((x,y))
   continue
  if dx and wy and date.fromisoformat(dx).weekday() not in wy:continue
  if dy and wx and date.fromisoformat(dy).weekday() not in wx:continue
  if (wx and wy and wx&wy) or (dx and wy) or (dy and wx) or (x['id'],y['id']) in historical:possible.append((x,y))
 return definite,possible

def explain(a,rows):
 definite,possible=pairs(a,rows);parts=[]
 if definite:parts.append('Los intervalos coinciden en la misma fecha: '+ '; '.join(title(x)+' y '+title(y) for x,y in definite)+'.')
 if possible:parts.append('Veo posibles cruces si coinciden el mismo día: '+ '; '.join(title(x)+' y '+title(y) for x,y in possible)+'.')
 if not parts:return 'No veo cruces en los horarios concretos que tengo. Las actividades sin hora o duración suficiente todavía podrían coincidir.'
 return ' '.join(parts)+' No he ajustado sus horas.'
