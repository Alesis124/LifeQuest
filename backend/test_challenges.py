import json
from datetime import date
from unittest import TestCase
from unittest.mock import patch
from tempfile import TemporaryDirectory
from pathlib import Path
from fastapi import HTTPException
import main


def done(*items):
    return json.dumps({'completions': {f'{i}@{d}': {'date': d, 'xp': xp} for i, d, xp in items}})


class Challenges(TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        db = patch.object(main, 'DB', str(Path(tmp.name) / 'test.sqlite'))
        db.start()
        self.addCleanup(db.stop)
        clock = patch.object(main, 'today_madrid', lambda: self.today)
        clock.start()
        self.addCleanup(clock.stop)
        self.today = date(2026, 12, 28)
        with main.db() as c:
            c.executemany('INSERT INTO profiles(uid,name,code) VALUES(?,?,?)',
                          [('A', 'Ana', 'AAA001'), ('B', 'Luis', 'BBB002'), ('C', 'Eva', 'CCC003')])
            c.execute("INSERT INTO links VALUES('A','B',1)")

    def new(self, **changes):
        value = {'name': 'Luis', 'kind': 'xp', 'days': 3, **changes}
        main.create_challenge(main.NewChallenge(**value), 'A')

    def state(self, uid, raw):
        with main.db() as c:
            c.execute('UPDATE profiles SET state=? WHERE uid=?', (raw, uid))

    def fails(self, code, call, *args):
        with self.assertRaises(HTTPException) as fail:
            call(*args)
        self.assertEqual(fail.exception.status_code, code)

    def test_only_the_invited_friend_accepts(self):
        self.new()
        item = main.challenges('B')[0]
        self.assertTrue(item['incoming'])
        self.assertFalse(item['accepted'])
        self.fails(404, main.accept_challenge, item['id'], 'A')
        self.fails(404, main.accept_challenge, item['id'], 'C')
        main.accept_challenge(item['id'], 'B')
        self.assertEqual(main.challenges('A')[0]['start'], '2026-12-28')
        self.assertEqual(main.challenges('A')[0]['end'], '2026-12-30')
        self.assertEqual(main.challenges('C'), [])

    def test_xp_counts_only_inside_the_dates(self):
        self.new()
        main.accept_challenge(1, 'B')
        self.state('A', done(('a', '2026-12-27', 100), ('b', '2026-12-28', 50), ('c', '2026-12-29', 25), ('d', '2026-12-29', 7)))
        self.state('B', done(('a', '2026-12-30', 100), ('b', '2026-12-31', 100)))
        item = main.challenges('A')[0]
        self.assertEqual((item['mine'], item['theirs'], item['over'], item['left']), (75, 100, False, 3))
        self.today = date(2026, 12, 31)
        item = main.challenges('B')[0]
        self.assertEqual((item['mine'], item['theirs'], item['over'], item['left']), (100, 75, True, 0))

    def test_habit_counts_days_of_its_own_task(self):
        self.new(kind='habit', title='  Caminar   30 min ', days=7)
        main.accept_challenge(1, 'B')
        self.state('A', done(('reto-f1', '2026-12-28', 25), ('reto-f1', '2026-12-29', 25), ('otra', '2026-12-30', 25), ('reto-f12', '2026-12-31', 25)))
        item = main.challenges('A')[0]
        self.assertEqual((item['title'], item['mine'], item['theirs']), ('Caminar 30 min', 2, 0))

    def test_strangers_and_bad_values_are_refused(self):
        self.fails(403, main.create_challenge, main.NewChallenge(name='Eva', kind='xp', days=3), 'A')
        for bad in ({'kind': 'otro'}, {'days': 0}, {'days': 31}, {'kind': 'habit', 'title': '  '}):
            with self.subTest(bad):
                self.fails(422, main.create_challenge, main.NewChallenge(**{'name': 'Luis', 'kind': 'xp', 'days': 3, **bad}), 'A')

    def test_limit_and_removal(self):
        for _ in range(5):
            self.new()
        self.fails(409, self.new)
        self.fails(404, main.remove_challenge, 1, 'C')
        main.remove_challenge(1, 'B')
        self.new()
        with main.db() as c:
            c.execute('DELETE FROM links')
        self.assertEqual(main.challenges('A'), [])
