"""Image generation: ComfyUI as Coral's image backend (apps/CoralImages).

Coral installs its own ComfyUI (`coral image setup`) and runs it on demand, on
127.0.0.1:comfy_port, only for this machine; it stops after image_idle_min minutes without work.

    COMFY_DIR            ~/.local/share/coral/comfyui: ComfyUI's code, its venv (.venv), its custom
                         nodes and its models (models/<folder>/…, ComfyUI's own layout)
    WORKFLOWS_DIR        ~/.local/share/coral/workflows: the person's workflows and edited copies of
                         Reef's (coral/data/workflows/), one JSON file each
    image_dir            where pictures are saved (~/Pictures/Coral): ComfyUI's output folder

A workflow file is Coral's own wrapper around ComfyUI's API format:

    {"id", "name", "about", "source": "reef" | "yours", "api": {<ComfyUI API prompt>},
     "params": {"prompt": [[node, input], …], "negative", "seed", "steps", "cfg", "width",
                "height", "count", "image"},  # where each simple setting lives in "api"
     "models": [{"file", "folder", "url"?, "size_gb"?}],   # what it loads, and where to get it
     "ui": {<the workflow as ComfyUI's editor saved it>}?,  # kept for imports, to convert again
     "edit"?: true,                             # it changes a picture, so it needs one ("image")
     "note"?: str}                              # why it can't run yet (needs converting, a node…)

`make()` runs one: the simple settings over the workflow's own values, a progress stream
(ComfyUI's websocket: steps and live previews), then the saved pictures.
"""
from __future__ import annotations

import asyncio
import base64
import copy
import hashlib
import json
import os
import random
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import uuid
from pathlib import Path

import httpx

from .config import DATA_DIR, Settings

COMFY_DIR = DATA_DIR / "comfyui"
WORKFLOWS_DIR = DATA_DIR / "workflows"
REEF_WORKFLOWS = Path(__file__).parent / "data" / "workflows"
COMFY_REPO = "https://github.com/Comfy-Org/ComfyUI"
COMFY_TAG = "v0.49.2"
CUSTOM_NODES = {
    "ComfyUI-GGUF": "https://github.com/city96/ComfyUI-GGUF",          # GGUF diffusion models
    "comfyui-ollama": "https://github.com/stavsap/comfyui-ollama",      # prompt writers (Coral answers them)
}
TORCH_INDEX = {"cuda": "https://download.pytorch.org/whl/cu130", "rocm": "https://download.pytorch.org/whl/rocm6.4",
               "cpu": "https://download.pytorch.org/whl/cpu"}
PARAMS = ("prompt", "negative", "seed", "steps", "cfg", "width", "height", "count", "image")
PICTURES = {".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp"}      # what a workflow can be given

# Which loader input names a file in which models folder.
LOADERS = {
    "UNETLoader": {"unet_name": "diffusion_models"}, "UnetLoaderGGUF": {"unet_name": "diffusion_models"},
    "CLIPLoader": {"clip_name": "text_encoders"}, "CLIPLoaderGGUF": {"clip_name": "text_encoders"},
    "DualCLIPLoader": {"clip_name1": "text_encoders", "clip_name2": "text_encoders"},
    "VAELoader": {"vae_name": "vae"}, "CheckpointLoaderSimple": {"ckpt_name": "checkpoints"},
    "LoraLoader": {"lora_name": "loras"}, "LoraLoaderModelOnly": {"lora_name": "loras"},
    "UpscaleModelLoader": {"model_name": "upscale_models"},
}
# Files Coral knows where to fetch (beyond what Reef's workflows list).
KNOWN_FILES = {
    "qwen_3_4b_fp8_mixed.safetensors": "https://huggingface.co/Comfy-Org/z_image_turbo/resolve/main/split_files/text_encoders/qwen_3_4b_fp8_mixed.safetensors",
    "qwen_3_4b.safetensors": "https://huggingface.co/Comfy-Org/z_image_turbo/resolve/main/split_files/text_encoders/qwen_3_4b.safetensors",
    "ae.safetensors": "https://huggingface.co/Comfy-Org/z_image_turbo/resolve/main/split_files/vae/ae.safetensors",
    "z_image_turbo_int8_convrot.safetensors": "https://huggingface.co/Comfy-Org/z_image_turbo/resolve/main/split_files/diffusion_models/z_image_turbo_int8_convrot.safetensors",
    "flux2-vae.safetensors": "https://huggingface.co/Comfy-Org/flux2-klein-4B/resolve/main/split_files/vae/flux2-vae.safetensors",
    "RealESRGAN_x4plus.pth": "https://github.com/xinntao/Real-ESRGAN/releases/download/v0.1.0/RealESRGAN_x4plus.pth",
}


