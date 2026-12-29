import json
import time
from datetime import date
from unittest import TestCase
from unittest.mock import patch
from tempfile import TemporaryDirectory
from pathlib import Path
from fastapi import HTTPException
import main


class Base(TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        db = patch.object(main, 'DB', str(Path(tmp.name) / 'test.sqlite'))
        db.start()
        self.addCleanup(db.stop)
        clock = patch.object(main, 'today_madrid', lambda: date(2026, 12, 28))
        clock.start()
        self.addCleanup(clock.stop)
        with main.db() as c:
            c.executemany('INSERT INTO profiles(uid,name,code) VALUES(?,?,?)',
                          [('A', 'Ana', 'AAA001'), ('B', 'Luis', 'BBB002'), ('C', 'Eva', 'CCC003')])
            c.execute("INSERT INTO links VALUES('A','B',1)")
            c.execute("INSERT INTO links VALUES('C','A',0)")

    def fails(self, code, call, *args):
        with self.assertRaises(HTTPException) as fail:
            call(*args)
        self.assertEqual(fail.exception.status_code, code)


class Profiles(Base):
    def setUp(self):
        super().setUp()
        state = {
            'completions': {
                'a@2026-12-28': {'date': '2026-12-28', 'xp': 100},
                'b@2026-12-01': {'date': '2026-12-01', 'xp': 50},
                'c@2026-11-02': {'date': '2026-11-02', 'xp': 25},
                'd@2027-01-05': {'date': '2027-01-05', 'xp': 100},
            },
            'showcase': {'earned': ['first', 'done50'], 'pinned': ['done50']},
            'notes': ['privado'],
        }
        with main.db() as c:
            c.execute('UPDATE profiles SET state=? WHERE uid=?', (json.dumps(state), 'B'))
            c.execute("INSERT INTO profile_bios VALUES('B','Hola')")

    def private(self, uid, value=True):
        main.privacy(main.Privacy(private=value), uid)

    def test_accounts_are_public_until_changed(self):
        profile = main.profile('B')
        self.assertEqual((profile['private'], profile['visible']), (False, True))
        stranger = main.person_profile('luis', 'C')
        self.assertEqual((stranger['relation'], stranger['open'], stranger['bio']),
                         ('none', True, 'Hola'))

    def test_numbers_and_badges_without_tasks_or_notes(self):
        main.save_card(main.Card(streak=4), 'B')
        item = main.person_profile('Luis', 'A')
        self.assertEqual((item['xp'], item['completed'], item['week_xp'], item['season_xp']),
                         (175, 3, 100, 150))
        self.assertEqual((item['streak'], item['streak_day']), (4, '2026-12-28'))
        self.assertEqual(item['badges'], {'earned': ['first', 'done50'], 'pinned': ['done50']})
        self.assertNotIn('privado', json.dumps(item))
        self.assertNotIn('completions', json.dumps(item))

    def test_private_is_closed_to_strangers_but_not_to_friends(self):
        self.private('B')
        self.assertEqual(main.person_profile('Luis', 'C'),
                         {'name': 'Luis', 'private': True, 'relation': 'none', 'open': False})
        self.assertTrue(main.person_profile('Luis', 'A')['open'])
        self.fails(404, main.friend_avatar, 'Luis', 'C')
        self.assertIn('avatar_base64', main.friend_avatar('Luis', 'A'))
        self.private('B', False)
        self.assertIn('avatar_base64', main.friend_avatar('Luis', 'C'))

    def test_a_request_opens_your_profile_only_to_that_person(self):
        self.private('C')
        self.private('A')
        # Eva ha pedido amistad a Ana: Ana puede ver quién es, no al revés.
        seen = main.person_profile('Eva', 'A')
        self.assertEqual((seen['relation'], seen['open']), ('incoming', True))
        asked = main.person_profile('Ana', 'C')
        self.assertEqual((asked['relation'], asked['open']), ('outgoing', False))

    def test_search_by_code_but_not_yourself(self):
        self.assertEqual(main.person_profile('BBB002', 'C')['name'], 'Luis')
        self.fails(404, main.person_profile, 'nadie', 'A')
        self.fails(404, main.person_profile, 'Ana', 'A')

    def test_hidden_badges_stay_hidden(self):
        self.assertEqual(main.shown_badges({'showcase': {'earned': ['first'], 'hideAchievements': True}}),
                         {'earned': [], 'pinned': None})

    def test_old_switch_still_works(self):
        main.visibility(main.Visibility(visible=False), 'B')
        self.assertTrue(main.profile('B')['private'])

    def test_an_existing_database_gains_the_column(self):
        with main.db() as c:
            c.execute('ALTER TABLE profiles DROP COLUMN private')
        self.assertFalse(main.profile('A')['private'])


class DeleteAccount(Base):
    def fill(self):
        main.rename(main.ProfileChange(name='Ana', bio='Hola'), 'A')
        main.write_settings(main.Settings(settings={'x': 1}), 'A')
        main.save_card(main.Card(streak=2), 'A')
        main.create_challenge(main.NewChallenge(name='Luis', kind='xp', days=3), 'A')
        with main.db() as c:
            for uid in ('A', 'B'):
                c.execute('INSERT INTO snapshots VALUES(?,1,?)', (uid, '{}'))
                c.execute('INSERT INTO friend_aliases VALUES(?,?)', ('OLD' + uid, uid))
                c.execute("INSERT INTO avatars VALUES(?,'x','now')", (uid,))
                c.execute("INSERT INTO season_awards VALUES(?,'T01','Oro','2026')", (uid,))

    def rows(self, uid):
        found = []
        with main.db() as c:
            for table, columns in main.PERSONAL_TABLES:
                for column in columns:
                    if c.execute(f'SELECT 1 FROM {table} WHERE {column}=?', (uid,)).fetchone():
                        found.append(table)
        return found

    def test_removes_everything_of_one_person(self):
        self.fill()
        before = self.rows('B')
        with patch.object(main, 'ensure_firebase'), patch.object(main.auth, 'delete_user') as gone:
            self.assertEqual(main.delete_account('A'), {'ok': True, 'auth_deleted': True})
        gone.assert_called_once_with('A')
        self.assertEqual(self.rows('A'), [])
        # Lo de los demás sigue ahí, salvo lo que compartían con quien se va.
        after = self.rows('B')
        self.assertIn('profiles', after)
        self.assertIn('avatars', after)
        self.assertEqual([t for t in before if t not in after], ['links', 'challenges'])
        # El nombre queda libre.
        self.assertTrue(main.username('Ana', 'B')['available'])

    def test_every_table_with_people_is_listed(self):
        listed = {table for table, _ in main.PERSONAL_TABLES}
        with main.db() as c:
            for (table,) in c.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall():
                columns = {r[1] for r in c.execute(f'PRAGMA table_info({table})')}
                if columns & {'uid', 'sender', 'receiver', 'creator', 'rival', 'blocker', 'blocked'}:
                    self.assertIn(table, listed)

    def test_a_late_request_does_not_bring_it_back(self):
        with patch.object(main, 'ensure_firebase'), patch.object(main.auth, 'delete_user'):
            main.delete_account('A')
        with patch.object(main, 'verified_token', lambda _: {'uid': 'A'}):
            self.fails(401, main.identity, 'Bearer old')
        with main.db() as c:
            self.assertIsNone(c.execute("SELECT 1 FROM profiles WHERE uid='A'").fetchone())

    def test_the_app_can_finish_if_the_server_cannot_remove_the_sign_in(self):
        with patch.object(main, 'ensure_firebase'), \
                patch.object(main.auth, 'delete_user', side_effect=ValueError('no permission')), \
                self.assertLogs(level='ERROR'):
            self.assertEqual(main.delete_account('A'), {'ok': True, 'auth_deleted': False})
        self.assertEqual(self.rows('A'), [])
        with patch.object(main, 'verified_token', lambda _: {'uid': 'A'}):
            self.assertEqual(main.identity('Bearer retry'), 'A')

    def test_needs_a_recent_sign_in(self):
        for age, ok in [(5, True), (3600, False)]:
            token = {'uid': 'A', 'auth_time': time.time() - age}
            with patch.object(main, 'verified_token', lambda _: token):
                if ok:
                    self.assertEqual(main.fresh_identity('Bearer x'), 'A')
                else:
                    self.fails(403, main.fresh_identity, 'Bearer x')
        with patch.object(main, 'verified_token', lambda _: {'uid': 'A'}):
            self.fails(403, main.fresh_identity, 'Bearer x')
