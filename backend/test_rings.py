import json
import sqlite3
import unittest
import avatars
from state_schema import validated_json
from merge import merge


class Rings(unittest.TestCase):
    def test_share_only_color_and_only_after_accepting(self):
        c = sqlite3.connect(":memory:")
        self.addCleanup(c.close)
        c.executescript(
            "CREATE TABLE profiles(uid TEXT PRIMARY KEY,state TEXT);"
            "CREATE TABLE links(sender TEXT,receiver TEXT,accepted INTEGER);"
        )
        avatars.schema(c)
        c.execute(
            "INSERT INTO profiles VALUES(?,?)",
            ("a", json.dumps({"notes": ["private"], "avatarRing": "none"})),
        )
        c.execute("INSERT INTO links VALUES('a','b',0)")
        self.assertIsNone(avatars.shared_avatar(c, "b", "a"))
        c.execute("UPDATE links SET accepted=1")
        self.assertEqual(
            avatars.shared_avatar(c, "b", "a"), {"avatar_base64": None, "avatarRing": "none"}
        )
        c.execute("UPDATE profiles SET state=?", (json.dumps({"avatarRing": "private"}),))
        self.assertEqual(avatars.shared_avatar(c, "b", "a"), {"avatar_base64": None})

    def test_merge_and_validate(self):
        before = dict(quests=[], completions={}, frame="default", notes=[])
        a = dict(before, avatarRing="blue")
        b = dict(before, notes=["uno"])
        self.assertEqual(
            json.loads(validated_json(merge(before, a, b))), dict(b, avatarRing="blue")
        )