# Ideogram 4's text encoder was trained on captions in this JSON shape (ComfyUI's magic prompt
# node writes them with a LoRA on the text encoder). Coral's chat model writes them instead.
IDEOGRAM_CAPTION = """You write captions for the Ideogram 4 image model. Expand the user's idea into one minified JSON
object, nothing else (no fences, no preamble), with exactly these keys in this order:
{"high_level_description":"<two or three sentences: the medium (photograph, illustration, 3D render, graphic
design), the subject and the mood>","compositional_deconstruction":{"background":"<the setting, atmosphere,
light, ground and sky>","elements":[{"type":"obj","desc":"<one subject with its look, place in the frame and
lighting>"},{"type":"text","text":"<exact characters>","desc":"<typeface, color, size and where it sits>"}]}}
One element per distinct subject or prop; any lettering is its own "text" element. Write English (text
elements keep the user's language). Be concrete about composition, palette, light and materials.
The picture is {ratio}."""


def caption_ratio(w: int, h: int) -> str:
    from math import gcd
    g = gcd(w, h) or 1
    return f"{w // g}:{h // g}"


def is_caption(text: str) -> bool:
    try:
        return isinstance(json.loads(text), dict)
    except (ValueError, TypeError):
        return False


def caption_from(raw: str, fallback: str) -> str:
    """The JSON caption in a model's answer (minified), or the idea wrapped in one."""
    start, end = raw.find("{"), raw.rfind("}")
    try:
        d = json.loads(raw[start:end + 1])
        d.pop("aspect_ratio", None)
        if isinstance(d.get("compositional_deconstruction"), dict):
            return json.dumps(d, ensure_ascii=False, separators=(",", ":"))
    except ValueError:
        pass
    return json.dumps({"high_level_description": fallback, "compositional_deconstruction": {"background": "", "elements": []}},
                      ensure_ascii=False, separators=(",", ":"))


class ImageError(Exception):
    pass


def image_dir(s: Settings) -> Path:
    return Path(os.path.expanduser(s.image_dir or "~/Pictures/Coral"))


def python() -> Path:
    return COMFY_DIR / ".venv" / "bin" / "python"


def installed() -> bool:
    return (COMFY_DIR / ".reef-ready").exists() and python().exists()


def models_dir() -> Path:
    return COMFY_DIR / "models"


# ── setup ───────────────────────────────────────────────────────────────────
def setup(backend: str, say=print) -> None:
    """Install ComfyUI (COMFY_TAG), its venv with torch for `backend` (cuda | rocm | cpu), its
    requirements and the custom nodes. Safe to run again: it picks up where it stopped."""
    def run(*cmd, cwd=None):
        say("$ " + " ".join(str(c) for c in cmd))
        p = subprocess.run([str(c) for c in cmd], cwd=cwd)
        if p.returncode != 0:
            raise ImageError(f"{Path(str(cmd[0])).name} failed ({p.returncode})")

    if not shutil.which("git"):
        raise ImageError("git isn't installed")
    COMFY_DIR.parent.mkdir(parents=True, exist_ok=True)
    if not (COMFY_DIR / "main.py").exists():
        say(f"● ComfyUI {COMFY_TAG}")
        if COMFY_DIR.exists() and any(COMFY_DIR.iterdir()):
            # Models may already be here (moved in): clone beside them, then move the code in.
            tmp = COMFY_DIR.parent / "comfyui.clone"
            shutil.rmtree(tmp, ignore_errors=True)
            run("git", "clone", "--depth", "1", "--branch", COMFY_TAG, COMFY_REPO, tmp)
            for p in tmp.iterdir():
                dest = COMFY_DIR / p.name
                if p.name == "models" and dest.exists():
                    for sub in p.iterdir():               # ComfyUI's empty model folders
                        if not (dest / sub.name).exists():
                            shutil.move(str(sub), dest / sub.name)
                    continue
                if not dest.exists():
                    shutil.move(str(p), dest)
            shutil.rmtree(tmp, ignore_errors=True)
        else:
            run("git", "clone", "--depth", "1", "--branch", COMFY_TAG, COMFY_REPO, COMFY_DIR)
    if not python().exists():
        say("● its Python")
        run(sys.executable if sys.version_info >= (3, 10) else "python3", "-m", "venv", COMFY_DIR / ".venv")
    pip = [python(), "-m", "pip", "install"]
    run(*pip, "--upgrade", "pip")
    say(f"● torch ({backend})")
    run(*pip, "torch", "torchvision", "torchaudio", "--index-url", TORCH_INDEX.get(backend, TORCH_INDEX["cpu"]))
    # Not --upgrade: that would swap the torch built for this card for PyPI's.
    say("● ComfyUI's requirements")
    run(*pip, "-r", COMFY_DIR / "requirements.txt")
    for name, url in CUSTOM_NODES.items():
        d = COMFY_DIR / "custom_nodes" / name
        if not d.exists():
            say(f"● {name}")
            run("git", "clone", "--depth", "1", url, d)
        if (d / "requirements.txt").exists():
            run(*pip, "-r", d / "requirements.txt")
    (COMFY_DIR / ".reef-ready").write_text(COMFY_TAG + "\n")
    say("● ready")


