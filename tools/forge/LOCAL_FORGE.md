# Local image generation (Forge)

## What “local” means (plain English)

- **Your game** still talks to **Forge on your PC** (`127.0.0.1:8766`) — same Create Fighter screens.
- **Pictures** are drawn by **your graphics card** (SDXL Turbo on port **8767**), not OpenAI’s image API — **no per-image bill**.
- **Small text calls** (move planning + optional vision review) can still use OpenAI if you have credits; if not, Forge uses **fallback plans** and **automatic pixel QA** (`clip_qa.py`) to retry bad clips.

## Same workflow?

Yes. Create Fighter, approve design, clip queue, Sprite Studio, and combat work the same. Only **where pictures are drawn** changes.

## Same quality?

**Not automatically.** OpenAI’s image API is tuned for reference edits and transparent fighters. Local **SDXL Turbo** is free per image but:

- Identity can drift across 50+ clips
- More retries / manual fix-up in Sprite Studio
- First model download is several GB

Use local for iteration; use OpenAI when you want shipping quality.

## FighterZ-style quality (three pillars)

Forge now targets all three together:

| Pillar | What we do |
| --- | --- |
| **Identity** | After you approve the body, Forge unloads Turbo, trains a **rank-4 identity LoRA** from identity + crouch/air (`identity_lora.py`), then every clip loads that LoRA (`synid` token). Falls back to img2img-only if VRAM or peft fails. |
| **Motion accuracy** | Director plan → cyan stick pose sheet (`pose_guide.py`) composited on the reference (`use_pose_guide`: true). On for local HTTP even in speed mode. |
| **Matte / size** | Corner-alpha leak gate + bbox lock vs the approved identity (height, width, floor line) in `design_qa` / `clip_qa`. After knock, `register` **unmixes** leftover paper / green / cyan on the silhouette edge (sprite-gen / FrameRonin) and strips faint corner watermarks. |
| **Doctor numbers** | Every reviewed clip writes `jobs/<id>/doctor.json` with bbox variance, corner leak %, interior holes, static pairs, palette drift. Re-audit: `python tools/forge/audit_clips.py --fighter byte_brawler --doctor` |
| **Versus idle** | Approving a body seeds an 8-cel **breathe** loop (feet pinned, chest bob). That is a stand-in — Forge still draws a real idle. Attacks never breathe. |
| **In-game smoothness** | `motion_qa.py` (foot line, stutter, hold variety) + combat QA; optional headless `run_playback_audit.py --forge JOB_ID` before `forge_ready` (`playback_audit_on_ready`: true) |

Re-audit existing clips: `python tools/forge/audit_clips.py --repair-list`

## What you still pay for

| Piece | Local mode |
| --- | --- |
| **Images** (design, anchors, clips) | **No OpenAI charge** — your GPU + electricity |
| **Director / classify** (text) | **Still OpenAI** unless you change `director_base_url` to a local OpenAI-compatible server |
| **Disk** | ~6–8 GB for SDXL Turbo weights (first run downloads) |

## Setup (Windows)

1. Install local deps (once, large download):

   ```bat
   tools\.venv\Scripts\pip install -r tools\forge\requirements-local.txt
   tools\.venv\Scripts\pip install --force-reinstall torch --index-url https://download.pytorch.org/whl/cu124
   ```

   (Skip the second line only if you have no NVIDIA GPU — generation will be very slow on CPU.)

2. Enable local images:

   ```bat
   copy tools\forge\config.local.json.example tools\forge\config.local.json
   ```

3. Start both servers:

   ```bat
   tools\start_forge_local.bat
   ```

   Or manually: `local_sd_server.py` on **8767**, then `server.py` on **8766**.

4. Keep `IMAGE_API_KEY` in `tools/forge/secrets.env` for director/classify (small usage vs hundreds of images).

5. Identity LoRA (local HTTP only): `pip install peft` is in `requirements-local.txt`. After you approve a body, Forge POSTs `/unload` to 8767, trains `identity.safetensors` in the job folder (~1–3 min), then the next clip reloads Turbo with that LoRA. Set `"identity_lora": false` in `config.local.json` to skip. Manual: `python tools/forge/identity_lora.py <job-folder>`.

6. **Move kit uses the director even when pictures are fal.** `IMAGE_API_KEY` + `"plan_with_ai": true` (default) reads the text box and writes a unique move for every button before any sprite is drawn. Images stay on fal/local. Set `"plan_with_ai": false` to keep the keyword fallback.

## Sharing the game with a friend

- The game talks to Forge at **`127.0.0.1:8766` only** — on **their** PC, not yours.
- They **cannot** use your GPU over the internet unless you expose ports (not recommended) or use VPN + you rebind the server (advanced).
- What travels with the build: **finished** `user://forge/fighters/` art. Generation is a **dev tool on each machine**.

## Resource panel

In Create Fighter, the **FORGE RESOURCES** panel (top-right) polls `/api/status` and shows CPU, RAM, GPU VRAM, active job stage, and whether images are local or cloud.
