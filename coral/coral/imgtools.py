"""Image tools for the agent (sessions with images on): Coral makes pictures with ComfyUI.

    make_image       a picture from a prompt, with the default workflow or a named one, and
                     optional size, steps, seed, count; with `image`, that picture changed as the
                     prompt says (into a new file); no asking (it's what was asked for)
    image_workflows  the workflows: what each is for, its settings and whether it can run
    change_workflow  lasting changes to a workflow's settings (or "node.input" for any other
                     value), asking first with the change shown
    use_workflow     make a workflow the default, asking first

The person's answer of "always" covers one tool for the session, as with any tool.
"""
from __future__ import annotations

import json
from pathlib import Path

from . import images

S, I = {"type": "string"}, {"type": "integer"}


def _fn(name, desc, props, required=()):
    return {"type": "function", "function": {"name": name, "description": desc, "parameters": {
        "type": "object", "properties": props, "required": list(required)}}}


SCHEMAS = [
    _fn("make_image", "Make a picture with ComfyUI. Write a detailed, visual prompt in English (subject, setting, "
        "light, style, composition). Size in pixels (multiples of 16; 1024x1024 square, 1920x1088 wallpaper, 832x1216 "
        "portrait). Leave workflow out for the default one. To change a picture there is, give its path as image and say "
        "in prompt only what to change and what must stay (it keeps its size, and the file stays as it is).",
        {"prompt": S, "image": S, "negative": S, "workflow": S, "width": I, "height": I, "steps": I, "seed": I,
         "count": {"type": "integer", "minimum": 1, "maximum": 4}}, ["prompt"]),
    _fn("image_workflows", "List the image workflows: what each is good at, its current settings, and whether it can run.", {}),
    _fn("change_workflow", "Change a workflow's settings for good (the person approves). changes: {setting: value} with "
        "settings prompt, negative, seed, steps, cfg, width, height, count, or \"<node id>.<input>\" for any other "
        "value in its ComfyUI graph (see image_workflows with detail).",
        {"workflow": S, "changes": {"type": "object"}}, ["workflow", "changes"]),
    _fn("use_workflow", "Make a workflow the default for new pictures (the person approves).", {"workflow": S}, ["workflow"]),
]
NAMES = {s["function"]["name"] for s in SCHEMAS}
ASKS = {"change_workflow", "use_workflow"}

PROMPT = """
# Making images
You can make pictures (make_image) with ComfyUI on this computer. When the user asks for an image, a
wallpaper or an illustration, make it rather than describing it: write a rich visual prompt. The picture
is shown to the user; don't paste its path unless asked. To change a picture (one you made, or one the
user gave), call make_image with its path as image. Use image_workflows to pick a workflow for the
job, and change_workflow or use_workflow when the user asks for different settings that should last."""


class ImageTools:
    def __init__(self, side):
        self.side = side          # imgserve.ImageSide
        self.emit = None          # the turn's emit, for progress
        self.path = Path          # a path as the session means it (from its folder)

    def preview(self, name: str, a: dict) -> str:
        if name == "use_workflow":
            return f"Use {a.get('workflow', '')} for new pictures"
        if name == "change_workflow":
            try:
                w = images.workflow(str(a.get("workflow", "")))
                _, diff = images.change(w, a.get("changes") or {})
                rows = [f"- {k}: {_short(old)}\n+ {k}: {_short(new)}" for k, old, new in diff]
                return "\n".join(rows) or "(nothing changes)"
            except images.ImageError as e:
                return f"Change {a.get('workflow', '')}: {e}"
        return f"{name} {json.dumps(a)[:200]}"

    async def run(self, name: str, a: dict):
        try:
            return await getattr(self, "t_" + name)(**a)
        except TypeError as e:
            return f"ERROR: bad arguments: {e}"
        except images.ImageError as e:
            return f"ERROR: {e}"

    async def t_make_image(self, prompt, negative=None, workflow=None, width=None, height=None, steps=None, seed=None, count=None, image=None):
        w = images.workflow(workflow) if workflow else images.edit_workflow() if image else images.default_workflow(self.side.d.s)

        async def emit(ev):
            if self.emit:
                await self.emit({"kind": "image_progress", "text": "make_image", "data": ev})
        req = {"workflow": w["id"], "prompt": prompt, "negative": negative, "width": width, "height": height,
               "steps": steps, "seed": seed, "count": count,
               "image": str(self.path(image)) if image else None}
        paths = await self.side.make({k: v for k, v in req.items() if v is not None}, emit)
        if not paths:
            return "ERROR: ComfyUI finished without saving a picture"
        return {"text": f"Made {len(paths)} picture(s) with {w['name']}: " + ", ".join(paths), "images": paths}

    async def t_image_workflows(self, detail: bool = False):
        rows = []
        for w in images.workflows():
            miss = images.missing(w)
            state = "can't run: " + w["note"] if w.get("note") and w["note"] != "converting" else \
                ("needs downloads: " + ", ".join(m["file"] for m in miss)) if miss else "ready"
            default = " (default)" if w["id"] == self.side._default_id() else ""
            rows.append(f"- {w['id']}{default}: {w['name']} — {w.get('about', '')} [{state}]{' changes a picture (image)' if w.get('edit') else ''} settings "
                        + json.dumps({k: _short(v) for k, v in images.values(w).items()}))
        return "\n".join(rows) or "No workflows."

    async def t_change_workflow(self, workflow, changes):
        w = images.workflow(workflow)
        new, diff = images.change(w, changes or {})
        if not diff:
            return "Nothing changed."
        images.save_workflow(new)
        return f"Changed {w['name']}: " + "; ".join(f"{k} {_short(o)} → {_short(n)}" for k, o, n in diff)

    async def t_use_workflow(self, workflow):
        w = images.workflow(workflow)
        self.side.d.s.image_workflow = w["id"]
        self.side.d.s.save()
        return f"{w['name']} is now the default."


def _short(v) -> str:
    s = json.dumps(v) if not isinstance(v, str) else v
    return s if len(s) <= 80 else s[:77] + "…"