def torch_backend(gpu_vendor: str) -> str:
    return {"nvidia": "cuda", "amd": "rocm"}.get(gpu_vendor, "cpu")


# ── workflows ───────────────────────────────────────────────────────────────
def _read(p: Path) -> dict | None:
    try:
        d = json.loads(p.read_text())
        return d if isinstance(d, dict) and d.get("id") else None
    except (OSError, ValueError):
        return None


def workflows() -> list[dict]:
    """Reef's, with the person's edited copies over them, then the person's own."""
    out: dict[str, dict] = {}
    for d in (REEF_WORKFLOWS, WORKFLOWS_DIR):
        if d.exists():
            for p in sorted(d.glob("*.json")):
                if w := _read(p):
                    out[w["id"]] = w
    return sorted(out.values(), key=lambda w: (w.get("source") != "reef", w.get("order", 99), w["name"].lower()))


def workflow(wid: str) -> dict:
    for w in workflows():
        if w["id"] == wid or w["name"].lower() == str(wid).lower():
            return w
    raise ImageError(f"no workflow {wid!r}")


def runnable(w: dict) -> bool:
    return w.get("note", "") in ("", "converting") and not missing(w)


def default_workflow(s: Settings) -> dict:
    """The chosen default, or, while it can't run (its models aren't here), the first that can."""
    try:
        w = workflow(s.image_workflow)
        if runnable(w) and not w.get("edit"):
            return w
    except ImageError:
        w = None
    return next((x for x in workflows() if runnable(x) and not x.get("edit")), w) or workflow(s.image_workflow)


def edit_workflow() -> dict:
    """The one that changes a picture: the first that can run, or the first."""
    all_ = [w for w in workflows() if w.get("edit")]
    if not all_:
        raise ImageError("no workflow here changes pictures")
    return next((w for w in all_ if runnable(w)), all_[0])


def save_workflow(w: dict) -> dict:
    WORKFLOWS_DIR.mkdir(parents=True, exist_ok=True)
    w = {**w, "updated": time.time()}
    p = WORKFLOWS_DIR / f"{w['id']}.json"
    tmp = p.with_name(f".{p.name}.part")                # whole or not at all: imgshare.py reads them meanwhile
    tmp.write_text(json.dumps(w, indent=1))
    os.replace(tmp, p)
    return w


def delete_workflow(wid: str) -> bool:
    """The person's own goes; an edited Reef workflow goes back to Reef's."""
    p = WORKFLOWS_DIR / f"{wid}.json"
    if p.exists():
        p.unlink()
        return True
    return False


def slug(name: str) -> str:
    s = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")
    return s or "workflow"


def model_files(api: dict) -> list[dict]:
    """The files a workflow loads (by its loader nodes), with where they go."""
    out, seen = [], set()
    for node in api.values():
        for inp, folder in LOADERS.get(node.get("class_type", ""), {}).items():
            f = node.get("inputs", {}).get(inp)
            if isinstance(f, str) and (folder, f) not in seen:
                seen.add((folder, f))
                out.append({"file": f, "folder": folder, **({"url": KNOWN_FILES[f]} if f in KNOWN_FILES else {})})
    return out


def missing(w: dict) -> list[dict]:
    return [m for m in w.get("models", []) if not (models_dir() / m["folder"] / m["file"]).exists()]


