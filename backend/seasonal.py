from datetime import date,timedelta,datetime
from zoneinfo import ZoneInfo
import json

def level_for(xp, *, season=False):
    """Integer inverse of the thresholds in lib/progress.dart."""
    def threshold(level):
        n = level - 1
        return n * 200 + (1 if season else 5) * n * (n - 1) // 2
    lo, hi = 1, 2
    while threshold(hi) <= xp:
        lo, hi = hi, hi * 2
    while hi - lo > 1:
        mid = (hi + lo) // 2
        if threshold(mid) <= xp:
            lo = mid
        else:
            hi = mid
    return lo

def schema(c):
 c.executescript('''CREATE TABLE IF NOT EXISTS seasons(id TEXT PRIMARY KEY,start TEXT NOT NULL,end TEXT NOT NULL,name TEXT NOT NULL,closed INTEGER DEFAULT 0); CREATE TABLE IF NOT EXISTS season_results(season_id TEXT REFERENCES seasons(id),uid TEXT REFERENCES profiles(uid),xp INTEGER NOT NULL,level INTEGER NOT NULL,rank TEXT NOT NULL,PRIMARY KEY(season_id,uid)); CREATE TABLE IF NOT EXISTS devices(token TEXT PRIMARY KEY,uid TEXT REFERENCES profiles(uid),platform TEXT NOT NULL); CREATE TABLE IF NOT EXISTS notifications(uid TEXT,event_key TEXT,token TEXT,sent_at TEXT,PRIMARY KEY(uid,event_key,token));''')

 if 'friend_position' not in [r[1] for r in c.execute('PRAGMA table_info(season_results)')]:c.execute('ALTER TABLE season_results ADD COLUMN friend_position INTEGER')
 c.execute('CREATE TABLE IF NOT EXISTS season_awards(uid TEXT,season_id TEXT,rank TEXT,year TEXT,PRIMARY KEY(uid,season_id))')

def season(d):
 y=d.year-(d.month<3);m=12 if d.month<3 or d.month==12 else 3 if d.month<6 else 6 if d.month<9 else 9
 start=date(y,m,1);end=date(y,m+3,1) if m!=12 else date(y+1,3,1)
 n=(y-2026)*4+{12:1,3:-2,6:-1,9:0}[m]
 return f'T{n:02}',start,end,{12:'Winter Ascension',3:'Spring Rebirth',6:'Solar Triumph',9:'Autumn Legacy'}[m]

def close_seasons(c,today):
 d=date(2026,12,1)
 while d<=today:
  sid,start,end,name=season(d)
  c.execute('INSERT OR IGNORE INTO seasons(id,start,end,name) VALUES(?,?,?,?)',(sid,start.isoformat(),end.isoformat(),name))
  if end<=today and not c.execute('SELECT closed FROM seasons WHERE id=?',(sid,)).fetchone()[0]:
   for p in c.execute('SELECT uid,state FROM profiles').fetchall():
    totals={}
    for k,v in json.loads(p['state'] or '{}').get('completions',{}).items():
     try:
      day=date.fromisoformat(v['date']);xp=v['xp']
      if start<=day<end and type(xp)==int and xp in (10,25,50,100) and k.endswith('@'+day.isoformat()):totals[day]=min(1000,totals.get(day,0)+xp)
     except (ValueError,TypeError,KeyError):continue
    xp=sum(totals.values());level=level_for(xp, season=True)
    if xp:
     rank=[n for t,n in zip([1,10,20,30,40,50,65,80,100],['Bronce','Plata','Oro','Platino','Diamante','Maestro','Gran maestro','Élite','Leyenda']) if level>=t][-1]
     c.execute('INSERT OR IGNORE INTO season_results(season_id,uid,xp,level,rank) VALUES(?,?,?,?,?)',(sid,p['uid'],xp,level,rank))
   year=str(start.year) if start.year==(end-timedelta(days=1)).year else f'{start.year}–{str(end.year)[-2:]}'
   for uid,xp,rank in c.execute('SELECT uid,xp,rank FROM season_results WHERE season_id=?',(sid,)).fetchall():
    c.execute('INSERT OR IGNORE INTO season_awards VALUES(?,?,?,?)',(uid,sid,rank,year))
    if c.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='links'").fetchone():
     above=c.execute('SELECT COUNT(*) FROM season_results r JOIN profiles p ON p.uid=r.uid WHERE r.season_id=? AND r.xp>? AND p.visible=1 AND r.uid IN (SELECT CASE WHEN sender=? THEN receiver ELSE sender END FROM links WHERE accepted=1 AND (sender=? OR receiver=?))',(sid,xp,uid,uid,uid)).fetchone()[0]
     c.execute('UPDATE season_results SET friend_position=? WHERE season_id=? AND uid=?',(above+1,sid,uid))
   c.execute('UPDATE seasons SET closed=1 WHERE id=?',(sid,))
  d=end

def pending(state,today):
 day=today.isoformat();result=[]
 for q in state.get('quests',[]):
  try:
   k=q['id']+'@'+day; moved=state.get('moved',{});due=q['start']<=day and (not q.get('end') or day<=q['end'])
   if q.get('frequency','once')=='once':due=due and q['start']==day
   else:
    due=due and all(not q.get(f) or v in q[f] for f,v in [('weekdays',today.isoweekday()),('months',today.month),('monthDays',today.day)])
    if q.get('frequency')=='interval':due=due and (today-date.fromisoformat(q['start'])).days%max(1,int(q.get('interval',1)))==0
   due=(due and k not in moved) or any(x.startswith(q['id']+'@') and v==day for x,v in moved.items())
   if due and k not in state.get('completions',{}):result.append(q)
  except (ValueError,TypeError,KeyError):continue
 return result
