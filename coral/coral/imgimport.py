"""Moving another ComfyUI's models and workflows into Coral's (`coral image import <folder>`).

Models move (a rename on the same disk; a copy then delete across disks) into Coral's ComfyUI
models folder, by ComfyUI's own subfolders; a file already there with the same name and size
is left where it was. Workflows (user/default/workflows/*.json, as ComfyUI's editor saved
them) move into WORKFLOWS_DIR/originals/, and each gets a Coral workflow that's converted to
ComfyUI's API format the first time ComfyUI runs (images.convert_pending). Nothing else in
that folder changes: its own ComfyUI, venv and outputs stay.
"""
from __future__ import annotations

import json
import shutil
from pathlib import Path

from . import images

MODEL_EXT = (".safetensors", ".gguf", ".ckpt", ".pt", ".pth", ".bin", ".sft", ".onnx")


def import_comfy(src: Path):
    models = src / "models"
    flows = src / "user" / "default" / "workflows"
    if not models.is_dir() and not flows.is_dir():
        raise images.ImageError(f"{src} doesn't look like ComfyUI (no models/ or user/default/workflows/)")
    dest = images.models_dir()
    if models.is_dir():
        for f in sorted(models.rglob("*")):
            if not f.is_file() or f.suffix.lower() not in MODEL_EXT:
                continue
            to = dest / f.relative_to(models)
            if to.exists() and to.stat().st_size == f.stat().st_size:
                yield f"= {f.relative_to(models)} (already there)"
                continue
            to.parent.mkdir(parents=True, exist_ok=True)
            shutil.move(str(f), to)
            yield f"→ {f.relative_to(models)}  ({f.stat().st_size / 1e9 if f.exists() else to.stat().st_size / 1e9:.1f} GB)"
    if flows.is_dir():
        keep = images.WORKFLOWS_DIR / "originals"
        keep.mkdir(parents=True, exist_ok=True)
        for f in sorted(flows.glob("*.json")):
            try:
                ui = json.loads(f.read_text())
            except ValueError:
                yield f"! {f.name}: not JSON, left where it is"
                continue
            name = f.stem
            w = {"id": images.slug(name), "name": name, "about": "", "source": "yours", "api": {}, "params": {},
                 "models": [], "note": "converting"}
            if "nodes" in ui:
                w["ui"] = ui
            else:                                   # already in API format
                w = images.wrap(name, ui)
            images.save_workflow(w)
            shutil.move(str(f), keep / f.name)
            yield f"→ workflow {name}"