def find_params(api: dict) -> dict:
    """Where the simple settings live in an API prompt: the sampler's seed, steps and cfg, the
    empty latent's size and count, and the prompts that reach the sampler's positive and
    negative (through a ConditioningZeroOut, a negative isn't one)."""
    p: dict[str, list] = {k: [] for k in PARAMS}

    def src(link):
        return link[0] if isinstance(link, list) and len(link) == 2 else None

    def text_node(nid, depth=0):
        n = api.get(str(nid))
        if not n or depth > 6:
            return None
        ct = n.get("class_type", "")
        if ct == "ConditioningZeroOut":
            return None
        if "text" in n.get("inputs", {}) and isinstance(n["inputs"]["text"], str) and "TextEncode" in ct:
            return str(nid)
        if ct.startswith("CLIPTextEncode") and isinstance(n["inputs"].get("text"), list):
            return text_node(src(n["inputs"]["text"]), depth + 1)
        if ct.startswith("Primitive") and "value" in n.get("inputs", {}) or isinstance(n.get("inputs", {}).get("prompt"), str):
            return str(nid)                               # a text of its own, or a node that writes one from a prompt
        for v in n.get("inputs", {}).values():
            if (s := src(v)) is not None and (t := text_node(s, depth + 1)):
                return t
        return None

    for nid, n in api.items():
        ct, ins = n.get("class_type", ""), n.get("inputs", {})
        for key, names in (("seed", ("seed", "noise_seed")), ("steps", ("steps",)), ("cfg", ("cfg",))):
            for name in names:
                if name in ins and not isinstance(ins[name], list):
                    p[key].append([nid, name])
        if "LatentImage" in ct or (ct.endswith("Scheduler") and "width" in ins):
            for name, key in (("width", "width"), ("height", "height"), ("batch_size", "count")):
                if name in ins and not isinstance(ins[name], list):
                    p[key].append([nid, name])
                elif (s := src(ins.get(name))) is not None and "value" in api.get(str(s), {}).get("inputs", {}) \
                        and not isinstance(api[str(s)]["inputs"]["value"], list) and [str(s), "value"] not in p[key]:
                    p[key].append([str(s), "value"])     # a number node feeding it
        if ct == "RepeatLatentBatch" and isinstance(ins.get("amount"), int):
            p["count"].append([nid, "amount"])
        sides = (("positive", "prompt"), ("negative", "negative"))
        if "Guider" in ct and "positive" not in ins:
            sides = (("conditioning", "prompt"),)       # BasicGuider: one conditioning
        for side, key in sides:
            if side in ins and (s := src(ins[side])) is not None and (t := text_node(s)):
                field = "value" if api[t]["class_type"].startswith("Primitive") else "text" if "text" in api[t]["inputs"] else "prompt"
                if [t, field] not in p[key]:
                    p[key].append([t, field])
    pics = [nid for nid, n in api.items() if n.get("class_type") == "LoadImage"]
    if len(pics) == 1:                                    # with more, which one isn't clear
        p["image"] = [[pics[0], "image"]]
    # A text that feeds both sides (an idea a prompt writer expands) is the prompt, not a negative.
    p["negative"] = [t for t in p["negative"] if t not in p["prompt"]]
    return {k: v for k, v in p.items() if v}


def values(w: dict) -> dict:
    """The simple settings as the workflow has them now."""
    out = {}
    for k, targets in w.get("params", {}).items():
        nid, name = targets[0]
        out[k] = w["api"].get(nid, {}).get("inputs", {}).get(name)
    return out


def apply(w: dict, settings: dict) -> dict:
    """A copy of the workflow's API prompt with `settings` (simple ones, or "node.input") set."""
    api = copy.deepcopy(w["api"])
    for k, v in settings.items():
        if v is None:
            continue
        targets = w.get("params", {}).get(k)
        if targets is None and "." in k:
            nid, name = k.split(".", 1)
            targets = [[nid, name]]
        for nid, name in targets or []:
            if nid in api:
                api[nid].setdefault("inputs", {})[name] = v
    return api


def change(w: dict, changes: dict) -> tuple[dict, list[tuple[str, object, object]]]:
    """The workflow with lasting changes, and what changed: [(what, before, after)]."""
    before = values(w)
    diff = []
    new = {**w, "api": apply(w, changes)}
    for k, v in changes.items():
        old = before.get(k) if k in w.get("params", {}) else _raw(w["api"], k)
        if old != v:
            diff.append((k, old, v))
    return new, diff


def _raw(api: dict, key: str):
    if "." not in key:
        return None
    nid, name = key.split(".", 1)
    return api.get(nid, {}).get("inputs", {}).get(name)


# ── converting what ComfyUI's editor saves ──────────────────────────────────
SKIP = {"Note", "MarkdownNote", "Reroute", "PrimitiveNode"}


def is_link(v) -> bool:
    return isinstance(v, list) and len(v) == 2 and isinstance(v[0], (str, int)) and isinstance(v[1], int)


def node_inputs(d: dict, value=lambda name: None, names=()):
    """A node's inputs by its definition, in the editor's order: (name, type, options, whether it
    has a widget, so a value of its own). A choice with inputs of its own ("resize_type" and
    "resize_type.multiple") has those of the one `value(name)` says; a list that grows ("images"
    and "images.image1") has the ones in `names`."""
    for group in ("required", "optional"):
        for name, spec in (d.get("input", {}).get(group) or {}).items():
            t = spec[0] if isinstance(spec, (list, tuple)) and spec else spec
            opts = spec[1] if isinstance(spec, (list, tuple)) and len(spec) > 1 and isinstance(spec[1], dict) else {}
            widget = isinstance(t, list) or t in ("INT", "FLOAT", "STRING", "BOOLEAN", "COMBO") or opts.get("multiline") is not None
            if t == "COMFY_AUTOGROW_V3":
                kind = next((s[0] for g in (opts.get("template", {}).get("input") or {}).values() for s in g.values()), "*")
                yield from ((x, kind, {}, False) for x in names if x.startswith(name + "."))
                continue
            if t == "COMFY_DYNAMICCOMBO_V3":
                yield name, [o["key"] for o in opts.get("options", [])], {}, True
                chosen = next((o for o in opts.get("options", []) if o["key"] == value(name)), {})
                yield from ((f"{name}.{n}", *more) for n, *more in node_inputs({"input": chosen.get("inputs", {})}))
                continue
            yield name, t, opts, widget and not opts.get("forceInput")


