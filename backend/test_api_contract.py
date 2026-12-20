from unittest import TestCase
from unittest.mock import patch
from tempfile import TemporaryDirectory
from pathlib import Path
from fastapi import HTTPException
from copy import deepcopy
import main

class ApiContract(TestCase):
    def setUp(self):
        tmp=TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        db=patch.object(main,'DB',str(Path(tmp.name)/'test.sqlite'))
        db.start()
        self.addCleanup(db.stop)
        with main.db() as c:
            c.executemany('INSERT INTO profiles(uid,name,code) VALUES(?,?,?)',[('A','Ana','AAA001'),('B','Luis','BBB002')])
        self.base={'quests':[{'id':'one','title':'Regar','start':'2026-12-17','weekdays':[1,3,5]}],
                   'completions':{},'checks':{},'notes':[]}

    def save(self,state,revision=0):
        return main.save(main.Snapshot(state=state,revision=revision),'A')

    def test_friend_codes(self):
        value=main.profile('B')['code']
        self.assertRegex(value,r'^(?=.*[A-Z])(?=.*[0-9])[A-Z0-9]{12}$')
        self.assertEqual(value, main.profile('B')['code'])
        self.assertNotEqual(value,main.profile('A')['code'])
        with main.db() as c:
            for text in [value.lower(), 'bbb002','Luis']:
                self.assertEqual(main.target(c,text,'A'),'B')
        for text in [value,'BBB002']:
            with self.assertRaises(HTTPException):main.rename(main.Name(name=text), 'A')
        main.rename(main.Name(name='Luis_2'),'B')
        self.assertEqual(value,main.profile('B')['code'])

    def test_safe_retry(self):
        first=self.save(self.base)
        self.assertEqual(self.save(self.base),first)
        self.assertEqual(main.state('A')['revision'],1)

    def test_broken_dates(self):
        for v in ['2026-02-29','2026-13-01','tomorrow','20261218',4]:
            self.base['quests'][0]['start']=v
            with self.assertRaises(HTTPException):self.save(self.base)
        self.assertEqual(main.state('A')['revision'],0)

    def test_invalid_fields(self):
        for k,v in [('time','24:00'),('items',[1]),('weekdays',[False]),('xp',-1),('interval',0),('required','yes'),('months',[13]),('frequency','unknown')]:
            obj=deepcopy(self.base);obj['quests'][0][k]=v
            with self.assertRaises(HTTPException):self.save(obj)

    def test_unique(self):
        self.base['quests']*=2
        with self.assertRaises(HTTPException):self.save(self.base)

    def test_reject_large(self):
        self.base['notes']=['x'*2000001]
        with self.assertRaises(HTTPException) as fail:self.save(self.base)
        self.assertEqual(fail.exception.status_code,413)

    def test_reconcile(self):
        self.save(self.base)
        remote=deepcopy(self.base);remote['notes']=['apuntes']
        self.save(remote,1)
        local=deepcopy(self.base);local['quests'][0]['title']='Estudiar'
        result=self.save(local,1)
        self.assertEqual(result['state']['notes'],remote['notes'])
        self.assertEqual(result['state']['quests'],local['quests'])
        self.assertEqual(result['revision'],3)

    def test_conflict(self):
        self.save(self.base)
        self.save(dict(self.base,notes=['uno']),1)
        with self.assertRaises(HTTPException) as fail:self.save(dict(self.base,notes=['dos']),1)
        self.assertEqual(fail.exception.status_code,409)
        self.assertEqual(main.state('A')['state']['notes'],['uno'])

    def test_reserve_names(self):
        for s in ['BBB002','user_123456789abc','Luis']:
            with self.assertRaises(HTTPException): main.rename(main.Name(name=s),'A')
        self.assertEqual(main.profile('A')['name'],'Ana')

    def test_link(self):
        main.request(main.Name(name='Luis'),'A')
        with self.assertRaises(HTTPException):main.request(main.Name(name='Ana'),'B')
        main.accept(main.Name(name='Ana'),'B')
        self.assertEqual(main.friends('A')[0]['accepted'],1)
        self.assertEqual(len(main.friends('B')),1)
