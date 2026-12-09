import sqlite3, unittest, json
from datetime import date
from seasonal import schema,season,close_seasons,pending
class SeasonTests(unittest.TestCase):
 def test_boundary(self):
  self.assertEqual(season(date(2027,2,28))[0],'T01')
  self.assertEqual(season(date(2027,3,1))[0],'T02')
 def test_archive(self):
  c=sqlite3.connect(':memory:');c.row_factory=sqlite3.Row
  c.execute('CREATE TABLE profiles(uid TEXT PRIMARY KEY,state TEXT)');schema(c)
  c.execute('INSERT INTO profiles VALUES(?,?)',('u',json.dumps({'completions':{'q@2027-02-28':{'date':'2027-02-28','xp':25},'q@2027-03-01':{'date':'2027-03-01','xp':50}}})))
  close_seasons(c,date(2027,3,1));close_seasons(c,date(2027,3,1))
  self.assertEqual([tuple(r) for r in c.execute('SELECT season_id,xp FROM season_results')],[('T01',25)])
 def test_pending(self):
  q={'id':'q','start':'2026-12-01','frequency':'repeat','months':[12],'weekdays':[3]}
  self.assertEqual(pending({'quests':[q]},date(2026,12,9)),[q])
  self.assertEqual(pending({'quests':[q],'completions':{'q@2026-12-09':{}}},date(2026,12,9)),[])
if __name__=='__main__':unittest.main()