def has_control(name: str, t, opts: dict) -> bool:
    """Whether the editor keeps "randomize" (or fixed…) after this one's value."""
    return t == "INT" and bool(opts.get("control_after_generate") or name in ("seed", "noise_seed"))


def widget_slots(d: dict, wv: list) -> dict[str, int]:
    """Where each input's value is in the editor's widgets_values."""
    out, i = {}, 0
    for name, t, opts, widget in node_inputs(d, lambda n: wv[out[n]] if n in out else None):
        if not widget or i >= len(wv):
            continue
        out[name] = i
        i += 1
        if has_control(name, t, opts) and i < len(wv) and wv[i] in ("fixed", "increment", "decrement", "randomize"):
            i += 1
    return out


def convert(ui: dict, info: dict, rewrite=None) -> dict:
    """ComfyUI's editor format (nodes and links) to its API format, with /object_info's node
    definitions to name the widget values. Muted and bypassed nodes are left out (a bypassed
    one passes its input of the same type through). Subgraphs aren't supported: export the
    workflow with "Export (API)" instead. `rewrite(class, inputs)` may adjust a node."""
    if ui.get("definitions", {}).get("subgraphs"):
        raise ImageError("this workflow has subgraphs: in ComfyUI, use Workflow → Export (API) and import that")
    nodes = {n["id"]: n for n in ui.get("nodes", [])}
    links = {l[0]: l for l in ui.get("links", []) if isinstance(l, list)}   # id, from, slot, to, slot, type

    def origin(link_id, depth=0):
        """[node, slot] a link really comes from, through reroutes and bypassed nodes."""
        l = links.get(link_id)
        if not l or depth > 20:
            return None
        n = nodes.get(l[1])
        if not n:
            return None
        if n["type"] == "Reroute":
            inp = (n.get("inputs") or [{}])[0]
            return origin(inp.get("link"), depth + 1)
        if n.get("mode") == 4:                                # bypassed: same type through
            for inp in n.get("inputs", []):
                if l[5] in str(inp.get("type")).split(",") and inp.get("link") is not None:
                    return origin(inp["link"], depth + 1)
            return None
        if n["type"] == "PrimitiveNode":
            return ("value", (n.get("widgets_values") or [None])[0])
        return [str(l[1]), l[2]]

    api = {}
    for nid, n in nodes.items():
        if n["type"] in SKIP or n.get("mode") in (2, 4):
            continue
        d = info.get(n["type"])
        if not d:
            raise ImageError(f"ComfyUI doesn't know the node {n['type']} (a custom node that isn't installed?)")
        linked = {i["name"]: i.get("link") for i in n.get("inputs", []) if i.get("link") is not None}
        wv = n.get("widgets_values") or []                    # a list; some nodes save a dict
        at = {} if isinstance(wv, dict) else widget_slots(d, wv)
        inputs = {}
        own = wv.get if isinstance(wv, dict) else lambda name: wv[at[name]] if name in at else None
        for name, _, _, widget in node_inputs(d, own, list(linked)):
            value = own(name) if widget else None
            if name in linked:
                o = origin(linked[name])
                if isinstance(o, tuple):                      # a primitive's value
                    inputs[name] = o[1]
                elif o is not None:
                    inputs[name] = o
            elif value is not None:
                inputs[name] = value
        if rewrite:
            inputs = rewrite(n["type"], inputs)
        api[str(nid)] = {"class_type": n["type"], "inputs": inputs, "_meta": {"title": n.get("title") or n["type"]}}
    return api


def wrap(name: str, api: dict, source: str = "yours", ui: dict | None = None, about: str = "") -> dict:
    w = {"id": slug(name), "name": name, "about": about, "source": source, "api": api, "params": find_params(api),
         "models": model_files(api)}
    if ui is not None:
        w["ui"] = ui
    return w


def convert_pending(info: dict, rewrite=None) -> None:
    """Imported workflows, once ComfyUI can name their nodes."""
    for w in workflows():
        if w.get("note") != "converting" or "ui" not in w:
            continue
        try:
            save_workflow({**wrap(w["name"], convert(w["ui"], info, rewrite), "yours", w["ui"], w.get("about", "")), "id": w["id"]})
        except ImageError as e:
            save_workflow({**w, "note": str(e)})


