"""Push copies the saved draft. It must not re-apply scale / hue or rewrite Studio."""
from __future__ import annotations

import io
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import catalog
import engine


class PushCopyTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.work = self.tmp / "work"
        self.game = self.tmp / "game"
        self.fighters = self.game / "data" / "fighters"
        self.assets = self.game / "assets" / "fighters"
        self.fighters.mkdir(parents=True)
        self.assets.mkdir(parents=True)
        self.work.mkdir()
        (self.game / "data").mkdir(parents=True, exist_ok=True)
        self._orig = {
            "WORK": catalog.WORK,
            "CUSTOM": catalog.CUSTOM,
            "FIGHTERS": catalog.FIGHTERS,
            "ASSETS": catalog.ASSETS,
            "GAME": catalog.GAME,
            "ROSTER_PATH": catalog.ROSTER_PATH,
            "LIVE_PATH": catalog.LIVE_PATH,
        }
        catalog.WORK = self.work
        catalog.CUSTOM = self.work / "_custom"
        catalog.FIGHTERS = self.fighters
        catalog.ASSETS = self.assets
        catalog.GAME = self.game
        catalog.ROSTER_PATH = self.game / "data" / "roster.json"
        catalog.LIVE_PATH = self.game / "data" / "studio_live.json"
        catalog.save_json(catalog.ROSTER_PATH, [])
        engine.WORK = catalog.WORK
        engine.CUSTOM = catalog.CUSTOM
        engine.FIGHTERS = catalog.FIGHTERS
        engine.ASSETS = catalog.ASSETS
        engine.ROSTER_PATH = catalog.ROSTER_PATH
        engine.HIST_ROOT = catalog.WORK / "_history"
        self.fid = "push_copy_dummy"
        raw = engine._blank_fighter(self.fid)
        catalog.save_json(self.fighters / f"{self.fid}.json", raw)

    def tearDown(self) -> None:
        for k, v in self._orig.items():
            setattr(catalog, k, v)
        engine.WORK = catalog.WORK
        engine.CUSTOM = catalog.CUSTOM
        engine.FIGHTERS = catalog.FIGHTERS
        engine.ASSETS = catalog.ASSETS
        engine.ROSTER_PATH = catalog.ROSTER_PATH
        import shutil
        shutil.rmtree(self.tmp, ignore_errors=True)

    def _png(self, color=(40, 180, 80, 255)) -> bytes:
        im = Image.new("RGBA", (80, 120), (0, 0, 0, 0))
        for y in range(20, 110):
            for x in range(20, 60):
                im.putpixel((x, y), color)
        buf = io.BytesIO()
        im.save(buf, format="PNG")
        return buf.getvalue()

    def _seed_clip(self) -> dict:
        return engine.add_frames(self.fid, "idle", [("00.png", self._png())], "clip", mode="replace")

    def test_push_does_not_change_draft_or_source(self) -> None:
        entry = self._seed_clip()
        engine.apply_scale(self.fid, "idle", None, 1.35, "clip", commit=False)
        dest = catalog.draft_clip_dir(self.fid, "idle", "clip")
        fr = (catalog.load_manifest(self.fid)["clips"]["idle"]["frames"] or [])[0]
        draft = dest / fr["file"]
        source = engine._cel_source_path(self.fid, "idle", "clip", fr["file"])
        before_draft = draft.read_bytes()
        before_src = source.read_bytes()
        before_sx = float(fr.get("sx") or 1)
        engine.push_clip(self.fid, "idle", "clip", live=False)
        after = (catalog.load_manifest(self.fid)["clips"]["idle"]["frames"] or [])[0]
        self.assertEqual(draft.read_bytes(), before_draft)
        self.assertEqual(source.read_bytes(), before_src)
        self.assertAlmostEqual(float(after.get("sx") or 1), before_sx, places=4)
        game_png = catalog.game_clip_dir(self.fid, "idle", "clip") / "00.png"
        self.assertTrue(game_png.is_file())
        self.assertEqual(game_png.read_bytes(), before_draft)

    def test_hue_sets_look_without_rewriting_source(self) -> None:
        self._seed_clip()
        dest = catalog.draft_clip_dir(self.fid, "idle", "clip")
        fr = (catalog.load_manifest(self.fid)["clips"]["idle"]["frames"] or [])[0]
        source = engine._cel_source_path(self.fid, "idle", "clip", fr["file"])
        src0 = source.read_bytes()
        settings = {"hue_shift": 0.2, "sat_mul": 1.1, "val_mul": 1.0, "neutral_hue": 0, "neutral_amt": 0, "protect_skin": True}
        engine.apply_hue(self.fid, "idle", None, settings, "clip", commit=False)
        self.assertEqual(source.read_bytes(), src0)
        draft1 = (dest / fr["file"]).read_bytes()
        engine.apply_hue(self.fid, "idle", None, settings, "clip", commit=False)
        self.assertEqual(source.read_bytes(), src0)
        self.assertEqual((dest / fr["file"]).read_bytes(), draft1, "same hue must not stack")
        engine.push_clip(self.fid, "idle", "clip", live=False)
        self.assertEqual(source.read_bytes(), src0)
        self.assertEqual((dest / fr["file"]).read_bytes(), draft1)


    def test_stale_save_cannot_drop_a_clip(self) -> None:
        self._seed_clip()
        man = catalog.load_manifest(self.fid)
        man["clips"]["jab"] = {
            "kind": "clip",
            "frames": [{"id": "jab1", "file": "nope.png", "ticks": 3}],
        }
        catalog.save_manifest(self.fid, man)
        stale = catalog.load_manifest(self.fid)
        del stale["clips"]["jab"]
        catalog.save_manifest(self.fid, stale)
        self.assertIn("jab", catalog.load_manifest(self.fid)["clips"])

    def test_revert_can_still_drop_a_clip(self) -> None:
        self._seed_clip()
        man = catalog.load_manifest(self.fid)
        man["clips"]["jab"] = {
            "kind": "clip",
            "frames": [{"id": "jab1", "file": "nope.png", "ticks": 3}],
        }
        catalog.save_manifest(self.fid, man)
        engine.revert_clip(self.fid, "jab", "clip")
        self.assertNotIn("jab", catalog.load_manifest(self.fid)["clips"])
        self.assertIn("idle", catalog.load_manifest(self.fid)["clips"])

    def test_undo_restores_scale(self) -> None:
        self._seed_clip()
        before = engine.checkpoint_fighter(self.fid)
        fr = (catalog.load_manifest(self.fid)["clips"]["idle"]["frames"] or [])[0]
        dest = catalog.draft_clip_dir(self.fid, "idle", "clip")
        original = (dest / fr["file"]).read_bytes()
        engine.apply_scale(self.fid, "idle", None, 0.8, "clip", commit=False)
        scaled = catalog.load_manifest(self.fid)
        sx = float(scaled["clips"]["idle"]["frames"][0]["sx"])
        self.assertAlmostEqual(sx, 0.8, places=3)
        self.assertNotEqual((dest / fr["file"]).read_bytes(), original)
        rev = int(scaled.get("rev") or 0)
        engine.restore_checkpoint(self.fid, before["id"], expect_rev=rev)
        restored = catalog.load_manifest(self.fid)
        back = restored["clips"]["idle"]["frames"][0]
        self.assertTrue(back.get("sx") in (None, 1, 1.0) or abs(float(back.get("sx") or 1) - 1) < 0.001)
        self.assertEqual((dest / fr["file"]).read_bytes(), original)

    def test_old_undo_cannot_replace_newer_work(self) -> None:
        self._seed_clip()
        rev = int(catalog.load_manifest(self.fid).get("rev") or 0)
        cp = engine.checkpoint_fighter(self.fid)
        catalog.save_manifest(self.fid, catalog.load_manifest(self.fid))
        with self.assertRaises(ValueError):
            engine.restore_checkpoint(self.fid, cp["id"], expect_rev=rev)
        self.assertTrue((catalog.WORK / self.fid / "manifest.json").is_file())


if __name__ == "__main__":
    unittest.main()
