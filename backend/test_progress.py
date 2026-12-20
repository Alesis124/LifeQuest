import unittest
from seasonal import level_for


class ProgressTests(unittest.TestCase):
    def test_level_boundaries(self):
        for season, step in [(False, 5), (True, 1)]:
            xp = 0
            for level in range(1, 2001):
                self.assertEqual(level_for(xp, season=season), level)
                xp += 200 + (level - 1) * step
                self.assertEqual(level_for(xp - 1, season=season), level)

    def test_season_does_not_use_career_curve(self):
        self.assertEqual(level_for(401), 2)
        self.assertEqual(level_for(401, season=True), 3)
        self.assertEqual(level_for(24651, season=True), 100)


class FriendLevelTests(unittest.TestCase):
    def test_only_accepted_visible_contacts_show_levels(self):
        import json
        import tempfile
        from datetime import datetime
        from pathlib import Path
        from unittest.mock import patch
        from zoneinfo import ZoneInfo
        import main
        today = datetime.now(ZoneInfo("Europe/Madrid")).date().isoformat()
        state = json.dumps({"completions": {
            f"{i}@{today}": {"date": today, "xp": 100 if i < 6 else 10}
            for i in range(7)
        }})
        with tempfile.TemporaryDirectory() as d, patch.object(main, "DB", str(Path(d) / "test.sqlite")):
            with main.db() as c:
                c.executemany("INSERT INTO profiles(uid,name,code,state) VALUES(?,?,?,?)",
                              [("a","Ana","AAA001",state),("b","Dani","ZZZ002",state)])
            main.request(main.Name(name="ZZZ002"), "a")
            self.assertEqual(len(main.ranking("season", "a")), 1)
            main.accept(main.Name(name="Ana"), "b")
            self.assertEqual(len(main.ranking("season", "a")), 1)
            main.visibility(main.Visibility(visible=True), "b")
            rows = main.ranking("season", "a")
            friend = next(r for r in rows if r["name"] == "Dani")
            self.assertEqual((friend["level"], friend["season_level"]), (3, 4))
            self.assertEqual(set(friend), {"name", "level", "season_level", "xp", "streak"})
            main.remove(main.Name(name="Ana"), "b")
            self.assertEqual(len(main.ranking("season", "a")), 1)