# ── running ComfyUI ─────────────────────────────────────────────────────────
def comfy_command(s: Settings, port: int) -> list[str]:
    out, user = image_dir(s), COMFY_DIR / "user"
    for d in (out, user):
        d.mkdir(parents=True, exist_ok=True)
    return [str(python()), "main.py", "--listen", "127.0.0.1", "--port", str(port), "--output-directory", str(out),
            "--user-directory", str(user), "--disable-auto-launch", "--preview-method", "auto"]


class Comfy:
    """ComfyUI as a child of the daemon: started on demand, stopped when idle."""

    def __init__(self, s: Settings):
        self.s = s
        self.proc: asyncio.subprocess.Process | None = None
        self.state = "stopped"            # stopped | starting | ready | error
        self.error = ""
        self.log: list[str] = []
        self.last_used = 0.0
        self.busy = False
        self._lock = asyncio.Lock()
        self._idle: asyncio.Task | None = None
        self.info: dict | None = None     # /object_info, read once per start
        self.on_start = None              # a coroutine function, run once each time it has started here
        self._after: asyncio.Task | None = None

    @property
    def base(self) -> str:
        return f"http://127.0.0.1:{self.s.comfy_port}"

    async def _alive(self) -> bool:
        try:
            async with httpx.AsyncClient(timeout=2) as c:
                return (await c.get(self.base + "/system_stats")).status_code == 200
        except httpx.HTTPError:
            return False

    async def start(self) -> None:
        async with self._lock:
            if self.proc and self.proc.returncode is None and self.state == "ready":
                return
            if not installed():
                raise ImageError("ComfyUI isn't set up: Coral → Images → Set up, or `coral image setup`")
            if await self._alive():               # one already there (started by hand)
                self.state = "ready"
                return
            self.state, self.error = "starting", ""
            self.proc = await asyncio.create_subprocess_exec(
                *comfy_command(self.s, self.s.comfy_port), cwd=str(COMFY_DIR), stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT,
                start_new_session=True)
            asyncio.create_task(self._read_log(self.proc))
            for _ in range(240):
                if self.proc.returncode is not None:
                    break
                if await self._alive():
                    self.state = "ready"
                    self.info = None
                    self.touch()
                    if self.on_start:
                        self._after = asyncio.create_task(self.on_start())
                    return
                await asyncio.sleep(0.5)
            self.state = "error"
            self.error = "\n".join(self.log[-12:]) or "ComfyUI didn't start"
            raise ImageError(self.error)

    async def _read_log(self, proc) -> None:
        async for raw in proc.stdout:
            self.log = (self.log + [raw.decode(errors="replace").rstrip()])[-200:]
        if self.state == "ready":
            self.state = "stopped"

    async def stop(self) -> None:
        if self.proc and self.proc.returncode is None:
            self.proc.terminate()
            try:
                await asyncio.wait_for(self.proc.wait(), 10)
            except asyncio.TimeoutError:
                self.proc.kill()
        self.proc = None
        self.state = "stopped"

    def touch(self) -> None:
        self.last_used = time.time()
        if self._idle:
            self._idle.cancel()
        if self.s.image_idle_min > 0:
            self._idle = asyncio.create_task(self._idle_stop())

    async def _idle_stop(self) -> None:
        await asyncio.sleep(self.s.image_idle_min * 60)
        if not self.busy and self.proc is not None:
            await self.stop()

    async def free(self) -> None:
        """Let the GPU go (models and caches), so a language model fits."""
        if self.state == "ready" and not self.busy:
            try:
                async with httpx.AsyncClient(timeout=10) as c:
                    await c.post(self.base + "/free", json={"unload_models": True, "free_memory": True})
            except httpx.HTTPError:
                pass

    async def object_info(self) -> dict:
        await self.start()
        if self.info is None:
            async with httpx.AsyncClient(timeout=60) as c:
                r = await c.get(self.base + "/object_info")
                r.raise_for_status()
                self.info = r.json()
        return self.info

    async def give(self, path: str) -> str:
        """Hand ComfyUI a picture; what LoadImage calls it. Among its temporary files, by what's in
        it: they go when ComfyUI does, and the same picture is there once."""
        p = Path(path).expanduser()
        kind = PICTURES.get(p.suffix.lower())
        if not kind:
            raise ImageError(f"{p.name} isn't a picture ComfyUI reads ({', '.join(x[1:] for x in PICTURES)})")
        try:
            data = await asyncio.to_thread(p.read_bytes)
        except OSError as e:
            raise ImageError(f"couldn't read {p.name}: {e.strerror}")
        await self.start()
        name = hashlib.sha256(data).hexdigest()[:20] + p.suffix.lower()
        async with httpx.AsyncClient(timeout=60) as c:
            r = await c.post(self.base + "/upload/image", files={"image": (name, data, kind)},
                             data={"type": "temp", "subfolder": "coral", "overwrite": "true"})
        if r.status_code != 200:
            raise ImageError(f"ComfyUI didn't take {p.name} ({r.status_code})")
        return f"coral/{r.json()['name']} [temp]"

    async def run(self, api: dict, emit) -> list[str]:
        """Queue `api`, hand progress to `emit` ({kind: progress, step, total} and {kind:
        preview, path}), and return the saved pictures' paths."""
        await self.start()
        self.busy = True
        cid = uuid.uuid4().hex
        try:
            ws = await _WS.connect("127.0.0.1", self.s.comfy_port, f"/ws?clientId={cid}")
            try:
                async with httpx.AsyncClient(timeout=30) as c:
                    r = await c.post(self.base + "/prompt", json={"prompt": api, "client_id": cid})
                    if r.status_code != 200:
                        raise ImageError(_prompt_error(r))
                    pid = r.json()["prompt_id"]
                preview = Path(tempfile.gettempdir()) / f"coral-preview-{cid}.jpg"
                writing = False
                while True:
                    op, data = await asyncio.wait_for(ws.recv(), 1800)
                    if op == 2 and len(data) > 8:
                        kind = struct.unpack(">I", data[:4])[0]
                        if kind == 1:
                            preview.write_bytes(data[8:])
                            await emit({"kind": "preview", "path": str(preview)})
                        continue
                    if op != 1:
                        continue
                    msg = json.loads(data)
                    t, d = msg.get("type"), msg.get("data", {})
                    if d.get("prompt_id") not in (None, pid):
                        continue
                    if t == "progress" and "MagicPrompt" in api.get(str(d.get("node")), {}).get("class_type", ""):
                        if not writing:                   # its words, up to a most it won't reach: no steps to show
                            writing = True
                            await emit({"kind": "status", "text": "writing"})
                    elif t == "progress":
                        await emit({"kind": "progress", "step": d.get("value", 0), "total": d.get("max", 0)})
                    elif t == "execution_error":
                        raise ImageError(f"{d.get('node_type', '')}: {d.get('exception_message', 'failed')}".strip(": "))
                    elif t == "execution_interrupted":
                        raise ImageError("stopped")
                    elif t == "executing" and d.get("node") is None and d.get("prompt_id") == pid:
                        break
                    elif t == "execution_success" and d.get("prompt_id") == pid:
                        break
            finally:
                await ws.close()
            async with httpx.AsyncClient(timeout=30) as c:
                h = (await c.get(f"{self.base}/history/{pid}")).json().get(pid, {})
            out = image_dir(self.s)
            paths = []
            for node in h.get("outputs", {}).values():
                for im in node.get("images", []):
                    if im.get("type") == "output":
                        paths.append(str(out / im.get("subfolder", "") / im["filename"]))
            return paths
        finally:
            self.busy = False
            self.touch()

    async def interrupt(self) -> None:
        if self.state == "ready":
            try:
                async with httpx.AsyncClient(timeout=5) as c:
                    await c.post(self.base + "/interrupt")
            except httpx.HTTPError:
                pass


