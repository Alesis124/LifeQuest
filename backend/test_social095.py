from pathlib import Path
from unittest import TestCase
from unittest.mock import patch
from tempfile import TemporaryDirectory
from fastapi import HTTPException
import main

class SocialTest(TestCase):
    def setUp(self):
        tmp=TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        db=patch.object(main,'DB',str(Path(tmp.name)/'isolated.sqlite'))
        db.start()
        self.addCleanup(db.stop)
        with main.db() as c:
            c.executemany('INSERT INTO profiles(uid,name,code) VALUES(?,?,?)',[
                ('a','Sol','AABB1234DE'),('b','Vera','ABCD3MNO4Q5Z'),('c','Noa','123ABC4567')])

    def test_request_before_and_after_first_profile_fetch(self):
        with main.db() as c:
            for code in ('L0AA BB12 34DE', 'l0aabb1234de','aabb1234de'):
                self.assertEqual(main.target(c,code,'b'),'a')
        self.assertEqual(main.profile('a')['code'],'L0AABB1234DE')
        main.rename(main.Name(name='Sol_20'),'a')
        self.assertEqual(main.profile('a')['code'],'L0AABB1234DE')
        main.request(main.Name(name='aabb1234de'),'b')
        main.accept(main.Name(name='Vera'),'a')
        self.assertEqual(main.friends('b')[0]['accepted'],1)
        self.assertEqual(len(main.ranking('day','b')),1)
        main.visibility(main.Visibility(visible=True),'a')
        self.assertEqual(len(main.ranking('day','b')),2)
        main.remove(main.Name(name='L0AA BB12 34DE'),'b')
        self.assertEqual(main.friends('a'),[])

    def test_reserved_names_ambiguous_targets_self_and_unchanged_id(self):
        with self.assertRaises(HTTPException):main.rename(main.Name(name='l0aabb1234de'),'b')
        with self.assertRaises(HTTPException):main.request(main.Name(name='L0AABB1234DE'),'a')
        self.assertEqual(main.profile('b')['code'],'ABCD3MNO4Q5Z')
        with main.db() as c:
            c.execute("UPDATE profiles SET name='L0AABB1234DE' WHERE uid='c'")
        self.assertNotEqual(main.profile('a')['code'],'L0AABB1234DE')
        with self.assertRaises(HTTPException):main.request(main.Name(name='L0AABB1234DE'),'b')
        self.assertEqual(main.friends('b'),[])

    def test_already_migrated(self):
        with main.db() as c:
            c.execute("INSERT INTO friend_aliases(code,uid) VALUES('ABCDEABCDE','b')")
            self.assertEqual(main.target(c,'l0abcdeabcde','a'),'b')
