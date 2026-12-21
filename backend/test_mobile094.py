"""Fresh /state, two offline devices, imports and compatibility with 0.9.3."""
from tempfile import TemporaryDirectory
from pathlib import Path
from unittest import TestCase
from unittest.mock import patch
from fastapi import HTTPException
import main

class MultiDevice(TestCase):
    def setUp(self):
        temporary=TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        db=patch.object(main,'DB',str(Path(temporary.name)/'userdata.sqlite3'))
        db.start()
        self.addCleanup(db.stop)
        with main.db() as c:
            c.executemany('INSERT INTO profiles(uid,name,code) VALUES(?,?,?)',[('a','Lucia','12345678ABCD'),('b','Clara','09876543BCDE')])
        self.base={'quests':[{'id':'diaria','title':'Las macetas','start':'2026-12-01','frequency':'repeat','items':['Regar','Abonar']}],
                   'completions':{},'checks':{},'notes':[],'spent':10,'passes':['T01'],'claimed':['T01|1|2026']}
        self.key='diaria@2026-12-20'
        self.done={'date':'2026-12-20','xp':25}
        self.push({'revision':0,'state':self.base},True)
    def push(self,body,empty=False):
        return main.save(main.Snapshot(**body,only_empty=empty),'a')
    def test_import_never_replaces_account(self):
        with self.assertRaises(HTTPException) as error:self.push({'revision':0,'state':self.base},True)
        self.assertEqual(error.exception.status_code,409)
        self.assertEqual(main.state('a')['revision'],1)
        self.assertIsNone(main.state('b')['state'])
    def test_conflicting_subtasks_have_set_semantics(self):
        first,second=main.state('a'),main.state('a')
        first['state']['checks'][self.key]=[0]
        second['state']['checks'][self.key]=[1]
        self.push(first)
        self.push(second)
        self.assertEqual(main.state('a')['state']['checks'][self.key],[0,1])
    def test_same_day_is_awarded_once(self):
        first,second=main.state('a'),main.state('a')
        for d,t in [(first,'10:10'),(second,'12:32')]:
            d['state']['completions'][self.key]=dict(self.done,at=t)
            self.push(d)
        final=main.state('a')['state']
        self.assertEqual(len(final['completions']),1)
        self.assertEqual(final['claimed'],self.base['claimed'])
    def test_offline_later_changes_preserve_undo(self):
        d=main.state('a')
        d['state']['completions'][self.key]=self.done
        self.push(d)
        first,second=main.state('a'),main.state('a')
        del first['state']['completions'][self.key]
        self.push(first)
        second['state']['notes'].append('Segunda nota')
        self.push(second)
        after=main.state('a')['state']
        self.assertEqual(after['completions'],{})
        self.assertEqual(after['notes'],['Segunda nota'])
