from unittest import TestCase
from unittest.mock import patch
from tempfile import TemporaryDirectory
from pathlib import Path
from pydantic import ValidationError
from fastapi import HTTPException
import main


class TestBio(TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        mock = patch.object(main, "DB", str(Path(tmp.name) / "test.sqlite"))
        mock.start()
        self.addCleanup(mock.stop)
        with main.db() as c:
            c.executemany(
                "INSERT INTO profiles(uid,name,code) VALUES(?,?,?)",
                [("A", "Ana", "AAA001"), ("B", "Luis", "BBB002")],
            )

    def test_edit_remove_and_visibility(self):
        self.assertEqual(main.profile("A")["bio"], "")
        main.rename(main.ProfileChange(name="Ana", bio="  🐈 Pintura y cine  "), "A")
        main.request(main.Name(name="Luis"), "A")
        self.assertNotIn("bio", main.friends("B")[0])
        main.accept(main.Name(name="Ana"), "B")
        self.assertEqual(main.friends("B")[0]["bio"], "🐈 Pintura y cine")
        main.rename(main.ProfileChange(name="Anita"), "A")
        self.assertEqual(main.profile("A")["bio"], "🐈 Pintura y cine")
        self.assertNotIn("bio", main.ranking("day", "A")[0])
        main.rename(main.ProfileChange(name="Anita", bio="  "), "A")
        self.assertNotIn("bio", main.friends("B")[0])
        self.assertEqual(main.profile("A")["bio"], "")
        main.remove(main.Name(name="Anita"), "B")
        self.assertEqual(main.friends("B"), [])

    def test_validation(self):
        with self.assertRaises(ValidationError):
            main.ProfileChange(name="Ana", bio="z" * 161)
        with self.assertRaises(HTTPException):
            main.rename(main.ProfileChange(name="Ana", bio="Hola\u202emundo"), "A")
        with self.assertRaises(HTTPException):
            main.rename(main.ProfileChange(name="Luis", bio="Hola"), "A")
        self.assertEqual(main.profile("A")["bio"], "")

    def test_existing_auto_handle(self):
        with main.db() as c:
            c.execute("UPDATE profiles SET name='user_0123456789ab' WHERE uid='A'")
        main.rename(main.ProfileChange(name="user_0123456789ab", bio="Hola"), "A")
        self.assertEqual(main.profile("A")["bio"], "Hola")
