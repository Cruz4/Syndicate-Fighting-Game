"""Tiny per-fighter LoRA from the approved identity + crouch/air anchors.

Fits a 12 GB card only if the SD server unloads first. Rank 4, 512 px, ~80 steps.
If training fails (VRAM, missing peft), the job continues without a LoRA.
"""
from __future__ import annotations

import json
import urllib.error
import urllib.request
from pathlib import Path

from PIL import Image

TRIGGER = "synid"
SIZE = 512
RANK = 4
STEPS = 80


def collect_samples(folder: Path) -> list[Image.Image]:
    names = (
        "identity.png",
        "crouch_anchor.png",
        "air_anchor.png",
    )
    out: list[Image.Image] = []
    for name in names:
        p = folder / name
        if p.is_file():
            out.append(Image.open(p).convert("RGB"))
    idle = folder / "idle"
    if idle.is_dir():
        for p in sorted(idle.glob("*.png"))[:3]:
            out.append(Image.open(p).convert("RGB"))
    if len(out) == 1:
        im = out[0]
        out.append(im.transpose(Image.FLIP_LEFT_RIGHT))
        out.append(im)
    return out


def unload_sd(url: str = "http://127.0.0.1:8767/unload") -> bool:
    try:
        req = urllib.request.Request(url, data=b"{}", method="POST")
        req.add_header("Content-Type", "application/json")
        with urllib.request.urlopen(req, timeout=20) as res:
            return res.status == 200
    except (urllib.error.URLError, TimeoutError, OSError):
        return False


def train_job(folder: Path, steps: int = STEPS) -> Path | None:
    folder = Path(folder)
    images = collect_samples(folder)
    if len(images) < 2:
        return None
    dest = folder / "identity.safetensors"
    unload_sd()
    try:
        _fit(images, dest, steps=steps)
    except Exception as exc:  # noqa: BLE001
        print("identity LoRA skipped: %s" % exc, flush=True)
        return None
    return dest if dest.is_file() and dest.stat().st_size > 1000 else None


def _fit(images: list[Image.Image], dest: Path, steps: int) -> None:
    import torch
    from diffusers import AutoPipelineForText2Image
    from peft import LoraConfig

    device = "cuda" if torch.cuda.is_available() else "cpu"
    dtype = torch.float16 if device == "cuda" else torch.float32
    kw = {"torch_dtype": dtype}
    if device == "cuda":
        kw["variant"] = "fp16"
    pipe = AutoPipelineForText2Image.from_pretrained("stabilityai/sdxl-turbo", **kw)
    pipe.to(device)
    unet = pipe.unet
    unet.requires_grad_(False)
    try:
        unet.enable_gradient_checkpointing()
    except Exception:
        pass
    unet.add_adapter(
        LoraConfig(
            r=RANK,
            lora_alpha=RANK,
            init_lora_weights=True,
            target_modules=["to_k", "to_q", "to_v", "to_out.0"],
        )
    )
    params = [p for p in unet.parameters() if p.requires_grad]
    if not params:
        raise RuntimeError("LoRA adapter attached no trainable weights")
    opt = torch.optim.AdamW(params, lr=1.2e-4)
    prompt = (
        "%s fighting-game character, side view facing right, "
        "crisp cel shading, one body, solid magenta background" % TRIGGER
    )
    with torch.no_grad():
        try:
            enc = pipe.encode_prompt(
                prompt=prompt,
                device=device,
                num_images_per_prompt=1,
                do_classifier_free_guidance=False,
            )
        except TypeError:
            enc = pipe.encode_prompt(prompt, prompt, device, 1, False, negative_prompt="")
        if not isinstance(enc, tuple) or len(enc) < 3:
            raise RuntimeError("encode_prompt shape unexpected")
        prompt_embeds = enc[0]
        pooled = enc[2]
    sched = pipe.scheduler
    vae = pipe.vae
    vae.to(device)
    time_ids = torch.tensor([[SIZE, SIZE, 0, 0, SIZE, SIZE]], device=device, dtype=dtype)
    added = {"text_embeds": pooled.to(dtype=dtype), "time_ids": time_ids}

    for i in range(max(20, int(steps))):
        im = images[i % len(images)].resize((SIZE, SIZE), Image.Resampling.LANCZOS)
        pixel = _to_tensor(im, device, dtype)
        with torch.no_grad():
            latents = vae.encode(pixel).latent_dist.sample() * float(vae.config.scaling_factor)
        noise = torch.randn_like(latents)
        t = torch.randint(0, int(sched.config.num_train_timesteps), (1,), device=device)
        noisy = sched.add_noise(latents, noise, t)
        pred = unet(noisy, t, encoder_hidden_states=prompt_embeds, added_cond_kwargs=added).sample
        loss = torch.nn.functional.mse_loss(pred.float(), noise.float())
        opt.zero_grad(set_to_none=True)
        loss.backward()
        opt.step()
        if (i + 1) % 20 == 0:
            print("identity LoRA step %d/%d loss=%.4f" % (i + 1, steps, float(loss)), flush=True)

    dest.parent.mkdir(parents=True, exist_ok=True)
    unet.save_attn_procs(str(dest.parent), weight_name=dest.name)
    meta = dest.with_suffix(".json")
    meta.write_text(json.dumps({"trigger": TRIGGER, "rank": RANK, "steps": steps}), encoding="utf-8")
    del pipe
    if device == "cuda":
        torch.cuda.empty_cache()


def _to_tensor(im: Image.Image, device, dtype):
    import torch
    import numpy as np

    arr = np.asarray(im, dtype=np.float32) / 255.0
    arr = arr * 2.0 - 1.0
    t = torch.from_numpy(arr).permute(2, 0, 1).unsqueeze(0)
    return t.to(device=device, dtype=dtype)


if __name__ == "__main__":
    import sys

    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(".")
    out = train_job(folder)
    print(out or "no lora")
