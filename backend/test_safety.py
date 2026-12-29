import json
import sqlite3
import subprocess
import sys
import time
from pathlib import Path
from unittest.mock import patch

from fastapi import HTTPException

import backup
import main
from test_account import Base


class Blocking(Base):
    def test_a_blocked_person_cannot_find_you_or_ask_again(self):
        main.block(main.Name(name='Eva'), 'A')
        with main.db() as c:
            self.assertIsNone(c.execute("SELECT 1 FROM links WHERE sender='C'").fetchone())
        for call in (main.person_profile, main.friend_avatar):
            self.fails(404, call, 'Ana', 'C')
        self.fails(404, main.request, main.Name(name='Ana'), 'C')
        self.fails(404, main.request, main.Name(name='AAA001'), 'C')
        self.assertEqual(main.blocked_people('A'), [{'name': 'Eva'}])
        # Quien bloquea sigue viendo a quién, pero sin sus datos.
        self.assertEqual(main.person_profile('Eva', 'A'),
                         {'name': 'Eva', 'private': False, 'relation': 'blocked', 'open': False})
        self.fails(409, main.request, main.Name(name='Eva'), 'A')

    def test_blocking_ends_friendship_and_challenges(self):
        main.create_challenge(main.NewChallenge(name='Luis', kind='xp', days=3), 'A')
        main.block(main.Name(name='Ana'), 'B')
        self.assertEqual(main.friends('A'), [{'name': 'Eva', 'accepted': 0, 'outgoing': 0}])
        with main.db() as c:
            self.assertIsNone(c.execute('SELECT 1 FROM challenges').fetchone())

    def test_unblocking_restores_nothing_but_allows_asking(self):
        main.block(main.Name(name='Luis'), 'A')
        # Bloqueo mutuo: se puede deshacer el propio aunque siga el ajeno.
        with main.db() as c:
            c.execute("INSERT INTO blocks VALUES('B','A')")
        main.unblock(main.Name(name='luis'), 'A')
        self.assertEqual(main.blocked_people('A'), [])
        self.fails(404, main.person_profile, 'Luis', 'A')
        main.unblock(main.Name(name='Ana'), 'B')
        self.assertEqual(main.person_profile('Luis', 'A')['relation'], 'none')
        main.request(main.Name(name='Luis'), 'A')
        self.assertEqual(main.person_profile('Ana', 'B')['relation'], 'incoming')


class Limits(Base):
    def test_too_many_lookups_wait(self):
        clock = [1000.0]
        with patch.object(main.time, 'monotonic', lambda: clock[0]):
            for _ in range(30):
                main.person_profile('Luis', 'A')
            with self.assertRaises(HTTPException) as fail:
                main.person_profile('Luis', 'A')
            self.assertEqual(fail.exception.status_code, 429)
            self.assertEqual(fail.exception.headers['Retry-After'], '61')
            # Cada persona lleva su cuenta y pasado un minuto se puede otra vez.
            main.person_profile('Ana', 'B')
            clock[0] += 61
            main.person_profile('Luis', 'A')

    def test_requests_are_limited_even_when_they_fail(self):
        for _ in range(10):
            self.fails(404, main.request, main.Name(name='nadie'), 'A')
        self.fails(429, main.request, main.Name(name='Luis'), 'A')

    def test_unanswered_requests_have_a_ceiling(self):
        with main.db() as c:
            c.executemany('INSERT INTO links VALUES(?,?,0)', [('A', f'x{i}') for i in range(main.MAX_PENDING)])
        with self.assertRaises(HTTPException) as fail:
            main.request(main.Name(name='Luis'), 'A')
        self.assertEqual(fail.exception.detail, 'Too many pending requests')


class Notices(Base):
    def key(self, uid):
        return main.create_notice_key(uid)['key']

    def read(self, key):
        return main.notices('Notice ' + key)

    def test_a_key_only_reads_what_is_waiting(self):
        main.create_challenge(main.NewChallenge(name='Ana', kind='habit', title='Leer', days=5), 'B')
        found = self.read(self.key('A'))
        self.assertEqual(found['requests'], ['Eva'])
        self.assertEqual([(d['name'], d['kind'], d['title'], d['days']) for d in found['challenges']],
                         [('Luis', 'habit', 'Leer', 5)])
        # Ana fue quien se lo pidió a Luis; la de Eva sigue sin contestar.
        self.assertEqual(found['accepted'], ['Luis'])
        self.assertEqual(self.read(self.key('C'))['accepted'], [])
        main.accept(main.Name(name='Eva'), 'A')
        self.assertEqual(self.read(self.key('C'))['accepted'], ['Ana'])

    def test_wrong_removed_and_old_keys_are_refused(self):
        self.fails(401, main.notices, '')
        self.fails(401, self.read, 'x' * 43)
        key = self.key('A')
        with main.db() as c:
            self.assertNotIn(key, json.dumps([tuple(r) for r in c.execute('SELECT * FROM notice_keys')]))
        # Nadie más puede quitarla.
        main.remove_notice_key(main.NoticeKey(key=key), 'B')
        self.read(key)
        main.remove_notice_key(main.NoticeKey(key=key), 'A')
        self.fails(401, self.read, key)
        keys = [self.key('A') for _ in range(6)]
        self.fails(401, self.read, keys[0])
        self.read(keys[-1])

    def test_a_deleted_account_leaves_no_key_or_block(self):
        key = self.key('A')
        main.block(main.Name(name='Eva'), 'A')
        with patch.object(main, 'ensure_firebase'), patch.object(main.auth, 'delete_user'):
            main.delete_account('A')
        self.fails(401, self.read, key)
        with main.db() as c:
            self.assertIsNone(c.execute('SELECT 1 FROM blocks').fetchone())


class Backups(Base):
    def test_the_copy_is_complete_and_readable(self):
        done = subprocess.run([sys.executable, str(Path(backup.__file__))], capture_output=True,
                              env={'DB_PATH': main.DB}, check=True)
        restored = Path(main.DB).with_name('restaurada.db')
        restored.write_bytes(done.stdout)
        c = sqlite3.connect(restored)
        try:
            self.assertEqual(c.execute('SELECT count(*) FROM profiles').fetchone()[0], 3)
        finally:
            c.close()
