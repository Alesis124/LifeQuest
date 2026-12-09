import unittest,sqlite3,json
from datetime import date
from merge import merge
from seasonal import schema,close_seasons
class MergeTests(unittest.TestCase):
 def test_independent_completions(self):
  self.assertEqual(merge({'completions':{}},{'completions':{'a':1}},{'completions':{'b':2}}),{'completions':{'a':1,'b':2}})
 def test_same_completion_not_duplicated(self):
  self.assertEqual(merge({}, {'a':1},{'a':1}),{'a':1})
 def test_conflict(self):
  with self.assertRaises(ValueError):merge({'x':1},{'x':2},{'x':3})
 def test_delete(self):
  self.assertEqual(merge({'a':1,'b':2},{'b':2},{'a':1,'b':3}),{'b':3})
 def test_quests(self):
  self.assertEqual(len(merge({'quests':[]},{'quests':[{'id':'a'}]},{'quests':[{'id':'b'}]})['quests']),2)
 def test_private_archive(self):
  c=sqlite3.connect(':memory:');c.row_factory=sqlite3.Row
  c.executescript('CREATE TABLE profiles(uid TEXT PRIMARY KEY,state TEXT,visible INTEGER); CREATE TABLE links(sender TEXT,receiver TEXT,accepted INTEGER);');schema(c)
  for uid,xp in [('a',25),('b',50),('c',100)]:c.execute('INSERT INTO profiles VALUES(?,?,1)',(uid,json.dumps({'completions':{'q@2027-02-28':{'date':'2027-02-28','xp':xp}}})))
  c.execute("INSERT INTO links VALUES('a','b',1)");close_seasons(c,date(2027,3,1));close_seasons(c,date(2027,3,1))
  self.assertEqual(c.execute("SELECT friend_position FROM season_results WHERE uid='a'").fetchone()[0],2)
  self.assertEqual(c.execute('SELECT COUNT(*) FROM season_awards').fetchone()[0],3)
