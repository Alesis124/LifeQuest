from unittest import TestCase
from unittest.mock import patch
from tempfile import TemporaryDirectory
from pathlib import Path
from fastapi import HTTPException
import main

class Onboarding(TestCase):
    def setUp(self):
        tmp=TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        db=patch.object(main,'DB',str(Path(tmp.name)/'test.sqlite'))
        db.start()
        self.addCleanup(db.stop)
        with main.db() as c:
            c.executemany('INSERT INTO profiles(uid,name,code) VALUES(?,?,?)',[('A','Ana','AAA001'),('B','Luis','BBB002')])

    def test_username_availability_ignores_case_and_own_name(self):
        self.assertEqual(main.username('Marta','A'),{'valid':True,'available':True})
        self.assertFalse(main.username('lUiS','A')['available'])
        self.assertTrue(main.username('Ana','A')['available'])
        self.assertFalse(main.username('bbb002','A')['available'])
        self.assertEqual(main.username('a b','A'),{'valid':False,'available':False})

    def test_duplicate_username_is_refused(self):
        with self.assertRaises(HTTPException) as fail:
            main.rename(main.ProfileChange(name='LUIS'),'A')
        self.assertEqual(fail.exception.status_code,409)

    def test_settings_are_private_and_replaced(self):
        self.assertEqual(main.read_settings('A'),{'settings':{}})
        value={'birthdays':True,'calendars':[{'id':3,'account':'ana@example.invalid','label':'Cumpleaños'}]}
        main.write_settings(main.Settings(settings=value),'A')
        self.assertEqual(main.read_settings('A'),{'settings':value})
        self.assertEqual(main.read_settings('B'),{'settings':{}})
        main.write_settings(main.Settings(settings={'birthdays':False}),'A')
        self.assertEqual(main.read_settings('A'),{'settings':{'birthdays':False}})

    def test_settings_have_a_limit(self):
        with self.assertRaises(HTTPException) as fail:
            main.write_settings(main.Settings(settings={'x':'a'*100001}),'A')
        self.assertEqual(fail.exception.status_code,413)
