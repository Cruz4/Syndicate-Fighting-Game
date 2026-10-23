"""One character job. The model cannot change combat numbers or publish itself."""
from __future__ import annotations

import hashlib
import io
import json
import shutil
import subprocess
import sys
import threading
import time
import traceback
from pathlib import Path

from PIL import Image

import catalog
import classify
import concept_expand
import design_qa
import director
import gen_guide
import image_client
import pack
import policy
import register
from paths import replace_file

PROMPT_VERSION = "guide-plan-1"

# States the background worker should pick up. User-wait states are excluded.
WORKER_STATES = frozenset({
    "queued", "designing", "locking_references",
    "generating_clips", "reviewing_clips", "repairing", "needs_review",
})


def _now() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


class Factory:
    def __init__(self, storage: Path):
        self.storage = Path(storage)
        self.root = self.storage / "forge"
        self.jobs = self.root / "jobs"
        self.jobs.mkdir(parents=True, exist_ok=True)
        self.lock = threading.RLock()
        self.cv = threading.Condition(self.lock)
        self._cancelled: set[str] = set()
        self._draw_secs: list[float] = []
        self._clear_stale()
        self._note_storage()
        try:
            self._refit_all()
        except Exception as exc:  # noqa: BLE001
            self.log("refit skipped: %s" % exc)
        self.thread = threading.Thread(target=self._loop, name="forge-worker", daemon=True)
        self.thread.start()

    def _note_storage(self) -> None:
        """Tell Sprite Studio where custom fighters live."""
        try:
            from paths import ROOT

            dest = ROOT / "tools" / "sprite_studio" / "workspace" / "forge_storage.txt"
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_text(str(self.storage.resolve()), encoding="utf-8")
        except OSError:
            pass

    def _refit_all(self) -> None:
        for folder in self.jobs.iterdir():
            if (folder / "fighter.json").is_file() and (folder / "job.json").is_file():
                try:
                    if self.load(folder.name).get("state") == "cancelled":
                        continue
                    self._refit(folder.name)
                except Exception as exc:  # noqa: BLE001
                    self.log("refit %s: %s" % (folder.name, exc))
        pub = self.storage / "forge" / "fighters"
        if not pub.is_dir():
            return
        for folder in pub.iterdir():
            if (folder / "fighter.json").is_file():
                try:
                    self._refit_public(folder.name)
                except Exception as exc:  # noqa: BLE001
                    self.log("refit public %s: %s" % (folder.name, exc))

    def _refit_public(self, fid: str) -> None:
        """Every shipped custom fighter: one display size, boxes from the current art."""
        path = self.storage / "forge" / "fighters" / fid / "fighter.json"
        doc = json.loads(path.read_text(encoding="utf-8"))
        changed = False
        if float(doc.get("scale") or 1) != 1.0 or int(doc.get("idle_top") or 0) != 320 or not doc.get("size_locked"):
            doc["scale"] = 1.0
            doc["idle_top"] = 320
            doc["size_locked"] = True
            changed = True
        if pack.refit_boxes(self.storage, doc, force=True):
            changed = True
        if changed:
            pack.write_public(self.storage, fid, doc)

    def _ensure_class(self, job: dict) -> dict:
        """Older jobs have no rolled stats. Give them a roll inside their class range."""
        if job.get("stats"):
            return job
        row = classify.row_for(str(job.get("template_id") or ""))
        if not row:
            return job
        stats = classify.roll_stats(row, job["id"])
        return self.update(job["id"], stats=stats, play_class=row["class"], class_blurb=row.get("blurb", ""))

    def _refit(self, job_id: str) -> None:
        """Stats inside the class range, and boxes measured from the real art."""
        job = self._ensure_class(self.load(job_id))
        work = self.jobs / job_id / "fighter.json"
        if not work.is_file():
            return
        doc = json.loads(work.read_text(encoding="utf-8"))
        changed = False
        if job.get("playable") and (self.storage / "forge" / "fighters" / job_id / "fighter.json").is_file() and not doc.get("playable"):
            doc["playable"] = True
            changed = True
        if job.get("stats") and doc.get("stats") != job["stats"]:
            doc["stats"] = job["stats"]
            changed = True
        if pack.scrub_foreign(doc, job_id):
            changed = True
        if pack.refit_boxes(self.storage, doc):
            changed = True
        if changed:
            work.write_text(json.dumps(doc), encoding="utf-8")
        try:
            self._publish_progress(job_id)
        except Exception as exc:  # noqa: BLE001
            self.log("publish %s: %s" % (job_id, exc))

    def _clear_stale(self) -> None:
        if not self.jobs.is_dir():
            return
        for folder in self.jobs.iterdir():
            path = folder / "job.json"
            if not path.is_file():
                continue
            try:
                job = json.loads(path.read_text(encoding="utf-8"))
            except json.JSONDecodeError:
                continue
            if job.get("running"):
                job["running"] = False
                attempts = int(job.get("design_attempts") or 0)
                limit = 6 if str(job.get("preset") or "") == "http" else 2
                if job.get("state") == "designing" and attempts >= limit:
                    job["state"] = "failed"
                    job["message"] = (
                        "Local SD never returned a design preview. Restart tools\\start_forge_local.bat, "
                        "then open this fighter and press ENTER to retry."
                    )
                path.write_text(json.dumps(job), encoding="utf-8")
            if job.get("state") == "cancelled":
                self._cancelled.add(str(job.get("id") or folder.name))

    def _is_cancelled(self, job_id: str) -> bool:
        if job_id in self._cancelled:
            return True
        try:
            return self.load(job_id).get("state") == "cancelled"
        except (OSError, json.JSONDecodeError, KeyError):
            return False

    def log(self, message: str) -> None:
        line = "%s %s\n" % (_now(), message)
        path = self.root / "server.log"
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("a", encoding="utf-8") as f:
            f.write(line)

    def _path(self, job_id: str) -> Path:
        return self.jobs / job_id / "job.json"

    def load(self, job_id: str) -> dict:
        return json.loads(self._path(job_id).read_text(encoding="utf-8"))

    def save(self, job: dict) -> None:
        dest = self._path(job["id"])
        dest.parent.mkdir(parents=True, exist_ok=True)
        tmp = dest.with_suffix(".tmp")
        tmp.write_text(json.dumps(job), encoding="utf-8")
        replace_file(tmp, dest)

    def _art_keys(self, job: dict) -> set:
        """Clips that really have this fighter's own pictures."""
        work = self.jobs / job["id"] / "fighter.json"
        if not work.is_file():
            return set()
        stamp = work.stat().st_mtime
        cache = getattr(self, "_art_cache", None)
        if cache is None:
            cache = self._art_cache = {}
        hit = cache.get(job["id"])
        if hit and hit[0] == stamp:
            return hit[1]
        try:
            doc = json.loads(work.read_text(encoding="utf-8"))
        except (json.JSONDecodeError, OSError):
            return set()
        keys = set()
        for key, clip in (doc.get("clips") or {}).items():
            own = "forge/fighters/%s/v1/%s/" % (job["id"], key)
            frames = [f for f in ((clip or {}).get("frames") or []) if own in str(f)]
            disk = self.storage / "forge" / "fighters" / job["id"] / "v1" / key
            n = len(frames)
            if disk.is_dir():
                n = max(n, len(pack.color_pngs(disk)))
            if n < 2:
                continue
            if frames and not self._cels_pass(job["id"], key, frames):
                continue
            keys.add(key)
        cache[job["id"]] = (stamp, keys)
        return keys

    def _identity_sha(self, job_id: str) -> str:
        ident = self.jobs / job_id / "identity.png"
        if not ident.is_file():
            return ""
        try:
            return hashlib.sha256(ident.read_bytes()).hexdigest()
        except OSError:
            return ""

    def _anchors_fresh(self, job_id: str, job: dict | None = None) -> bool:
        """Crouch / air anchors and fighter.json were drawn from the identity that is on disk now."""
        folder = self.jobs / job_id
        for need in ("identity.png", "crouch_anchor.png", "air_anchor.png", "fighter.json"):
            if not (folder / need).is_file():
                return False
        job = job or self.load(job_id)
        sha = self._identity_sha(job_id)
        if not sha:
            return False
        stamp = str(job.get("anchors_for") or "")
        if stamp:
            return stamp == sha
        # Older jobs never recorded which identity their anchors came from. Trust file order:
        # anchors drawn after the identity was saved belong to it.
        try:
            ident_t = (folder / "identity.png").stat().st_mtime
            ok = all((folder / n).stat().st_mtime >= ident_t for n in ("crouch_anchor.png", "air_anchor.png"))
        except OSError:
            return False
        if ok:
            self.update(job_id, anchors_for=sha)
        return ok

    def _wipe_derived(self, job_id: str, why: str) -> None:
        """A new identity makes every older anchor, sheet and cel wrong. Throw them out together.

        Keeping crouch_anchor.png from the previous preview is how the old fused body kept
        leaking into new clips.
        """
        folder = self.jobs / job_id
        for name in ("crouch_anchor.png", "air_anchor.png", "fighter.json", "contact.png"):
            try:
                (folder / name).unlink(missing_ok=True)
            except OSError:
                pass
        for sub in ("sheets", "poses", "refs"):
            shutil.rmtree(folder / sub, ignore_errors=True)
        public = self.storage / "forge" / "fighters" / job_id
        shutil.rmtree(public, ignore_errors=True)
        index_path = public.parent / "index.json"
        if index_path.is_file():
            try:
                data = json.loads(index_path.read_text(encoding="utf-8"))
                ids = [i for i in data.get("ids", []) if i != job_id]
                tmp = index_path.with_suffix(".tmp")
                tmp.write_text(json.dumps({"ids": ids}), encoding="utf-8")
                replace_file(tmp, index_path)
            except (json.JSONDecodeError, OSError):
                pass
        try:
            self._art_cache.pop(job_id, None)
        except AttributeError:
            pass
        self.update(
            job_id,
            accepted=[],
            qa_failed=[],
            cursor=0,
            speed_queue=False,
            clip_sigs={},
            geo_h={},
            playable=False,
            complete=False,
            fighter_id="",
            anchors_for="",
        )
        self.log("%s wiped anchors, sheets and cels: %s" % (job_id, why))

    def _gpu_wait_cb(self, job_id: str, what: str):
        """Status while the one GPU is taken by someone else. Resets the bar so it does not lie."""

        def cb(reason: str, waited: float) -> None:
            if self._is_cancelled(job_id):
                return
            self.update(
                job_id,
                draw_started=time.time(),
                message="Waiting for the GPU before the %s (%s so far): %s" % (what, self._eta_label(waited), reason[:120]),
            )

        return cb

    def _hold(self, job_id: str, seconds: float, message: str) -> None:
        """Park the job: the worker picks it up again after the hold, at the same clip."""
        self.update(job_id, hold_until=time.time() + float(seconds), message=message, running=False)

    def _pending_worker_jobs(self) -> list[dict]:
        found: list[dict] = []
        if not self.jobs.is_dir():
            return found
        for folder in self.jobs.iterdir():
            path = folder / "job.json"
            if not path.is_file():
                continue
            try:
                job = json.loads(path.read_text(encoding="utf-8"))
            except (json.JSONDecodeError, OSError):
                continue
            if job.get("state") in WORKER_STATES and not self._is_cancelled(job["id"]):
                found.append(job)
        found.sort(key=lambda j: (-int(j.get("priority") or 0), j.get("created", "")))
        return found

    def queue_context(self) -> dict:
        pending = self._pending_worker_jobs()
        running_id = ""
        for j in pending:
            if j.get("running"):
                running_id = j["id"]
                break
        return {
            "pending_ids": [j["id"] for j in pending],
            "running_id": running_id,
            "pending": pending,
        }

    def _queue_fields(self, job: dict, ctx: dict) -> dict:
        st = str(job.get("state") or "")
        jid = job["id"]
        pending: list[dict] = ctx.get("pending") or []
        pending_ids: list[str] = ctx.get("pending_ids") or []
        running_id = str(ctx.get("running_id") or "")
        ahead_nm = ""
        if pending:
            ahead_nm = str(pending[0].get("display_name") or pending[0].get("id") or "")
        out = {
            "queue_position": -1,
            "queue_ahead": 0,
            "active_worker_id": running_id,
            "active_worker_name": "",
            "status_detail": "",
            "updated": str(job.get("updated") or job.get("created") or ""),
        }
        if running_id:
            for j in pending:
                if j["id"] == running_id:
                    out["active_worker_name"] = str(j.get("display_name") or j["id"])
                    break
        if st == "awaiting_design_approval":
            out["status_detail"] = "Needs your approval — open this fighter and press ENTER (LEFT to redraw)."
            return out
        if st in ("ready", "failed", "cancelled"):
            out["status_detail"] = str(job.get("message") or "")
            return out
        if jid in pending_ids:
            idx = pending_ids.index(jid)
            out["queue_position"] = idx
            out["queue_ahead"] = idx
            if job.get("running"):
                out["status_detail"] = "Factory worker is on this fighter right now."
            elif idx == 0:
                out["status_detail"] = "Next in line — starting as soon as the worker is free."
            else:
                who = out["active_worker_name"] or ahead_nm
                out["status_detail"] = "Waiting in line (%d ahead). Worker busy with: %s." % (idx, who)
        elif st == "queued":
            out["status_detail"] = "Queued. Another fighter may be drawing or waiting for approval."
        else:
            out["status_detail"] = str(job.get("message") or "")
        return out

    def public(self, job: dict, queue_ctx: dict | None = None) -> dict:
        queue = list(job.get("queue") or [])
        have = self._art_keys(job)
        drawn = len([k for k in queue if k in have]) if queue else len(job.get("accepted") or [])
        concept = str(job.get("concept") or "").strip()
        if not concept:
            work = self.jobs / job["id"] / "fighter.json"
            if work.is_file():
                try:
                    doc = json.loads(work.read_text(encoding="utf-8"))
                    concept = str(doc.get("identity") or doc.get("appearance") or "").strip()
                except (json.JSONDecodeError, OSError):
                    concept = ""
        out = {
            "id": job["id"],
            "state": job.get("state"),
            "message": job.get("message", ""),
            "clip_key": job.get("clip_key", ""),
            "clip_cel": int(job.get("clip_cel") or 0),
            "clip_count": int(job.get("clip_count") or 0),
            "clip_beat": str(job.get("clip_beat") or ""),
            "clip_spoken": str(job.get("clip_spoken") or ""),
            "clip_done": drawn,
            "clip_total": len(queue),
            "play_class": job.get("play_class", ""),
            "class_blurb": job.get("class_blurb", ""),
            "stats": job.get("stats") or {},
            "missing_art": max(0, len(queue) - drawn) if queue else 0,
            "play_total": len(job.get("play") or []),
            "design_attempts": int(job.get("design_attempts") or 0),
            "max_design_attempts": self._max_design_attempts(job),
            "design_repair": str(job.get("design_repair") or ""),
            "preview_rel": job.get("preview_rel", ""),
            "identity_sha256": job.get("identity_sha256", ""),
            "fighter_id": job.get("fighter_id", ""),
            "playable": bool(job.get("playable")),
            "complete": bool(job.get("complete")),
            "hard_ok": bool(job.get("hard_ok")),
            "repair": job.get("state") == "repairing",
            "preset": job.get("preset", ""),
            "image_model": job.get("image_model", ""),
            "display_name": job.get("display_name", ""),
            "concept": concept,
            "created": job.get("created", ""),
            "updated": job.get("updated", job.get("created", "")),
            "priority": int(job.get("priority") or 0),
            "running": bool(job.get("running")),
        }
        if queue_ctx is not None:
            out.update(self._queue_fields(job, queue_ctx))
        out.update(self._progress_fields(job, drawn, len(queue)))
        guide = gen_guide.load(self.jobs / job["id"])
        if not guide and job.get("template_id") and job.get("concept"):
            try:
                template = catalog.load_fighter(job["template_id"])
                guide = gen_guide.ensure(
                    self.jobs / job["id"], job, template, queue=queue or None
                )
            except Exception:
                guide = {}
        if guide:
            out["plan"] = gen_guide.public_view(guide, str(job.get("clip_key") or ""))
        out["moves"] = self._moves_public(job, guide)
        out["redraw_next"] = [k for k in (job.get("redraw_next") or []) if k]
        return out

    def _moves_public(self, job: dict, guide: dict | None) -> list[dict]:
        """Finished (and queued) clips with their frames and the prompt the factory used."""
        jid = str(job.get("id") or "")
        order = list(job.get("queue") or (guide or {}).get("order") or [])
        clips_g = dict((guide or {}).get("clips") or {})
        doc: dict = {}
        work = self.jobs / jid / "fighter.json"
        if work.is_file():
            try:
                doc = json.loads(work.read_text(encoding="utf-8"))
            except (json.JSONDecodeError, OSError):
                doc = {}
        own_root = "forge/fighters/%s/v1/" % jid
        out: list[dict] = []
        for i, key in enumerate(order):
            row = dict(clips_g.get(key) or {})
            clip = ((doc.get("clips") or {}).get(key) or {})
            frames = []
            for fr in clip.get("frames") or []:
                s = str(fr)
                if own_root + key + "/" in s:
                    frames.append(s)
            disk = self.storage / "forge" / "fighters" / jid / "v1" / key
            if disk.is_dir():
                disk_frames = [pack.to_user(self.storage, p) for p in pack.color_pngs(disk)]
                if len(disk_frames) > len(frames):
                    frames = disk_frames
            ticks = [int(t) for t in (clip.get("ticks") or [])][: len(frames)]
            status = str(row.get("status") or "pending")
            if frames and status == "pending":
                status = "accepted"
            out.append({
                "n": i + 1,
                "key": key,
                "name": str(row.get("name") or _friendly_clip(key)),
                "input": str(row.get("input") or "—"),
                "cels": int(row.get("cels") or len(frames) or 0),
                "timing": str(row.get("timing") or "—"),
                "action": str(row.get("action") or ""),
                "spoken": str(row.get("spoken") or ""),
                "note": str(row.get("note") or ""),
                "edited": bool(row.get("edited")),
                "status": status,
                "ready": len(frames) > 1,
                "frames": frames,
                "ticks": ticks,
            })
        return out

    def _avg_draw(self) -> float:
        if not self._draw_secs:
            return 8.0
        return sum(self._draw_secs) / float(len(self._draw_secs))

    def _begin_draw(self, job_id: str, kind: str) -> float:
        avg = self._avg_draw()
        self.update(
            job_id,
            draw_started=time.time(),
            draw_kind=kind,
            avg_draw_sec=round(avg, 2),
        )
        return time.perf_counter()

    def _end_draw(self, job_id: str, t0: float, keep: bool = True) -> None:
        sec = max(0.05, time.perf_counter() - t0)
        if keep and sec >= 1.0:
            self._draw_secs.append(sec)
            self._draw_secs = self._draw_secs[-12:]
        self.update(
            job_id,
            draw_started=0,
            last_draw_sec=round(sec, 2) if keep and sec >= 1.0 else float(self.load(job_id).get("last_draw_sec") or 0),
            avg_draw_sec=round(self._avg_draw(), 2),
        )

    def _eta_label(self, sec: float) -> str:
        if sec < 0:
            return ""
        if sec < 1:
            return "<1s"
        if sec < 60:
            return "%ds" % int(sec)
        m = int(sec) // 60
        s = int(sec) % 60
        return "%dm %ds" % (m, s)

    def _progress_fields(self, job: dict, drawn: int, queue_len: int) -> dict:
        st = str(job.get("state") or "")
        units = float(max(queue_len, 0) + 1)
        started = float(job.get("draw_started") or 0)
        avg = float(job.get("avg_draw_sec") or 0) or self._avg_draw()
        elapsed = (time.time() - started) if started else 0.0
        img = min(0.95, elapsed / avg) if started and avg > 0 else 0.0
        if st in ("ready",) or job.get("complete"):
            return {
                "progress_pct": 100.0,
                "eta_sec": 0,
                "eta_label": "done",
                "phase": "done",
                "draw_started": started,
                "avg_draw_sec": round(avg, 2),
                "last_draw_sec": float(job.get("last_draw_sec") or 0),
            }
        if st == "failed":
            done = min(units, 1.0 + drawn)
            return {
                "progress_pct": round(100.0 * done / units, 1),
                "eta_sec": -1,
                "eta_label": "stopped",
                "phase": "failed",
                "draw_started": 0,
                "avg_draw_sec": round(avg, 2),
                "last_draw_sec": float(job.get("last_draw_sec") or 0),
            }
        if st == "cancelled":
            return {
                "progress_pct": 0.0,
                "eta_sec": -1,
                "eta_label": "cancelled",
                "phase": "cancelled",
                "draw_started": 0,
                "avg_draw_sec": round(avg, 2),
                "last_draw_sec": float(job.get("last_draw_sec") or 0),
            }
        if st == "awaiting_design_approval":
            pct = 8.0 if queue_len <= 0 else (100.0 / units)
            return {
                "progress_pct": round(pct, 1),
                "eta_sec": 0,
                "eta_label": "waiting on you",
                "phase": "wait",
                "draw_started": 0,
                "avg_draw_sec": round(avg, 2),
                "last_draw_sec": float(job.get("last_draw_sec") or 0),
            }
        if st in ("queued",) and not job.get("running"):
            eta = units * avg
            return {
                "progress_pct": 0.0,
                "eta_sec": int(eta),
                "eta_label": self._eta_label(eta),
                "phase": "queued",
                "draw_started": started,
                "avg_draw_sec": round(avg, 2),
                "last_draw_sec": float(job.get("last_draw_sec") or 0),
            }
        if st in ("designing", "queued"):
            done = img
            eta = max(0.0, (1.0 - img) * avg + max(0, queue_len) * avg)
            return {
                "progress_pct": round(100.0 * done / units, 1),
                "eta_sec": int(eta),
                "eta_label": self._eta_label(eta),
                "phase": "design",
                "draw_started": started,
                "avg_draw_sec": round(avg, 2),
                "last_draw_sec": float(job.get("last_draw_sec") or 0),
            }
        current = img if started else 0.0
        done = 1.0 + drawn + current
        remain_clips = max(0, queue_len - drawn - (1 if started else 0))
        eta = max(0.0, (1.0 - current) * avg + remain_clips * avg)
        pct = min(99.4, 100.0 * done / max(units, 1.0))
        return {
            "progress_pct": round(pct, 1),
            "eta_sec": int(eta),
            "eta_label": self._eta_label(eta),
            "phase": "clips",
            "draw_started": started,
            "avg_draw_sec": round(avg, 2),
            "last_draw_sec": float(job.get("last_draw_sec") or 0),
        }

    def active_job(self) -> dict | None:
        if not self.jobs.is_dir():
            return None
        for folder in self.jobs.iterdir():
            path = folder / "job.json"
            if not path.is_file():
                continue
            try:
                job = json.loads(path.read_text(encoding="utf-8"))
            except json.JSONDecodeError:
                continue
            if job.get("running"):
                return job
        return None

    def list_public(self) -> list:
        found = []
        if not self.jobs.is_dir():
            return found
        for folder in self.jobs.iterdir():
            path = folder / "job.json"
            if not path.is_file():
                continue
            try:
                job = json.loads(path.read_text(encoding="utf-8"))
            except (json.JSONDecodeError, OSError):
                continue
            found.append(job)
        found.sort(key=lambda j: j.get("created", ""), reverse=True)
        ctx = self.queue_context()
        return [self.public(j, ctx) for j in found]

    def _parse_job_time(self, job: dict) -> float:
        raw = str(job.get("updated") or job.get("created") or "")
        try:
            return time.mktime(time.strptime(raw, "%Y-%m-%dT%H:%M:%S"))
        except ValueError:
            return 0.0

    def _recover_stale_jobs(self) -> None:
        """If the worker thread died mid-draw, running can stay true forever."""
        if not self.jobs.is_dir():
            return
        now = time.time()
        for folder in self.jobs.iterdir():
            path = folder / "job.json"
            if not path.is_file():
                continue
            try:
                job = json.loads(path.read_text(encoding="utf-8"))
            except (json.JSONDecodeError, OSError):
                continue
            if not job.get("running"):
                continue
            age = now - self._parse_job_time(job)
            if age < 90:
                continue
            st = str(job.get("state") or "")
            if st not in ("designing", "generating_clips", "repairing", "locking_references", "queued"):
                continue
            jid = str(job.get("id") or folder.name)
            self.log("stale worker flag on %s (%s, %.0fs idle)" % (jid, st, age))
            if st == "designing" and int(job.get("design_attempts") or 0) >= self._max_design_attempts(job):
                self._fail(
                    jid,
                    "Local SD stopped answering during the design preview. Restart tools\\start_forge_local.bat, "
                    "then press ENTER to retry.",
                )
            else:
                self.update(jid, running=False)

    def _loop(self) -> None:
        while True:
            job_id = None
            self._recover_stale_jobs()
            if policy.gens_stopped():
                with self.cv:
                    self.cv.wait(timeout=1.0)
                continue
            with self.cv:
                job_id = self._next_id_locked()
                if job_id is None:
                    self.cv.wait(timeout=1.0)
                    continue
            try:
                self.run(job_id)
            except Exception as exc:
                self.log("job %s failed: %s\n%s" % (job_id, exc, traceback.format_exc()))
                self._fail(job_id, str(exc))

    def _next_id_locked(self) -> str | None:
        now = time.time()
        for job in self._pending_worker_jobs():
            if job.get("running"):
                continue
            if float(job.get("hold_until") or 0) > now:
                continue
            return job["id"]
        return None

    def wake(self) -> None:
        with self.cv:
            self.cv.notify_all()

    def create(self, body: dict, idem: str) -> dict:
        with self.lock:
            existing = self._idem(idem)
            if existing:
                return self.load(existing)
            allowed = catalog.allowlist()
            fid_template = str(body.get("gameplay_template_id") or "")
            if fid_template in ("", "auto"):
                fid_template = ""
            elif fid_template not in allowed:
                raise ValueError("Unknown play class.")
            if str(body.get("body_template_id") or "") != "approved_biped_standard":
                raise ValueError("This version only builds a standard biped.")
            name = str(body.get("display_name") or "").strip()
            concept = str(body.get("concept") or "").strip()
            if not (1 <= len(name) <= 48):
                raise ValueError("Name must be 1 to 48 characters.")
            if not (10 <= len(concept) <= 1000):
                raise ValueError("Describe the fighter in 10 to 1000 characters.")
            palette = body.get("palette") or []
            if not isinstance(palette, list) or not (1 <= len(palette) <= 5):
                raise ValueError("Add one to five hex colors.")
            for color in palette:
                if not isinstance(color, str) or len(color) != 7 or not color.startswith("#"):
                    raise ValueError("Colors look like #112233.")
            reason = policy.moderate("%s\n%s" % (name, concept))
            if reason:
                raise ValueError(reason)
            policy.allow_drawing()
            job_id = _slug(str(body.get("job_id") or "")) or _slug(name) + "_" + hashlib.sha256(idem.encode()).hexdigest()[:6]
            job = {
                "id": job_id,
                "state": "queued",
                "created": _now(),
                "display_name": name,
                "concept": concept,
                "palette": palette,
                "template_id": fid_template,
                "play_class": allowed.get(fid_template, ""),
                "body_template_id": "approved_biped_standard",
                "message": "Queued — the factory will start when it is free.",
                "design_attempts": 0,
                "accepted": [],
                "playable": False,
                "complete": False,
                "running": False,
                "priority": 0,
                "updated": _now(),
                "prompt_version": PROMPT_VERSION,
            }
            cfg = policy.load_config()
            job["preset"] = cfg.get("preset")
            job["image_model"] = cfg.get("image_model")
            job["image_quality"] = cfg.get("image_quality")
            self.save(job)
            self._remember(idem, job_id)
        self.wake()
        return job

    def _idem(self, idem: str) -> str:
        path = self.root / "idempotency.json"
        if not idem or not path.is_file():
            return ""
        try:
            return str(json.loads(path.read_text(encoding="utf-8")).get(idem, ""))
        except json.JSONDecodeError:
            return ""

    def _remember(self, idem: str, job_id: str) -> None:
        if not idem:
            return
        path = self.root / "idempotency.json"
        data = {}
        if path.is_file():
            try:
                data = json.loads(path.read_text(encoding="utf-8"))
            except json.JSONDecodeError:
                data = {}
        data[idem] = job_id
        path.write_text(json.dumps(data), encoding="utf-8")

    def update(self, job_id: str, **fields) -> dict:
        with self.lock:
            job = self.load(job_id)
            if self._is_cancelled(job_id):
                job["state"] = "cancelled"
                job["running"] = False
                if "message" in fields and fields["message"]:
                    job["message"] = fields["message"]
            else:
                job.update(fields)
            job["updated"] = _now()
            self.save(job)
        self.wake()
        return job

    def _fail(self, job_id: str, message: str) -> None:
        try:
            self.update(job_id, state="failed", message=message[:500], running=False)
        except Exception:
            self.log("could not record failure for %s" % job_id)

    def run(self, job_id: str) -> None:
        job = self.load(job_id)
        if self._is_cancelled(job_id) or policy.gens_stopped():
            return
        if job.get("running"):
            age = time.time() - self._parse_job_time(job)
            if age < 120:
                return
            self.log("stuck running flag on %s (%.0fs) — worker taking over" % (job_id, age))
            self.update(job_id, running=False)
            job = self.load(job_id)
        if job.get("state") == "queued":
            self.update(job_id, state="designing", message="Starting the factory…")
        self.update(job_id, running=True)
        try:
            self._run(job_id)
        finally:
            try:
                if self._is_cancelled(job_id):
                    self.update(job_id, state="cancelled", running=False, message="Cancelled.")
                else:
                    job = self.load(job_id)
                    if job.get("state") not in ("failed", "cancelled"):
                        self.update(job_id, running=False)
            except Exception:
                pass
            self.wake()

    def _classify(self, job_id: str) -> None:
        job = self.load(job_id)
        self.update(job_id, state="designing", message="Reading the description.")
        cfg = policy.load_config()
        row = classify.pick(cfg, job["display_name"], job["concept"], self.log)
        stats = classify.roll_stats(row, job_id)
        self.update(
            job_id,
            template_id=row["id"],
            play_class=row["class"],
            class_blurb=row.get("blurb", ""),
            stats=stats,
        )
        self.log("%s is a %s %s" % (job_id, row["class"], stats))
        self._ensure_guide(job_id, rebuild=True)

    def _ensure_guide(self, job_id: str, queue: list | None = None, rebuild: bool = False) -> dict:
        job = self.load(job_id)
        tid = str(job.get("template_id") or "")
        if not tid:
            return {}
        try:
            template = catalog.load_fighter(tid)
            return gen_guide.ensure(self.jobs / job_id, job, template, queue=queue, rebuild=rebuild)
        except Exception as exc:
            self.log("guide skipped: %s" % exc)
            return {}

    def _run(self, job_id: str) -> None:
        job = self.load(job_id)
        if not job.get("template_id"):
            self._classify(job_id)
            job = self.load(job_id)
        else:
            job = self._ensure_class(job)
        self._ensure_guide(job_id)
        if job["state"] == "queued" and (self.jobs / job_id / "identity.png").is_file():
            if self._anchors_fresh(job_id, job):
                self.update(job_id, state="generating_clips", message="Identity is already locked. Drawing clips.")
            else:
                self.update(job_id, state="locking_references", message="Identity is locked. Drawing its crouch and air anchors.")
            job = self.load(job_id)
        elif job["state"] in ("queued", "designing"):
            self._design(job_id)
            job = self.load(job_id)
        if job["state"] == "awaiting_design_approval":
            return
        if job["state"] == "cancelled":
            return
        if job["state"] in ("generating_clips", "repairing", "reviewing_clips", "needs_review") and not self._anchors_fresh(job_id, job):
            # Anchors from an older preview would pull the old body into every crouch and air clip.
            if (self.jobs / job_id / "crouch_anchor.png").is_file() or (self.jobs / job_id / "fighter.json").is_file():
                self._wipe_derived(job_id, "anchors came from an older preview")
            self.update(job_id, state="locking_references", message="Drawing crouch and air anchors from the approved design.")
            job = self.load(job_id)
        if job["state"] == "locking_references":
            self._anchors(job_id)
            job = self.load(job_id)
        if job["state"] in ("generating_clips", "repairing", "reviewing_clips", "needs_review"):
            self._clips(job_id)

    def _max_design_attempts(self, job: dict | None = None) -> int:
        cfg = policy.load_config()
        if str(cfg.get("preset") or "") == "http":
            return 6
        if job and str(job.get("preset") or "") == "http":
            return 6
        if str(cfg.get("preset") or "") in ("fal", "horde", "flux", "flux_free"):
            return 4
        return 2

    def _wait(self, job_id: str, state: str) -> bool:
        while True:
            job = self.load(job_id)
            if job.get("state") != state:
                return job.get("state") != "cancelled"
            time.sleep(0.4)

    def _design(self, job_id: str) -> None:
        if self._is_cancelled(job_id):
            return
        job = self.load(job_id)
        cfg = policy.load_config()
        limit = self._max_design_attempts(job)
        repair = ""
        while True:
            if self._is_cancelled(job_id):
                return
            job = self.load(job_id)
            attempts = int(job.get("design_attempts") or 0)
            if attempts >= limit:
                self._fail(
                    job_id,
                    "Preview limit reached — local SD never produced an acceptable design. "
                    "Restart tools\\start_forge_local.bat, simplify the concept (one body, one pose), "
                    "or press LEFT to delete this fighter.",
                )
                return
            self.update(
                job_id,
                state="designing",
                message="Turning your idea into a fighter, then drawing preview (attempt %d of %d)…"
                % (attempts + 1, limit),
            )
            self.log("%s design attempt %d/%d" % (job_id, attempts + 1, limit))
            repair = str(job.get("design_repair") or repair or "")
            job = self._ensure_art_spoken(job_id)
            prompt = self._identity_prompt(job, single=True, repair=repair)
            if not float(job.get("draw_started") or 0):
                t0 = self._begin_draw(job_id, "design")
            else:
                t0 = time.perf_counter()
            try:
                png = image_client.draw(
                    cfg, prompt, [], purpose="design",
                    on_wait=self._gpu_wait_cb(job_id, "design preview"),
                )
                self._end_draw(job_id, t0)
            except Exception as exc:
                err = str(exc)
                wait = image_client.is_wait_error(err) or "timed out" in err.lower()
                if wait:
                    # Never feed a GPU message back into the prompt as a "repair".
                    self._hold(job_id, 20, "GPU is busy with another program. The preview resumes in a moment.")
                    self.log("%s design waiting on GPU: %s" % (job_id, err[:160]))
                    return
                self.update(job_id, design_repair=err[:200], message="Preview failed: %s" % err[:160])
                self._end_draw(job_id, t0, keep=False)
                nxt = attempts + 1
                self.update(job_id, design_attempts=nxt)
                if nxt >= limit:
                    self._fail(job_id, err)
                    return
                continue
            attempts += 1
            self.update(job_id, design_attempts=attempts)
            if self._is_cancelled(job_id):
                return
            folder = self.jobs / job_id
            folder.mkdir(parents=True, exist_ok=True)
            try:
                (folder / "identity_raw.png").write_bytes(png)
            except OSError:
                pass
            local = str(cfg.get("preset") or "") == "http"
            try:
                im = register.knock_background(
                    Image.open(io.BytesIO(png)).convert("RGBA"),
                    paper_white=local,
                )
            except ValueError as exc:
                err = str(exc)
                self.update(job_id, design_repair=err, message="Design rejected: %s" % err)
                if attempts >= limit:
                    self._fail(job_id, "Design rejected: %s" % err)
                continue
            im = design_qa.keep_largest(im)
            qa = design_qa.check_identity(im)
            try:
                placed, scale = register.fit_identity(im, paper_white=local)
                err = ""
            except ValueError as exc:
                err = str(exc)
                placed = None
                scale = 1.0
            if qa and not local:
                self.update(job_id, design_repair=qa, message="Design rejected: %s" % qa)
                if attempts >= limit:
                    self._fail(job_id, "Design rejected: %s" % qa)
                continue
            if (not placed or not register.opaque_bbox(placed)) and err:
                self.update(job_id, design_repair=err, message="Design rejected: %s" % err)
                if attempts >= limit:
                    self._fail(job_id, "Design rejected: %s" % err)
                continue
            if placed is None or not register.opaque_bbox(placed):
                note = qa or err or "no figure detected"
                self.update(job_id, design_repair=note, message="Design rejected: %s" % note)
                if attempts >= limit:
                    self._fail(job_id, "Design rejected: %s" % note)
                continue
            ident = folder / "identity.png"
            placed.save(ident, format="PNG")
            checksum = hashlib.sha256(ident.read_bytes()).hexdigest()
            shown = folder / ("identity_%s.png" % checksum[:10])
            placed.save(shown, format="PNG")
            rel = shown.resolve().relative_to(self.storage.resolve()).as_posix()
            note = "Approve this design to start the clips. LEFT redraws if it is wrong."
            if local and (qa or err):
                note = "Local preview is ready. ENTER keeps it. LEFT redraws."
            self.update(
                job_id,
                state="awaiting_design_approval",
                message=note,
                preview_rel=rel,
                scale=scale,
                identity_sha256=checksum,
                design_repair="" if local else (qa or err or ""),
                preset=cfg.get("preset"),
                image_model=cfg.get("image_model"),
            )
            return

    def _local_spoken(self, concept: str, action: str, single: bool, count: int, cols: int, rows: int, repair: str) -> str:
        """SDXL Turbo only hears the first ~77 tokens. Lead with the typed subject."""
        if single:
            return concept_expand.local_short(concept, action, repair)
        concept = " ".join(str(concept or "").split())
        act = " ".join(str(action or "").split()).split(". ")[0][:160]
        if act.lower().startswith("neutral guarded"):
            act = ""
        text = (
            "%s. One character in every cell. %d different poses, %d by %d grid, side view facing right. %s"
            % (concept, count, cols, rows, act)
        )
        return " ".join(text.split()[:68])

    def _ensure_art_spoken(self, job_id: str, force: bool = False) -> dict:
        """Player types anything. Factory writes the identity fal actually draws."""
        job = self._ensure_fight_kit(job_id, force=force)
        spoken = str(job.get("art_spoken") or "").strip()
        concept = str(job.get("concept") or "").strip()
        stale = any(
            mark in spoken.lower()
            for mark in (
                "whiskey tumbler", "reckless drunk", "burnt-slot mohawk",
                "transparent background",
            )
        )
        if spoken and not force and spoken != concept and not stale:
            return job
        cfg = policy.load_config()
        spoken = concept_expand.expand(str(job.get("display_name") or ""), concept, cfg)
        kit = job.get("fight_kit") or {}
        if isinstance(kit, dict) and kit.get("body") and len(str(kit.get("body") or "")) > 40:
            spoken = str(kit["body"]).strip() + " " + spoken
            spoken = " ".join(spoken.split())[:1400]
        return self.update(job_id, art_spoken=spoken)

    def _ensure_fight_kit(self, job_id: str, force: bool = False) -> dict:
        """AI reads the text box and writes a move for every button."""
        job = self.load(job_id)
        old = job.get("fight_kit") if isinstance(job.get("fight_kit"), dict) else None
        generic = bool(old) and str(old.get("source") or "") == "local" and not old.get("attack")
        if old and not force and not generic:
            return job
        if not job.get("concept"):
            return job
        cfg = policy.load_config()
        specials = []
        if job.get("template_id"):
            try:
                specials = catalog.kept_specials(catalog.load_fighter(job["template_id"]))
            except Exception:
                specials = []
        self.update(job_id, message="Reading your concept and inventing every move…")
        import fight_kit

        kit = fight_kit.analyze(
            str(job.get("display_name") or ""),
            str(job.get("concept") or ""),
            str(job.get("fight") or ""),
            specials,
            cfg,
        )
        src = str(kit.get("source") or "local")
        n = len(kit.get("clips") or {})
        note = "Wrote %d unique moves from your words (%s)." % (n, src)
        return self.update(job_id, fight_kit=kit, message=note)

    def _flux_spoken(self, concept: str, action: str, single: bool, count: int, cols: int, rows: int) -> str:
        """FLUX reads a full paragraph. Keep the approved body; describe only this pose."""
        concept = " ".join(str(concept or "").split())
        act = " ".join(str(action or "").split())
        if act.lower().startswith("neutral guarded"):
            act = "Neutral guarded fighting stance, weight even, feet planted, side view facing right."
        if single:
            extra = (" " + act) if act else ""
            frame = (
                " Full body, side view facing right. Keep every quill, spike, tail, cable, and prop "
                "inside the picture — never crop the silhouette. "
                "SOLID FLAT MAGENTA BACKGROUND #FF00FF around the figure, edge to edge. "
                "No white paper, no floor, no studio oval, no checkerboard, no drop shadow."
            )
            return "%s%s%s" % (concept, extra, frame)
        return (
            "%s Draw exactly %d different poses in a clean %d by %d grid, one full body per cell, "
            "empty margin in every cell, no panel lines. "
            "SOLID FLAT MAGENTA BACKGROUND #FF00FF in every cell, no white paper. Animate: %s"
            % (concept, count, cols, rows, act)
        )

    def _identity_prompt(self, job: dict, single: bool, action: str = "", count: int = 1, cols: int = 1, rows: int = 1, plan: dict | None = None, repair: str = "") -> str:
        palette = job.get("palette") or []
        cfg = policy.load_config()
        raw = str(job.get("concept") or "").strip()
        spoken = str(job.get("art_spoken") or "").strip()
        concept = spoken or raw
        local = str(cfg.get("preset") or "") == "http"
        flux = str(cfg.get("preset") or "") in ("horde", "fal", "flux", "flux_free")
        if local:
            text = self._local_spoken(raw or concept, action, single, count, cols, rows, repair)
            if str(job.get("lora_path") or ""):
                text = "synid " + text
            return text
        if single:
            return concept_expand.draw_prompt(
                str(job.get("display_name") or ""),
                raw or concept,
                spoken,
                pose=action,
                repair=repair,
                cfg=cfg,
            )
        if flux:
            return self._flux_spoken(concept, action, single, count, cols, rows)
        else:
            lines = [
                "Original fighting-game character. Side view, facing right, full body.",
                "Exactly two arms with hands and two legs with feet. Occlusion is allowed. No extra people.",
                "No scenery, no floor grid, no text, no labels, no HUD, no opponent.",
                concept_expand.studio_ask(cfg) + " Crisp game cel shading.",
                "Name: %s" % job["display_name"],
                "Concept: %s" % concept,
                "Neutral standing height is the full figure. Feet together on one ground line.",
            ]
        if palette and not local:
            colors = ", ".join(palette)
            lines.append(
                "Optional color mood hints (not strict): %s. "
                "Costume and gear colors come from the concept first; ignore these hints if the concept says otherwise."
                % colors
            )
        if job.get("play_class"):
            lines.append(
                "Fights as a %s. Use this body's own proportions and real reach for every move; "
                "do not borrow another character's pose language." % job["play_class"]
            )
        if single:
            lines.append(action or "Neutral guarded stance, weight even, feet planted.")
            lines.append(
                "CRITICAL: Exactly ONE character in the entire image. Single side-view pose only. "
                "No turnaround sheet, no front+back+side lineup, no model sheet, no duplicate bodies, "
                "no second person behind or beside the fighter."
            )
            lines.append(
                "One continuous silhouette with transparent space between the figure and the image edge. "
                "No white or gray boxes between arms and torso — arms attach to shoulders or overlap cleanly."
            )
            lines.append(
                "Follow the concept for species, colors, tail, armor, face, and props — do not substitute a generic human."
            )
        else:
            lines.append("Draw exactly %d poses in a %d by %d grid of equal cells." % (count, cols, rows))
            lines.append(
                "One full-body pose per cell with empty margin on all four sides. Never draw one pose across two cells. "
                "Never leave a second partial body, face, or limb from another pose behind the main figure. "
                "No borders, numbers, labels, or panel lines."
            )
            lines.append(
                "Animate the requested move across the cells: clear wind-up, extended contact, then recovery. "
                "Each cel must be a new solid pose — not a static idle, not only a glow or effect overlay."
            )
            lines.append(action)
            if plan and not local:
                for frame in plan.get("frames") or []:
                    lines.append(
                        "Cel %s (%s): torso %s; near arm %s; far arm %s; near leg %s; far leg %s."
                        % (
                            frame.get("index"), frame.get("visual_beat"),
                            frame.get("torso_and_head"), frame.get("near_arm"), frame.get("far_arm"),
                            frame.get("near_leg"), frame.get("far_leg"),
                        )
                    )
        if repair:
            lines.append("Repair only this defect, and keep the same costume, size, and identity: %s" % repair)
        if local:
            lines.append(
                "Sharp inked outlines, flat cel colors, no photorealism, no depth-of-field blur, "
                "no checkerboard, no white paper, no gray oval behind the body, no watermark."
            )
            extra = str(cfg.get("local_prompt_suffix") or "").strip()
            if extra:
                lines.append(extra)
        return "\n".join(lines)

    def _anchors(self, job_id: str) -> None:
        if self._is_cancelled(job_id):
            return
        job = self.load(job_id)
        self.update(job_id, state="locking_references", message="Locking crouch and air anchors")
        cfg = policy.load_config()
        ident = self.jobs / job_id / "identity.png"
        scale = float(job.get("scale") or 1.0)
        sha = self._identity_sha(job_id)
        folder = self.jobs / job_id
        for name in ("crouch_anchor.png", "air_anchor.png"):
            try:
                (folder / name).unlink(missing_ok=True)
            except OSError:
                pass

        def _anchor_nag(err: str) -> bool:
            low = (err or "").lower()
            return (not err) or err in ("clipped", "feet are off the origin", "air pose is standing on the floor") or "not shorter" in low

        def anchor(action: str, mode: str, kind: str, **kw) -> Image.Image | None:
            last = ""
            best = None
            best_score = None
            for attempt in range(3):
                if self._is_cancelled(job_id):
                    return None
                self.update(job_id, message="Drawing the %s anchor (try %d of 3)." % (kind, attempt + 1))
                try:
                    im = self._one_pose(cfg, job, ident, action, mode, scale, **kw)
                except Exception as exc:
                    last = str(exc)
                    if image_client.is_wait_error(last):
                        self._hold(job_id, 20, "GPU is busy with another program. Anchors resume in a moment.")
                        self.log("%s %s anchor waiting on GPU: %s" % (job_id, kind, last[:160]))
                        return None
                    self.log("%s %s anchor try %d: %s" % (job_id, kind, attempt + 1, last[:160]))
                    continue
                if register.opaque_bbox(im) is None or register.thin_stick(im):
                    last = "the drawing collapsed to a stick figure"
                    self.log("%s %s anchor try %d rejected: %s" % (job_id, kind, attempt + 1, last))
                    continue
                err = register.check_placed(im, "crouch" if mode == "crouch" else "air")
                if err and not _anchor_nag(err):
                    last = err
                    self.log("%s %s anchor try %d rejected: %s" % (job_id, kind, attempt + 1, err))
                    continue
                if err:
                    self.log("%s %s anchor try %d kept despite: %s" % (job_id, kind, attempt + 1, err))
                score = register.standing_height(im) if kind == "crouch" else register.foot_y(im)
                if best is None or score < best_score:
                    best = im
                    best_score = score
                if not err:
                    return im
            if best is not None:
                self.log("%s %s anchor kept the best of 3 so the fighter can continue" % (job_id, kind))
                return best
            raise RuntimeError("%s anchor: %s" % (kind.capitalize(), last or "no figure"))

        crouch = anchor(
            "Deep fighting-game crouch: knees bent, hips dropped, head lower than standing. "
            "Feet planted on the ground. Full body in frame — quills, tail, cables, and props fully visible, nothing cut off. "
            "Same costume as the reference.",
            "crouch",
            "crouch",
        )
        if crouch is None:
            return
        crouch.save(folder / "crouch_anchor.png", format="PNG")
        air = anchor("Airborne compact guard. Feet off the floor. Same costume and size.", "air", "air", air_top=80)
        if air is None:
            return
        air.save(folder / "air_anchor.png", format="PNG")
        template = catalog.load_fighter(job["template_id"])
        play, full = catalog.build_queue(template)
        guide = self._ensure_guide(job_id, queue=full, rebuild=True)
        names = dict(guide.get("names") or {})
        names.update(self._rename(cfg, job, template) or {})
        doc = pack.blank_from(template, job["id"], job["display_name"], job["concept"], job["play_class"], job["template_id"], job.get("stats"))
        pack.apply_names(doc, names)
        work = self.jobs / job_id / "fighter.json"
        work.write_text(json.dumps(doc), encoding="utf-8")
        self.update(
            job_id,
            state="generating_clips",
            message="Drawing clips",
            air_top=register.top_y(air),
            play=play,
            queue=full,
            cursor=0,
            accepted=[],
            qa_failed=[],
            speed_queue=False,
            clip_sigs={},
            geo_h={},
            anchors_for=sha,
            hold_until=0,
            names=names,
        )
        if str(cfg.get("preset") or "") == "http" and cfg.get("identity_lora", True):
            self.update(job_id, message="Training a small identity LoRA from the approved body.")
            try:
                import identity_lora

                lora = identity_lora.train_job(folder)
                if lora is not None:
                    self.update(job_id, lora_path=str(lora), lora_scale=0.7)
                    self.log("%s identity LoRA -> %s" % (job_id, lora))
            except Exception as exc:  # noqa: BLE001
                self.log("%s identity LoRA skipped: %s" % (job_id, exc))
        self._seed_versus(job_id)

    def _one_pose(self, cfg, job, ident, action, mode, scale, air_top: int = 70) -> Image.Image:
        prompt = (
            "SPRITE GENERATION REQUEST — follow the Sprite Generation Guide.\n"
            "Keep this exact character from the reference image. Same species, face, body, costume, colors, and props.\n"
            "Change ONLY the pose. Facing RIGHT. Full body, nothing cropped. "
            "%s One body.\n"
            "Pose: %s"
            % (concept_expand.studio_ask(cfg), action)
        )
        jid = str(job.get("id") or "")
        t0 = self._begin_draw(jid, "clip") if jid else time.perf_counter()
        try:
            png = image_client.draw(
                self._draw_cfg(cfg, job), prompt, [ident], purpose="clip",
                seed=int(hashlib.md5(("%s:%s" % (jid, mode)).encode()).hexdigest()[:8], 16) & 0x7FFFFFFF,
                on_wait=self._gpu_wait_cb(jid, "%s anchor" % mode) if jid else None,
            )
        finally:
            if jid:
                self._end_draw(jid, t0)
        local = str(cfg.get("preset") or "") == "http"
        im = Image.open(io.BytesIO(png)).convert("RGBA")
        pose_mode = "air" if mode == "air" else ("crouch" if mode == "crouch" else "ground")
        if not local:
            try:
                return register.fit_cel(im, pose_mode, air_top, paper_white=False)
            except ValueError:
                return register.fit_pose(im, scale, pose_mode, air_top, paper_white=False)
        try:
            return register.register_figure(im, scale, pose_mode, air_top, paper_white=local)
        except ValueError:
            return register.fit_pose(im, scale, pose_mode, air_top, paper_white=False)

    def _rename(self, cfg, job, template) -> dict:
        specials = catalog.kept_specials(template)
        if not specials:
            return {}
        listing = "\n".join("%s (%s)" % (s["clip"], s.get("kind")) for s in specials)
        user = "Rename only these clip keys to fit the concept. Do not invent clips.\n%s\nConcept: %s" % (listing, job["concept"])
        try:
            data = director.complete(cfg, director.director_text(), user, director.name_schema(), "special_names")
        except Exception as exc:
            self.log("rename skipped: %s" % exc)
            return {}
        out = {}
        if not data:
            return out
        allowed = {s["clip"] for s in specials}
        for row in data.get("names") or []:
            clip = str(row.get("clip") or "")
            if clip in allowed:
                out[clip] = str(row.get("name") or "")[:48]
        return out

    def _local_speed(self, cfg: dict | None = None) -> bool:
        cfg = cfg or policy.load_config()
        return str(cfg.get("preset") or "") == "http" and bool(cfg.get("local_speed"))

    def _draw_cfg(self, cfg: dict, job: dict | None = None) -> dict:
        out = dict(cfg)
        path = str((job or {}).get("lora_path") or cfg.get("lora_path") or "")
        if path and Path(path).is_file():
            out["lora_path"] = path
            out["lora_scale"] = float((job or {}).get("lora_scale") or cfg.get("lora_scale") or 0.7)
        return out

    def _owned_frames(self, job_id: str, key: str) -> int:
        work = self.jobs / job_id / "fighter.json"
        if not work.is_file():
            return 0
        try:
            doc = json.loads(work.read_text(encoding="utf-8"))
        except (json.JSONDecodeError, OSError):
            return 0
        clip = (doc.get("clips") or {}).get(key) or {}
        if pack.is_stand_in(clip):
            return 0
        frames = clip.get("frames") or []
        own = "forge/fighters/%s/v1/%s/" % (job_id, key)
        own_frames = [f for f in frames if own in str(f)]
        if not own_frames or not self._cels_pass(job_id, key, own_frames):
            return 0
        if key == "idle" and len(own_frames) <= 1:
            return 0
        return len(own_frames)

    def _cels_pass(self, fid: str, key: str, frames: list) -> bool:
        """Turbo left cyan sticks and postage-stamp bodies. Those are not art.
        A saved loop (2+ cels) is already paid-for art — never treat it as empty."""
        if not frames:
            return False
        if len(frames) > 1:
            return True
        rel = str(frames[0]).replace("user://", "").lstrip("/")
        path = self.storage / rel
        if not path.is_file():
            return False
        try:
            im = Image.open(path).convert("RGBA")
        except OSError:
            return False
        return not register.reject_cel(im)

    def _speed_queue(self, queue: list) -> list:
        ordered: list[str] = []
        for key in list(catalog.SELECT_MIN) + list(queue):
            if key and key not in ordered:
                ordered.append(key)
        return ordered

    def _clips(self, job_id: str) -> None:
        job = self.load(job_id)
        if self._owned_frames(job_id, "idle") <= 1:
            redo = [k for k in (job.get("redraw_next") or []) if k and k != "idle"]
            redo.insert(0, "idle")
            self.update(job_id, redraw_next=redo)
            job = self.load(job_id)
        queue = list(job.get("queue") or [])
        if self._local_speed() and queue and not job.get("speed_queue"):
            queue = self._speed_queue(queue)
            accepted = [
                k for k in (job.get("accepted") or [])
                if not (k == "idle" and self._owned_frames(job_id, k) <= 1)
            ]
            self.update(
                job_id,
                queue=queue,
                accepted=accepted,
                cursor=0,
                speed_queue=True,
                message="Speed mode — %dpx sheets, %d refine passes. Idle is redrawn as a real clip, not the still preview."
                % (int((policy.load_config().get("local_clip_size") or [768])[0]), int(policy.load_config().get("local_clip_steps") or 2)),
            )
            job = self.load(job_id)
        cursor = int(job.get("cursor") or 0)
        while True:
            job = self.load(job_id)
            if job.get("state") == "cancelled":
                return
            redo = [k for k in (job.get("redraw_next") or []) if k]
            if redo:
                key = str(redo[0])
                self.update(job_id, redraw_next=redo[1:], clip_key=key)
                self._clear_unowned(job_id, key)
                accepted = [k for k in (job.get("accepted") or []) if k != key]
                self.update(job_id, accepted=accepted)
                ok = self._one_clip(job_id, key)
                if not ok:
                    return
                job = self.load(job_id)
                owned = self._owned_frames(job_id, key)
                accepted = list(job.get("accepted") or [])
                real = owned > 1 or (owned > 0 and key != "idle")
                if real and key not in accepted:
                    accepted.append(key)
                elif not real and key in accepted:
                    accepted = [k for k in accepted if k != key]
                self.update(job_id, accepted=accepted, state="generating_clips", clip_key=key)
                self._publish_progress(job_id)
                continue
            queue = list(job.get("queue") or [])
            cursor = int(job.get("cursor") or 0)
            if cursor >= len(queue):
                break
            key = queue[cursor]
            owned = self._owned_frames(job_id, key)
            # A one-frame preview is not an animation. Draw the real cel count.
            if key in (job.get("accepted") or []) and owned > 1:
                cursor += 1
                self.update(job_id, cursor=cursor)
                continue
            # Do not bill a second 8-pack in the same pass after QA already nacked it.
            if key in (job.get("qa_failed") or []) and owned <= 1:
                cursor += 1
                self.update(job_id, cursor=cursor)
                continue
            ok = self._one_clip(job_id, key)
            if not ok:
                return
            job = self.load(job_id)
            owned = self._owned_frames(job_id, key)
            accepted = list(job.get("accepted") or [])
            real = owned > 1 or (owned > 0 and key != "idle")
            if real and key not in accepted:
                accepted.append(key)
            elif not real and key in accepted:
                accepted = [k for k in accepted if k != key]
            cursor += 1
            self.update(job_id, accepted=accepted, cursor=cursor, state="generating_clips", clip_key=key)
            self._publish_progress(job_id)
        self._publish_progress(job_id)
        job = self.load(job_id)
        if job.get("redraw_next"):
            return
        queue = list(job.get("queue") or [])
        gap = len([k for k in queue if k not in self._art_keys(job)])
        note = "Every move is drawn." if gap == 0 else "%d moves still have no art. Draw them again from the list." % gap
        self.update(job_id, state="ready", message=note, running=False)

    def _one_clip(self, job_id: str, key: str) -> bool:
        if self._is_cancelled(job_id):
            return False
        note = ""
        label = _friendly_clip(key)
        cfg = policy.load_config()
        speed = self._local_speed(cfg)
        flux = str(cfg.get("preset") or "") in ("horde", "fal", "flux", "flux_free")
        max_tries = 1 if str(cfg.get("preset") or "") == "fal" else (2 if (speed or str(cfg.get("preset") or "") == "http") else (3 if flux else 8))
        last_frames: list = []
        for attempt in range(max_tries):
            if self._is_cancelled(job_id):
                return False
            self.update(
                job_id,
                state="repairing" if attempt else "generating_clips",
                clip_key=key,
                message=("Redrawing the %s." % label) if attempt else ("Drawing the %s." % label),
            )
            gen_guide.mark(
                self.jobs / job_id,
                key,
                "repairing" if attempt else "drawing",
                note[:200] if attempt and note else "",
            )
            try:
                frames, hard_err = self._produce(job_id, key, note)
            except Exception as exc:
                hard_err = str(exc)
                frames = []
            if self._is_cancelled(job_id):
                return False
            if hard_err and image_client.is_billing_error(hard_err):
                self.log("%s %s billing hold: %s" % (job_id, key, hard_err[:160]))
                gen_guide.mark(self.jobs / job_id, key, "queued", "image account needs credit")
                bill = (
                    "OpenAI image credit is empty. Add funds, then this fighter continues."
                    if str(cfg.get("preset") or "") in ("openai", "openai_compatible")
                    else "fal has the key but the account needs credit. Add funds at fal.ai/dashboard — then this fighter continues."
                )
                self._hold(job_id, 90, bill)
                return False
            if hard_err and image_client.is_wait_error(hard_err):
                # The picture never got a turn on the GPU. Not a failed move, not a used try.
                self.log("%s %s waiting on GPU: %s" % (job_id, key, hard_err[:160]))
                gen_guide.mark(self.jobs / job_id, key, "queued", "waiting for the GPU")
                self._hold(job_id, 20, "GPU is busy with another program. The %s resumes in a moment." % label)
                return False
            if frames:
                last_frames = frames
            if not frames or (hard_err and len(frames) < 2):
                note = hard_err or note or "the picture did not come back"
                self.log("%s %s try %s: %s" % (job_id, key, attempt + 1, note))
                continue
            if hard_err:
                self.log("%s %s partial keep (%d cels): %s" % (job_id, key, len(frames), hard_err[:120]))
            decision, detail = self._review(job_id, key, frames)
            if decision == "pass":
                n = self._save_clip(job_id, key, frames)
                if self._clip_enough(key, n):
                    gen_guide.mark(self.jobs / job_id, key, "accepted", "passed QA")
                    self.update(job_id, message="%s is in (%d cels)." % (label, n))
                    return True
            note = detail or note
            gen_guide.mark(self.jobs / job_id, key, "repairing", note[:200])
            self.log("%s %s review: %s" % (job_id, key, note))
        n = self._save_clip(job_id, key, last_frames)
        if self._clip_enough(key, n):
            gen_guide.mark(self.jobs / job_id, key, "accepted", "kept billed cels after QA: %s" % (note[:160] if note else "nags"))
            self.log("%s %s kept %d billed cels (%s)" % (job_id, key, n, note[:120] if note else "qa"))
            self.update(job_id, message="%s is in (%d cels). Drawing the next move." % (label, n))
            return True
        job = self.load(job_id)
        failed = list(job.get("qa_failed") or [])
        if key not in failed:
            failed.append(key)
        self.log("QA failed for %s after %d tries: %s" % (key, max_tries, note))
        self.update(
            job_id,
            qa_failed=failed,
            message="Could not keep the %s — redraw from the clip list." % label,
        )
        return True

    def _clear_unowned(self, job_id: str, key: str) -> None:
        work = self.jobs / job_id / "fighter.json"
        if not work.is_file():
            return
        doc = json.loads(work.read_text(encoding="utf-8"))
        clip = (doc.get("clips") or {}).get(key)
        if isinstance(clip, dict):
            clip["frames"] = []
            clip["boxes"] = []
        pack.scrub_foreign(doc, job_id)
        work.write_text(json.dumps(doc), encoding="utf-8")
        if doc.get("playable"):
            pack.write_public(self.storage, job_id, doc)

    def _draw_cel(
        self, job_id: str, key: str, index: int, count: int, cfg: dict,
        prompt: str, refs: list, seed: int, mode: str, air_top: int, target_core: float,
    ):
        """One fal edit. None when the picture cannot be placed."""
        t0 = self._begin_draw(job_id, "clip")
        try:
            png = image_client.draw(
                cfg, prompt, refs, purpose="clip", seed=seed,
                on_wait=self._gpu_wait_cb(job_id, "%s %d/%d" % (_friendly_clip(key), index + 1, count)),
            )
        finally:
            self._end_draw(job_id, t0)
        im = Image.open(io.BytesIO(png)).convert("RGBA")
        try:
            im = register.knock_background(im, paper_white=False)
            frame = register.place_to_core(
                im, target_core, "air" if mode == "air" else mode, air_top,
            )
        except ValueError as exc:
            self.log("%s %s cel %d: %s" % (job_id, key, index + 1, exc))
            return None
        junk = register.reject_cel(frame, pose_overlay=False)
        if junk:
            self.log("%s %s cel %d skipped (%s)" % (job_id, key, index + 1, junk))
            return None
        return frame

    def _produce_serial(
        self, job_id: str, job: dict, key: str, count: int, action: str, plan: dict,
        repair: str, cfg: dict, refs: list, mode: str, guide: dict | None = None,
    ) -> tuple[list[Image.Image], str]:
        """One cel per picture, each request matching the Sprite Generation Guide + clip plan."""
        ident = self.jobs / job_id / "identity.png"
        air_top = int(job.get("air_top") or 80)
        ident_im = None
        if ident.is_file():
            try:
                ident_im = Image.open(ident).convert("RGBA")
            except OSError:
                ident_im = None
        target_core = register.core_target(ident_im, crouch=(mode == "crouch"))
        why = str((job.get("redraw_why") or {}).get(key) or "")
        if why and why not in (repair or ""):
            repair = ((repair or "") + " " + why).strip()
        beats = list(plan.get("frames") or [])
        guide = guide or self._ensure_guide(job_id, queue=list(job.get("queue") or []))
        spoken = gen_guide.spoken_plan(guide, key, plan) if guide else action
        placed: list[Image.Image] = []
        for i in range(count):
            if self._is_cancelled(job_id):
                return [], "cancelled"
            beat = beats[i] if i < len(beats) else {}
            flux = str(cfg.get("preset") or "") in ("horde", "fal", "flux", "flux_free")
            has_prev = (not flux) and bool(placed)
            prev_beat = beats[i - 1] if has_prev and i > 0 and i - 1 < len(beats) else None
            if guide and flux:
                prompt = gen_guide.fal_cel_prompt(guide, key, beat, i, count, repair=repair, cfg=cfg)
            elif guide:
                prompt = gen_guide.cel_request(
                    guide, key, beat, i, count, repair=repair,
                    prev_frame=prev_beat, has_prev_image=has_prev, cfg=cfg,
                )
            else:
                prompt = self._identity_prompt(job, True, action, repair=repair)
            self.update(
                job_id,
                clip_key=key,
                clip_cel=i + 1,
                clip_count=count,
                clip_beat=str(beat.get("visual_beat") or ""),
                clip_spoken=spoken,
                message="Drawing the %s  %d / %d" % (_friendly_clip(key), i + 1, count),
            )
            # OpenAI images.edit: identity + previous cel (Pencil Man path).
            # FLUX: identity only — a second image makes every cel a copy.
            cel_refs: list = [ident] if ident.is_file() else list(refs[:1])
            if has_prev and placed:
                prev_dir = self.jobs / job_id / "poses"
                prev_dir.mkdir(parents=True, exist_ok=True)
                prev_path = prev_dir / "prev_cel.png"
                placed[-1].save(prev_path, format="PNG")
                cel_refs = cel_refs[:1] + [prev_path]
            seed = int(hashlib.md5(("%s:%s:%d" % (job_id, key, i)).encode()).hexdigest()[:8], 16) & 0x7FFFFFFF
            frame = self._draw_cel(
                job_id, key, i, count, cfg, prompt, cel_refs, seed, mode, air_top, target_core,
            )
            if frame is None:
                continue
            import motion_qa

            delta = motion_qa.pose_delta(placed[-1], frame) if placed else 1.0
            if placed and key not in motion_qa.STILL_OK and delta < motion_qa.COPY_DELTA:
                self.log(
                    "%s %s cel %d copied the last pose (delta %.3f), redrawing once"
                    % (job_id, key, i + 1, delta)
                )
                copy_fix = "The last image copied the reference stance. Move the limbs into the pose above. The silhouette must be clearly different."
                if not guide:
                    again = prompt
                elif flux:
                    again = gen_guide.fal_cel_prompt(guide, key, beat, i, count, repair=copy_fix, cfg=cfg)
                else:
                    again = gen_guide.cel_request(
                        guide, key, beat, i, count, repair=copy_fix,
                        prev_frame=prev_beat, has_prev_image=has_prev, cfg=cfg,
                    )
                redrawn = self._draw_cel(
                    job_id, key, i, count, cfg, again, cel_refs, seed + 97, mode, air_top, target_core,
                )
                if redrawn is not None and motion_qa.pose_delta(placed[-1], redrawn) >= delta:
                    frame = redrawn
            placed.append(frame)
            self._save_clip(job_id, key, placed)
            self._publish_progress(job_id)
        if len(placed) < 2:
            return placed, "not enough cels landed"
        return placed, ""

    def _produce(self, job_id: str, key: str, repair: str) -> tuple[list[Image.Image], str]:
        if self._is_cancelled(job_id):
            return [], "cancelled"
        job = self.load(job_id)
        template = catalog.load_fighter(job["template_id"])
        folder = self.jobs / job_id
        guide = self._ensure_guide(job_id, queue=list(job.get("queue") or []))
        count = catalog.cel_count(template, key)
        planned_n = int((guide.get("clips") or {}).get(key, {}).get("cels") or 0)
        if planned_n >= 4:
            count = planned_n
        cols, rows = register.grid_shape(count)
        action = gen_guide.silhouette(guide, key) or catalog.action_for(template, key)
        cfg = policy.load_config()
        timing = None
        try:
            import redraw_specs

            timing = redraw_specs.timing_for(template, key)
        except Exception:
            pass
        edited = bool((guide.get("clips") or {}).get(key, {}).get("edited"))
        plan = director.fallback_plan(key, count, action, folder=folder, timing=timing, force=edited)
        if director.can_plan(cfg):
            try:
                kit_story = ""
                try:
                    import fight_kit

                    kit_story = fight_kit.story(job.get("fight_kit") or guide.get("kit") or {}, key)
                except Exception:
                    kit_story = ""
                planned = director.complete(
                    cfg, director.director_text(),
                    "Plan clip `%s` as a sprite brief, %d unique cels (drawings, not combat ticks). "
                    "Schema: visual_beat, torso_and_head, near_arm, far_arm, near_leg, far_leg, "
                    "material_follow_through. "
                    "Every frame is a NEW solid pose of THIS same move. Cel N must progress from cel N-1. "
                    "Never repeat visual_beat. Never write only 'startup N of M'. "
                    "Name what changed: which limb, how far, torso tilt, feet, face. "
                    "This is %s doing this move — write the request as if you are asking for that sprite.\n"
                    "Move for this button: %s\n"
                    "Action / silhouette: %s\nThis character: %s — %s\n"
                    "Do not plan a portrait or a different character."
                    % (
                        key, count,
                        job.get("display_name", "this fighter"),
                        kit_story or action,
                        action,
                        job.get("display_name", ""),
                        job.get("concept", ""),
                    ),
                    director.plan_schema(count), "clip_plan", planning=True,
                )
                if planned and len(planned.get("frames") or []) == count:
                    import clip_plan

                    plan = clip_plan.finalize(planned.get("frames") or [], key, count)
                    clip_plan.save_cached(folder, plan)
            except Exception as exc:
                self.log("plan fallback %s: %s" % (key, exc))
        spoken = gen_guide.spoken_plan(guide, key, plan) if guide else action
        gen_guide.patch_clip(folder, key, spoken=spoken)
        why = str((job.get("redraw_why") or {}).get(key) or "")
        if why and why not in (repair or ""):
            repair = ((repair or "") + " " + why).strip()
        prompt = self._identity_prompt(job, count == 1, action, count, cols, rows, plan, repair)
        refs = [folder / "identity.png"]
        mode = catalog.mode_for(key)
        flux = str(cfg.get("preset") or "") in ("horde", "fal", "flux", "flux_free")
        openai = str(cfg.get("preset") or "") == "openai"
        if flux or openai:
            return self._produce_serial(
                job_id, job, key, count, action, plan, repair, cfg, refs, mode, guide=guide,
            )
        if not flux:
            if mode == "air":
                refs.append(self.jobs / job_id / "air_anchor.png")
            elif mode == "crouch":
                refs.append(self.jobs / job_id / "crouch_anchor.png")
        clip_sz = cfg.get("local_clip_size") or [1024, 1024]
        pw, ph = int(clip_sz[0]), int(clip_sz[1])
        if count > 8 and pw < 1024 and str(cfg.get("preset") or "") == "http":
            # 14-24 cels in a 768 sheet leaves each figure ~100 px tall. Spend the extra few seconds.
            pw = ph = 1024
        if count > 1 and str(cfg.get("preset") or "") == "http":
            # img2img at 2 steps copies its reference. One big identity in → one big body out,
            # which is the "still picture sliding" bug. Start from a grid of the same character
            # instead, one copy per cell, so every cell comes back as this fighter in its own pose.
            base = refs[-1] if refs[-1].is_file() else refs[0]
            tiled = self._tiled_ref(job_id, key, base, count, cols, rows, pw, ph)
            if tiled is not None:
                refs = [tiled]
        pose_path = None
        # At 2-3 refine passes the model traces the stick figures instead of following them;
        # the lines came out in the finished cels. The jittered grid reference carries the motion instead.
        if cfg.get("use_pose_guide", True) and str(cfg.get("preset") or "") == "http":
            import pose_guide

            pose_sheet = pose_guide.sheet_from_plan(
                plan, count, cols, rows, pw, ph, air=(mode == "air")
            )
            pose_dir = self.jobs / job_id / "poses"
            pose_dir.mkdir(parents=True, exist_ok=True)
            pose_path = pose_dir / ("%s.png" % key)
            pose_sheet.save(pose_path, format="PNG")
            prompt = prompt + " " + pose_guide.plan_pose_hint(plan, count)
        t0 = self._begin_draw(job_id, "clip")
        try:
            png = image_client.draw(
                self._draw_cfg(cfg, job), prompt, refs, purpose="clip", pose_path=pose_path,
                size=(pw, ph) if str(cfg.get("preset") or "") == "http" else None,
                on_wait=self._gpu_wait_cb(job_id, _friendly_clip(key)),
            )
        finally:
            self._end_draw(job_id, t0)
        if self._is_cancelled(job_id):
            return [], "cancelled"
        sheet = Image.open(io.BytesIO(png)).convert("RGBA")
        if count == 1:
            cells = [sheet]
        else:
            cells = register.split_sheet(sheet, count, cols, rows)
            if register.boundary_overlap(cells, cols, rows):
                return [], "poses overlap a cell boundary or were cut mid-figure"
        scale = float(job.get("scale") or 1.0)
        air_top = int(job.get("air_top") or 80)
        # Keep the raw sheet so a size correction never needs another paid picture.
        try:
            sheets = self.jobs / job_id / "sheets"
            sheets.mkdir(parents=True, exist_ok=True)
            sheet.save(sheets / ("%s.png" % key), format="PNG")
        except OSError:
            pass
        try:
            local = str(cfg.get("preset") or "") == "http"
            clean = [register.knock_background(c, paper_white=local) for c in cells]
        except ValueError as exc:
            return [], str(exc)
        ident_im = None
        ident_path = self.jobs / job_id / "identity.png"
        if ident_path.is_file():
            try:
                ident_im = Image.open(ident_path).convert("RGBA")
            except OSError:
                ident_im = None
        target_core = register.core_target(ident_im, crouch=(mode == "crouch"))
        if count > 1:
            scale = self._sheet_scale(job_id, job, key, clean, "%dx%d" % (cols, rows), mode)
        placed = []
        hashes = []
        control = max(0, len(cells) // 2)
        ground_keys = {"idle", "walk_forward", "walk_backward", "stand_block", "crouch"}
        air_keys = {"air_hit_light", "air_hit_heavy", "air_tumble", "air_parry", "thrown_up"}
        for i, cell in enumerate(clean):
            try:
                frame = register.place_to_core(cell, target_core, mode, air_top)
            except ValueError:
                frame = register.fit_pose(cell, scale, "air" if mode == "air" else "ground", air_top, paper_white=False)
            if i == control and key in ground_keys:
                err = register.check_placed(frame, "ground")
            elif i == control and key in air_keys:
                err = register.check_placed(frame, "air")
            else:
                err = register.check_loose(frame)
            if err:
                return [], err
            junk = register.reject_cel(frame)
            if junk:
                return [], junk
            placed.append(frame)
            hashes.append(register.png_hash(frame))
        if len(set(hashes[:3])) < min(3, len(hashes)):
            return [], "the opening poses repeat"
        empty = 0
        for frame in placed:
            if register.opaque_bbox(frame) is None:
                empty += 1
        if count > 1 and empty:
            return [], "a cell in the sheet is empty"
        return placed, ""

    def _tiled_ref(self, job_id: str, key: str, base: Path, count: int, cols: int, rows: int, pw: int, ph: int) -> Path | None:
        """Reference sheet for a grid clip: the approved figure placed once in every cell."""
        try:
            fig = Image.open(base).convert("RGBA")
        except (OSError, ValueError):
            return None
        box = register.opaque_bbox(fig)
        if not box:
            return None
        fig = fig.crop(box)
        cw, ch = pw // cols, ph // rows
        margin = 0.12
        fit_w, fit_h = int(cw * (1 - 2 * margin)), int(ch * (1 - 2 * margin))
        scale = min(fit_w / max(fig.width, 1), fit_h / max(fig.height, 1))
        fig = fig.resize((max(1, int(fig.width * scale)), max(1, int(fig.height * scale))), Image.Resampling.LANCZOS)
        sheet = Image.new("RGBA", (pw, ph), (0, 0, 0, 255))
        import math

        for i in range(count):
            # Identical copies come back as identical cels ("motion is too static"). Give every
            # cell its own lean, bob and stretch along the clip's arc so the model has motion to keep.
            phase = (i / float(count)) * 2.0 * math.pi
            lean = 6.0 * math.sin(phase)
            stretch = 1.0 + 0.06 * math.sin(phase + math.pi / 2.0)
            bob = int(0.04 * ch * math.sin(2.0 * phase))
            cell = fig.resize(
                (max(1, int(fig.width * stretch)), max(1, int(fig.height / stretch))), Image.Resampling.LANCZOS
            ).rotate(lean, resample=Image.Resampling.BICUBIC, expand=True)
            cx = (i % cols) * cw + (cw - cell.width) // 2
            cy = (i // cols) * ch + ch - int(ch * margin) - cell.height + bob
            sheet.alpha_composite(cell, (max(0, cx), max(0, cy)))
        dest = self.jobs / job_id / "refs"
        dest.mkdir(parents=True, exist_ok=True)
        out = dest / ("%s.png" % key)
        sheet.save(out, format="PNG")
        return out

    def _sheet_scale(self, job_id: str, job: dict, key: str, clean: list, geo: str, mode: str) -> float:
        """One scale for the whole sheet, from the tallest figure in it.

        The approved identity is a single 1024 picture. A grid cell frames the figure much smaller,
        so reusing the identity scale drew every fighter at about half height. Air-only sheets can be
        all curled up, so they borrow the standing height learned from a ground sheet of the same grid.
        """
        own = register.sheet_height(clean)
        if own <= 0:
            return float(job.get("scale") or 1.0)
        learned = dict(job.get("geo_h") or {})
        known = float(learned.get(geo) or 0)
        air_only = key in {"air_hit_light", "air_hit_heavy", "air_tumble", "air_parry", "thrown_up", "thrown", "grabbed"}
        if known and (air_only or own < known * 0.88 or own > known * 1.12):
            height = known
        else:
            height = float(own)
        if not known and not air_only:
            learned[geo] = own
            self.update(job_id, geo_h=learned)
        scale = register.STANDING / max(height, 1.0)
        self.log("%s %s sheet %s tallest %dpx -> scale %.3f" % (job_id, key, geo, own, scale))
        return scale

    def _qa_context(self, job_id: str) -> tuple[dict, dict | None, dict]:
        import combat_qa

        job = self.load(job_id)
        work = self.jobs / job_id / "fighter.json"
        doc = json.loads(work.read_text(encoding="utf-8")) if work.is_file() else {}
        idle_boxes = None
        idle_dir = self.storage / "forge" / "fighters" / job["id"] / "v1" / "idle"
        if idle_dir.is_dir():
            first = pack.color_pngs(idle_dir)
            if first:
                idle_boxes = register.measure_boxes(Image.open(first[0]).convert("RGBA"))
        if idle_boxes is None:
            ident = self.jobs / job_id / "identity.png"
            if ident.is_file():
                idle_boxes = register.measure_boxes(Image.open(ident).convert("RGBA"))
        used = dict(job.get("clip_sigs") or {})
        return doc, idle_boxes, used

    def _review(self, job_id: str, key: str, frames: list[Image.Image]) -> tuple[str, str]:
        import clip_qa

        cfg = policy.load_config()
        ident = self.jobs / job_id / "identity.png"
        doc, idle_boxes, used_sigs = self._qa_context(job_id)
        local_mode = str(cfg.get("preset") or "") == "http"
        flux = str(cfg.get("preset") or "") in ("horde", "fal", "flux", "flux_free")
        local_decision, local_detail = clip_qa.review_clip(
            ident, frames, key, doc=doc, idle_boxes=idle_boxes, used_sigs=used_sigs,
        )
        try:
            import doctor

            report = getattr(clip_qa.review_clip, "last_report", None)
            if report:
                doctor.merge_job(self.jobs / job_id, key, report)
        except Exception:
            pass
        if flux:
            low = (local_detail or "").lower()
            # Identity nags are expected on an edit model. A copied pose is not.
            if local_decision == "repair" and ("too static" in low or "motion stutters" in low):
                self.log("%s %s pose did not change: %s" % (job_id, key, low[:180]))
                return "repair", local_detail
            if local_decision == "repair":
                self.log("%s %s fal QA nag (keeping cels): %s" % (job_id, key, (local_detail or "")[:180]))
            return "pass", local_detail or "fal"
        if local_decision == "repair":
            return "repair", local_detail

        sheet = self._contact(frames)
        path = self.jobs / job_id / "contact.png"
        sheet.save(path, format="PNG")
        job = self.load(job_id)
        template = catalog.load_fighter(job["template_id"])
        action = catalog.action_for(template, key)
        user = (
            "Clip %s. Action: %s. Compare every cel to the frozen identity. "
            "Reject grid bleed (a chopped-off second body, face, or limb from another cell), cropped canvas, "
            "cloned or static poses, and moves that never show a clear extended hit. "
            "The sequence must read as one connected animation with meaningful cel-to-cel motion. "
            "At normal footsies spacing the active frames must look like they would hit a standing opponent "
            "(not a whiff). Reject generic idle loops or copy-paste from another button family. "
            "Use the review schema."
        ) % (key, action)
        try:
            data = director.complete(
                cfg, director.review_text(), user, director.review_schema(), "visual_review",
                [ident, path], review=True,
            )
        except Exception as exc:
            self.log("review uncertain %s: %s" % (key, exc))
            if local_mode:
                return local_decision, local_detail or "The reviewer could not run (%s)." % exc
            return "uncertain", "The reviewer could not run (%s)." % exc
        if not data:
            if local_mode:
                return local_decision, local_detail or "The reviewer returned nothing."
            return "uncertain", "The reviewer returned nothing."
        decision = str(data.get("decision") or "uncertain")
        issues = data.get("issues") or []
        detail = "; ".join(
            "cel %s %s: %s" % (row.get("frames"), row.get("category"), row.get("repair_instruction") or row.get("evidence"))
            for row in issues[:4]
        )
        if decision not in ("pass", "repair", "uncertain"):
            decision = "uncertain"
        vision_detail = detail or str(data.get("identity_review") or "")
        if decision == "repair":
            return "repair", vision_detail
        if decision == "pass":
            return "pass", vision_detail
        if local_mode:
            return local_decision, local_detail or vision_detail
        if local_decision == "repair":
            return "repair", local_detail or vision_detail
        return "uncertain", vision_detail

    def _contact(self, frames: list[Image.Image]) -> Image.Image:
        thumb = 128
        sheet = Image.new("RGBA", (thumb * max(1, len(frames)), thumb), (0, 0, 0, 0))
        for i, frame in enumerate(frames):
            sheet.alpha_composite(frame.resize((thumb, thumb), Image.Resampling.NEAREST), (i * thumb, 0))
        return sheet

    def _clip_enough(self, key: str, n: int) -> bool:
        return n > 1

    def _save_clip(self, job_id: str, key: str, frames: list[Image.Image]) -> int:
        """Write billed cels to disk. Drop only true junk (stick / empty). Never abort the whole clip."""
        if not frames:
            return 0
        job = self.load(job_id)
        usable: list[Image.Image] = []
        for i, frame in enumerate(frames):
            junk = register.reject_cel(frame, pose_overlay=False)
            if junk:
                self.log("dropped %s/%s cel %d: %s" % (job_id, key, i + 1, junk))
                continue
            usable.append(frame)
        if not usable:
            return 0
        version = self.storage / "forge" / "fighters" / job["id"] / "v1" / key
        version.mkdir(parents=True, exist_ok=True)
        for old in version.glob("*.png"):
            try:
                old.unlink()
            except OSError:
                pass
        paths = []
        measured = []
        for i, frame in enumerate(usable):
            dest = version / ("%02d.png" % i)
            frame.save(dest, format="PNG")
            pack.bake_normal(dest)
            paths.append(pack.to_user(self.storage, dest))
            measured.append(register.measure_boxes(frame))
        work = self.jobs / job_id / "fighter.json"
        doc = json.loads(work.read_text(encoding="utf-8"))
        pack.set_clip_frames(doc, key, paths, measured)
        if key == "idle" and paths:
            pack.touch_portrait(doc, paths[0])
        work.write_text(json.dumps(doc), encoding="utf-8")
        try:
            import combat_qa

            sig = combat_qa.clip_sig(usable)
            sigs = dict(job.get("clip_sigs") or {})
            sigs[sig] = key
            self.update(job_id, clip_sigs=sigs)
        except Exception:
            pass
        return len(usable)

    def _seed_versus(self, job_id: str) -> None:
        """Approved identity goes on the Versus roster immediately. Later clips replace stand-ins."""
        job = self.load(job_id)
        ident = self.jobs / job_id / "identity.png"
        work = self.jobs / job_id / "fighter.json"
        if not ident.is_file() or not work.is_file():
            return
        doc = json.loads(work.read_text(encoding="utf-8"))
        if pack.seed_idle_from_identity(self.storage, job["id"], ident, doc):
            work.write_text(json.dumps(doc), encoding="utf-8")
            self.log("%s seeded Versus idle from identity" % job_id)
        self._publish_progress(job_id)

    def _publish_progress(self, job_id: str, force_complete: bool = False) -> None:
        job = self.load(job_id)
        work = self.jobs / job_id / "fighter.json"
        if not work.is_file():
            return
        doc = json.loads(work.read_text(encoding="utf-8"))
        ident = self.jobs / job_id / "identity.png"
        idle_frames = ((doc.get("clips") or {}).get("idle") or {}).get("frames") or []
        idle_bad = len(idle_frames) <= 1 and bool(idle_frames) and not self._cels_pass(job["id"], "idle", idle_frames)
        if ident.is_file() and (idle_bad or pack.seed_idle_from_identity(self.storage, job["id"], ident, doc)):
            if idle_bad:
                pack.reset_to_identity(self.storage, job["id"], ident, doc)
                self.log("%s Versus reset to the approved identity — Turbo stick-figures thrown out" % job_id)
            work.write_text(json.dumps(doc), encoding="utf-8")
        accepted = set()
        for key, clip in (doc.get("clips") or {}).items():
            if pack.is_stand_in(clip):
                continue
            own = "forge/fighters/%s/v1/%s/" % (job["id"], key)
            frames = (clip or {}).get("frames") or []
            if frames and all(own in str(f) for f in frames) and self._cels_pass(job["id"], key, frames):
                accepted.add(key)
        play = set(job.get("play") or [])
        versus_ready = "idle" in accepted or ident.is_file()
        select_ready = set(catalog.SELECT_MIN).issubset(accepted) and "idle" in accepted
        playable_full = play.issubset(accepted) and "idle" in accepted
        cfg = policy.load_config()
        if playable_full and cfg.get("playback_audit_on_ready"):
            audit = Path(__file__).resolve().parent / "run_playback_audit.py"
            try:
                r = subprocess.run(
                    [sys.executable, str(audit), "--forge", job_id],
                    cwd=str(audit.parent),
                    capture_output=True,
                    text=True,
                    timeout=180,
                )
            except (OSError, subprocess.TimeoutExpired) as exc:
                playable_full = False
                self.log("playback audit error %s: %s" % (job_id, exc))
            else:
                if r.returncode != 0:
                    playable_full = False
                    tail = (r.stdout or r.stderr or "")[-400:]
                    self.log("playback audit failed %s: %s" % (job_id, tail))
        complete = set(job.get("queue") or []).issubset(accepted) and bool(job.get("queue"))
        doc["playable"] = versus_ready
        doc["complete"] = complete
        doc["forge_ready"] = playable_full
        if job.get("stats"):
            doc["stats"] = job["stats"]
        if versus_ready or accepted:
            pack.write_public(self.storage, job["id"], doc)
            snap = self.storage / "forge" / "fighters" / job["id"] / "v1" / "fighter.json"
            snap.parent.mkdir(parents=True, exist_ok=True)
            snap.write_text(json.dumps(doc), encoding="utf-8")
        self.update(
            job_id,
            playable=versus_ready,
            complete=complete,
            fighter_id=job["id"] if versus_ready else job.get("fighter_id", ""),
        )

    def approve_design(self, job_id: str) -> dict:
        job = self.load(job_id)
        if job.get("state") != "awaiting_design_approval":
            raise ValueError("This design is not waiting for approval.")
        policy.allow_drawing()
        folder = self.jobs / job_id
        if not self._anchors_fresh(job_id, job) and (
            (folder / "crouch_anchor.png").is_file() or (folder / "fighter.json").is_file()
        ):
            self._wipe_derived(job_id, "a new design was approved")
        return self.update(job_id, state="locking_references", hold_until=0, message="Design locked.")

    def retry_design(self, job_id: str) -> dict:
        job = self.load(job_id)
        if job.get("state") != "awaiting_design_approval":
            raise ValueError("There is no design to redraw.")
        policy.allow_drawing()
        self._ensure_art_spoken(job_id, force=True)
        return self.update(
            job_id,
            state="designing",
            design_attempts=0,
            design_repair="",
            draw_started=0,
            preview_rel="",
            identity_sha256="",
            message="Redrawing from your concept only.",
        )

    def resolve_review(self, job_id: str, decision: str) -> dict:
        job = self.load(job_id)
        if job.get("state") != "needs_review":
            raise ValueError("Nothing is waiting for review.")
        if decision == "pass":
            if not job.get("hard_ok"):
                raise ValueError("File checks failed. Retry the clip. Passing it would ship a broken pose.")
            return self.update(job_id, state="generating_clips", review_decision="pass", message="Accepted.")
        if decision == "retry":
            return self.update(job_id, state="generating_clips", review_decision="retry", message="Retrying the clip.")
        raise ValueError("Use pass or retry.")

    def rewrite_clip_action(self, job_id: str, body: dict) -> dict:
        """Player edits the factory's own prompt for one move. Does not start a draw by itself."""
        job = self.load(job_id)
        key = str(body.get("clip") or body.get("key") or "").strip()
        action = " ".join(str(body.get("action") or "").split())
        queue = list(job.get("queue") or [])
        if key not in queue:
            raise ValueError("That move is not on this fighter.")
        if not (8 <= len(action) <= 800):
            raise ValueError("Write 8 to 800 characters for this move.")
        reason = policy.moderate(action)
        if reason:
            raise ValueError(reason)
        import clip_plan

        clip_plan.drop_cached(self.jobs / job_id, key)
        gen_guide.patch_clip(self.jobs / job_id, key, action=action, edited=True, spoken=action)
        return self.update(
            job_id,
            message="Updated the prompt for the %s. Redraw it to use the new write-up." % _friendly_clip(key),
        )

    def redraw_clip(self, job_id: str, body: dict) -> dict:
        """Redraw one finished (or failed) move. The rest of the factory keeps going."""
        job = self.load(job_id)
        key = str(body.get("clip") or body.get("key") or "").strip()
        queue = list(job.get("queue") or [])
        if key not in queue:
            raise ValueError("That move is not on this fighter.")
        if not (self.jobs / job_id / "identity.png").is_file():
            raise ValueError("Approve a design before redrawing a move.")
        st = str(job.get("state") or "")
        if st in ("designing", "queued", "awaiting_design_approval", "locking_references"):
            raise ValueError("Finish the design first, then redraw moves.")
        if st == "cancelled":
            raise ValueError("This fighter is cancelled.")
        action = " ".join(str(body.get("action") or "").split())
        if action:
            if not (8 <= len(action) <= 800):
                raise ValueError("Write 8 to 800 characters for this move.")
            reason = policy.moderate(action)
            if reason:
                raise ValueError(reason)
            import clip_plan

            clip_plan.drop_cached(self.jobs / job_id, key)
            gen_guide.patch_clip(self.jobs / job_id, key, action=action, edited=True, spoken=action)
        redo = [k for k in (job.get("redraw_next") or []) if k and k != key]
        redo.append(key)
        self._clear_unowned(job_id, key)
        accepted = [k for k in (job.get("accepted") or []) if k != key]
        failed = [k for k in (job.get("qa_failed") or []) if k != key]
        spoken = ""
        try:
            spoken = gen_guide.silhouette(gen_guide.load(self.jobs / job_id), key)
        except Exception:
            spoken = ""
        why = gen_guide.why_redraw(key, action or spoken)
        lessons = dict(job.get("redraw_why") or {})
        lessons[key] = why
        gen_guide.mark(self.jobs / job_id, key, "queued", why[:200])
        fields = {
            "redraw_why": lessons,
            "redraw_next": redo,
            "accepted": accepted,
            "qa_failed": failed,
            "complete": False,
            "hold_until": 0,
            "clip_key": key,
            "message": "Redrawing the %s." % _friendly_clip(key),
        }
        if st in ("ready", "failed"):
            with self.lock:
                self._cancelled.discard(job_id)
            fields.update(state="generating_clips", running=False)
        elif st in ("generating_clips", "repairing", "reviewing_clips", "needs_review"):
            fields["message"] = "The %s is next after the picture that is already on the GPU." % _friendly_clip(key)
        return self.update(job_id, **fields)

    def rewrite_brief(self, job_id: str, body: dict) -> dict:
        """Keep the same fighter id. Update the typed name / concept, then retry if it was stopped."""
        job = self.load(job_id)
        name = str(body.get("display_name") or "").strip()
        concept = str(body.get("concept") or "").strip()
        if name and not (1 <= len(name) <= 48):
            raise ValueError("Name must be 1 to 48 characters.")
        if concept and not (10 <= len(concept) <= 1000):
            raise ValueError("Describe the fighter in 10 to 1000 characters.")
        if not name and not concept:
            raise ValueError("Write a name or a concept to update.")
        reason = policy.moderate("%s\n%s" % (name or job.get("display_name", ""), concept or job.get("concept", "")))
        if reason:
            raise ValueError(reason)
        fields = {}
        if name:
            fields["display_name"] = name
        if concept:
            fields["concept"] = concept
            fields["art_spoken"] = ""
            fields["fight_kit"] = None
        palette = body.get("palette")
        if isinstance(palette, list) and palette:
            fields["palette"] = palette
        with self.lock:
            self._cancelled.discard(job_id)
        job = self.update(job_id, **fields)
        if concept:
            job = self._ensure_art_spoken(job_id, force=True)
            self._ensure_guide(job_id, rebuild=True)
        work = self.jobs / job_id / "fighter.json"
        if work.is_file() and (name or concept):
            try:
                doc = json.loads(work.read_text(encoding="utf-8"))
                if name:
                    doc["name"] = name
                if concept:
                    doc["identity"] = concept[:400]
                    doc["appearance"] = concept[:800]
                work.write_text(json.dumps(doc), encoding="utf-8")
            except (json.JSONDecodeError, OSError):
                pass
        if job.get("state") in ("failed", "cancelled"):
            return self.restart(job_id)
        return job

    def restart(self, job_id: str) -> dict:
        """Re-queue a failed or cancelled job (local images do not need OpenAI credits)."""
        job = self.load(job_id)
        if job.get("state") not in ("failed", "cancelled"):
            raise ValueError("Only stopped fighters can be retried here.")
        policy.allow_drawing()
        with self.lock:
            self._cancelled.discard(job_id)
        self._ensure_art_spoken(job_id, force=True)
        folder = self.jobs / job_id
        ident = folder / "identity.png"
        if ident.is_file():
            try:
                from PIL import Image

                im = Image.open(ident).convert("RGBA")
                if register.thin_stick(im) or register.figure_too_small(im) or design_qa.check_identity(im):
                    ident.unlink(missing_ok=True)
                    self.log("%s identity was not a fighter — redrawing from the expanded concept" % job_id)
            except Exception:
                pass
        if (folder / "identity.png").is_file() and not self._anchors_fresh(job_id, job):
            if (folder / "crouch_anchor.png").is_file() or (folder / "fighter.json").is_file():
                self._wipe_derived(job_id, "restart after the preview changed")
            return self.update(
                job_id,
                state="locking_references",
                running=False,
                hold_until=0,
                message="Retrying from the approved design: anchors first, then every move.",
            )
        if (folder / "fighter.json").is_file() and (folder / "identity.png").is_file():
            queue = list(job.get("queue") or [])
            have = self._art_keys(job)
            todo = [k for k in queue if k not in have]
            if todo:
                accepted = [k for k in queue if k in have]
                return self.update(
                    job_id,
                    state="generating_clips",
                    complete=False,
                    running=False,
                    accepted=accepted,
                    qa_failed=[],
                    cursor=0,
                    hold_until=0,
                    message="Retrying the moves that were not drawn yet.",
                )
        return self.update(
            job_id,
            state="queued",
            running=False,
            design_attempts=0,
            message="Retrying. Images use your PC; move planning works offline if OpenAI is out.",
        )

    def prioritize(self, job_id: str) -> dict:
        """Bump this fighter ahead of others waiting on the worker (not past the active run)."""
        job = self.load(job_id)
        if job.get("state") not in WORKER_STATES:
            raise ValueError("Only fighters waiting on the factory can be moved up.")
        if job.get("running"):
            raise ValueError("This fighter is already running.")
        top = 0
        for row in self._pending_worker_jobs():
            if row["id"] == job_id:
                continue
            top = max(top, int(row.get("priority") or 0))
        return self.update(
            job_id,
            priority=top + 1,
            message="Moved to the front of the factory queue.",
        )

    def resume(self, job_id: str) -> dict:
        """Draw only the moves that have no art of their own yet."""
        job = self.load(job_id)
        if job.get("state") == "failed":
            return self.restart(job_id)
        if job.get("state") in ("cancelled", "designing", "queued", "awaiting_design_approval", "locking_references"):
            raise ValueError("This fighter is not ready to draw more moves.")
        policy.allow_drawing()
        if job.get("running") or job.get("state") in ("generating_clips", "repairing"):
            raise ValueError("Already drawing.")
        folder = self.jobs / job_id
        if not (folder / "identity.png").is_file():
            raise ValueError("The saved design is missing, so moves cannot be drawn.")
        if not self._anchors_fresh(job_id, job):
            if (folder / "crouch_anchor.png").is_file() or (folder / "fighter.json").is_file():
                self._wipe_derived(job_id, "resume after the preview changed")
            return self.update(
                job_id, state="locking_references", complete=False, running=False, hold_until=0,
                message="Anchors first, then every move, all from the approved design.",
            )
        queue = list(job.get("queue") or [])
        have = self._art_keys(job)
        todo = [k for k in queue if k not in have]
        if not todo:
            raise ValueError("Every move already has art.")
        accepted = [k for k in queue if k in have]
        return self.update(
            job_id, state="generating_clips", complete=False, running=False,
            accepted=accepted, qa_failed=[], cursor=0, hold_until=0,
            message="Drawing the %d missing moves." % len(todo),
        )

    def cancel(self, job_id: str) -> dict:
        with self.lock:
            self._cancelled.add(job_id)
            self.cv.notify_all()
        return self.update(
            job_id,
            state="cancelled",
            running=False,
            hold_until=time.time() + 365 * 24 * 3600,
            draw_started=0,
            message="Cancelled. No more pictures will be drawn for this fighter.",
        )

    def cancel_all(self) -> dict:
        """Stop every in-progress fighter, kill leftover redraw processes, pause billing."""
        import stop_gens

        policy.pause_drawing()
        killed = stop_gens.kill_draw_processes()
        ids: list[str] = []
        if self.jobs.is_dir():
            for folder in self.jobs.iterdir():
                path = folder / "job.json"
                if not path.is_file():
                    continue
                try:
                    job = json.loads(path.read_text(encoding="utf-8"))
                except (json.JSONDecodeError, OSError):
                    continue
                st = str(job.get("state") or "")
                if st in ("cancelled", "failed"):
                    continue
                if st == "ready" and not job.get("running"):
                    continue
                jid = str(job.get("id") or folder.name)
                try:
                    self.cancel(jid)
                    ids.append(jid)
                except Exception as exc:  # noqa: BLE001
                    self.log("cancel-all %s: %s" % (jid, exc))
        self.log("cancel-all jobs=%s killed=%s" % (ids, [row.get("pid") for row in killed]))
        return {
            "ok": True,
            "state": "cancelled",
            "cancelled": ids,
            "killed": killed,
            "paused": True,
            "message": "Every gen was stopped. Drawing is paused.",
        }

    def delete_job(self, job_id: str) -> dict:
        with self.lock:
            self._cancelled.add(job_id)
        job = {"id": job_id}
        try:
            job = self.load(job_id)
        except Exception:
            pass
        index_path = self.storage / "forge" / "fighters" / "index.json"
        if index_path.is_file():
            try:
                data = json.loads(index_path.read_text(encoding="utf-8"))
            except json.JSONDecodeError:
                data = {}
            ids = [i for i in data.get("ids", []) if i != job_id and i != job.get("fighter_id")]
            tmp = index_path.with_suffix(".tmp")
            tmp.write_text(json.dumps({"ids": ids}), encoding="utf-8")
            replace_file(tmp, index_path)
        for folder in (self.jobs / job_id, self.storage / "forge" / "fighters" / job_id):
            if folder.is_dir():
                shutil.rmtree(folder, ignore_errors=True)
        extra = job.get("fighter_id")
        if extra and extra != job_id:
            pub = self.storage / "forge" / "fighters" / str(extra)
            if pub.is_dir():
                shutil.rmtree(pub, ignore_errors=True)
        with self.lock:
            self._cancelled.discard(job_id)
        return {"id": job_id, "state": "deleted"}


def _friendly_clip(key: str) -> str:
    names = {
        "light_quick": "jab", "light_b": "cross", "light_c": "hook", "elbow": "elbow",
        "heavy_b": "kick", "heavy_normal": "heavy", "low_sweep": "sweep", "uppercut": "uppercut",
        "idle": "idle", "crouch": "crouch", "walk_forward": "walk", "walk_backward": "walk back",
        "jump": "jump", "throw": "throw", "stand_block": "stand block", "crouch_block": "crouch block",
        "knockout": "knockout", "air_hit_light": "air hit", "air_hit_heavy": "air launch",
        "air_tumble": "air tumble",
    }
    return names.get(key, key.replace("_", " "))


def _slug(text: str) -> str:
    out = []
    for ch in text.lower():
        if ch.isalnum():
            out.append(ch)
        elif out and out[-1] != "_":
            out.append("_")
    slug = "".join(out).strip("_")[:24]
    return slug