def _prompt_error(r) -> str:
    try:
        d = r.json()
    except ValueError:
        return f"ComfyUI refused it ({r.status_code})"
    e = d.get("error", {})
    parts = [e.get("message", "")]
    for nid, ne in (d.get("node_errors") or {}).items():
        for x in ne.get("errors", [])[:2]:
            parts.append(f"{ne.get('class_type', nid)}: {x.get('details') or x.get('message')}")
    return " · ".join(p for p in parts if p) or "ComfyUI refused it"


def seed() -> int:
    return random.randint(0, 2**50)


def settings_for(w: dict, want: dict) -> dict:
    """What a run sets: the person's choices; a missing seed is random (unless they gave one)."""
    out = {k: v for k, v in want.items() if k in PARAMS or "." in k}
    if out.get("seed") in (None, "", -1) and "seed" in w.get("params", {}):
        out["seed"] = seed()
    for k in ("width", "height"):
        if isinstance(out.get(k), int):
            out[k] = max(256, out[k] // 16 * 16)       # every model here likes multiples of 16
    return out


# ── downloads (models a workflow needs) ─────────────────────────────────────
class Downloads:
    def __init__(self):
        self.jobs: dict[str, dict] = {}       # file → {file, folder, url, done, total, state, error}
        self._task: asyncio.Task | None = None
        self._queue: list[str] = []

    def add(self, m: dict) -> dict:
        key = f"{m['folder']}/{m['file']}"
        j = self.jobs.get(key)
        if j and j["state"] in ("queued", "running"):
            return j
        if not m.get("url"):
            raise ImageError(f"Coral doesn't know where to get {m['file']}: put it in {models_dir() / m['folder']}")
        j = {"file": m["file"], "folder": m["folder"], "url": m["url"], "done": 0,
             "total": int((m.get("size_gb") or 0) * 1e9), "speed": 0.0, "state": "queued", "error": ""}
        self.jobs[key] = j
        self._queue.append(key)
        if not self._task or self._task.done():
            self._task = asyncio.create_task(self._work())
        return j

    def cancel(self, key: str) -> None:
        j = self.jobs.get(key)
        if j and j["state"] in ("queued", "running"):
            j["state"] = "cancelled"

    async def _work(self) -> None:
        while self._queue:
            key = self._queue.pop(0)
            j = self.jobs[key]
            if j["state"] != "queued":
                continue
            j["state"] = "running"
            try:
                await self._fetch(j)
                if j["state"] == "running":
                    j["state"] = "done"
            except Exception as e:
                j["state"], j["error"] = "error", f"{type(e).__name__}: {e}"[:300]

    async def _fetch(self, j: dict) -> None:
        dest = models_dir() / j["folder"] / j["file"]
        dest.parent.mkdir(parents=True, exist_ok=True)
        part = dest.with_name(dest.name + ".part")
        have = part.stat().st_size if part.exists() else 0
        hdr = {"Range": f"bytes={have}-"} if have else {}
        tok = os.environ.get("HF_TOKEN")
        if tok and "huggingface.co" in j["url"]:
            hdr["Authorization"] = f"Bearer {tok}"
        t0, got = time.monotonic(), 0
        async with httpx.AsyncClient(timeout=httpx.Timeout(30, read=120), follow_redirects=True) as c:
            async with c.stream("GET", j["url"], headers=hdr) as r:
                if r.status_code == 200:
                    have = 0
                elif r.status_code != 206:
                    r.raise_for_status()
                size = int(r.headers.get("content-length") or 0)
                j["total"] = have + size if size else j["total"]
                with open(part, "ab" if have else "wb") as fh:
                    async for chunk in r.aiter_bytes(1 << 20):
                        if j["state"] == "cancelled":
                            return
                        fh.write(chunk)
                        got += len(chunk)
                        j["done"] = have + got
                        j["speed"] = got / max(time.monotonic() - t0, 1e-3)
        part.rename(dest)


# ── a tiny websocket client (ComfyUI's progress; no extra dependency) ────────
class _WS:
    def __init__(self, reader, writer):
        self.r, self.w = reader, writer

    @classmethod
    async def connect(cls, host: str, port: int, path: str) -> "_WS":
        reader, writer = await asyncio.open_connection(host, port, limit=1 << 24)
        key = base64.b64encode(os.urandom(16)).decode()
        writer.write((f"GET {path} HTTP/1.1\r\nHost: {host}:{port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                      f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n").encode())
        await writer.drain()
        status = await reader.readline()
        if b" 101 " not in status:
            raise ImageError(f"ComfyUI's websocket said {status.decode(errors='replace').strip()}")
        while (await reader.readline()) not in (b"\r\n", b""):
            pass
        return cls(reader, writer)

    async def recv(self) -> tuple[int, bytes]:
        """One whole message: (opcode, payload); 1 text, 2 binary. Pings are answered."""
        buf, op0 = b"", None
        while True:
            h = await self.r.readexactly(2)
            fin, op, n = h[0] & 0x80, h[0] & 0x0F, h[1] & 0x7F
            if n == 126:
                n = struct.unpack(">H", await self.r.readexactly(2))[0]
            elif n == 127:
                n = struct.unpack(">Q", await self.r.readexactly(8))[0]
            mask = await self.r.readexactly(4) if h[1] & 0x80 else None
            data = await self.r.readexactly(n)
            if mask:
                data = bytes(b ^ mask[i % 4] for i, b in enumerate(data))
            if op == 9:                                   # ping
                await self._send(10, data)
                continue
            if op == 8:
                raise ImageError("ComfyUI closed the connection")
            if op in (1, 2):
                op0, buf = op, data
            elif op == 0:
                buf += data
            if fin and op0 is not None:
                return op0, buf

    async def _send(self, op: int, data: bytes) -> None:
        mask = os.urandom(4)
        n = len(data)
        head = bytes([0x80 | op]) + (bytes([0x80 | n]) if n < 126 else bytes([0x80 | 126]) + struct.pack(">H", n))
        self.w.write(head + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(data)))
        await self.w.drain()

    async def close(self) -> None:
        try:
            await self._send(8, b"")
            self.w.close()
        except Exception:
            pass
