"""One set of workflows for Coral and ComfyUI's own editor (Settings → Coral → Images, image_share).

ComfyUI's editor keeps its workflows in user/default/workflows/ in its own format; Coral keeps
its in WORKFLOWS_DIR in the API format. `share()` brings the two together, both ways:

    new or changed in the editor   → converted (images.convert) into Coral's
    new or changed in Coral        → written for the editor: its own graph with the new values, or
                                     one laid out from the API format (to_ui). Reef's go in Reef/
    deleted or renamed in one      → the same in the other (Reef's own come back, as Reef made them)

Changed in both since the last time: the editor's wins, since a graph is more work than a number.
SHARED says which file is which workflow and how both were then. It lives in ComfyUI's folder, so
when that folder goes nothing counts as deleted. Naming a node's values needs ComfyUI's node
definitions (/object_info), so sharing happens while ComfyUI runs: `watch()`, from the daemon for
the one it starts and from `coral image run` for its own.
"""
from __future__ import annotations

import asyncio
import copy
import fcntl
import hashlib
import json
import os
import re
from pathlib import Path

from . import images

USER_DIR = images.COMFY_DIR / "user"
FLOWS_DIR = USER_DIR / "default" / "workflows"
SHARED = USER_DIR / "default" / "coral-shared.json"


def ollama_to_coral(port: int):
    """Ollama's prompt nodes ask Coral instead (its Ollama-compatible API, imgserve.py)."""
    def rewrite(ct: str, inputs: dict) -> dict:
        if ct.startswith("OllamaConnectivity"):
            return {**inputs, "url": f"http://127.0.0.1:{port}", "model": "default"}
        return inputs
    return rewrite


# ── the API format as a graph for the editor ────────────────────────────────
def to_ui(api: dict, info: dict) -> dict:
    """images.convert the other way: nodes with their widgets' values, links, and a place for each
    (a column per step from the loaders to the picture)."""
    def nid(s):
        return int(s) if str(s).isdigit() else s

    depth: dict[str, int] = {}

    def column(k: str, seen=()) -> int:
        if k not in depth:
            ups = [str(v[0]) for v in api[k].get("inputs", {}).values() if images.is_link(v) and str(v[0]) in api and str(v[0]) not in seen]
            depth[k] = max((column(u, (*seen, k)) + 1 for u in ups), default=0)
        return depth[k]

    nodes, links, below = {}, [], {}
    for k in sorted(api, key=column):
        ct, vals = api[k].get("class_type", ""), api[k].get("inputs", {})
        d = info.get(ct)
        if not d:
            raise images.ImageError(f"ComfyUI doesn't know the node {ct}")
        ins, wv, tall = [], [], 0
        for name, t, opts, widget in images.node_inputs(d, vals.get, list(vals)):
            v = vals.get(name)
            slot = {"name": name, "type": "COMBO" if isinstance(t, list) else t, "link": None}
            if widget:
                slot["widget"] = {"name": name}
                first = (t if isinstance(t, list) else opts.get("options")) or [None]
                blank = {"INT": 0, "FLOAT": 0.0, "BOOLEAN": False, "STRING": ""}.get(t, first[0]) if isinstance(t, str) else first[0]
                wv.append(opts.get("default", blank) if v is None or images.is_link(v) else v)
                if images.has_control(name, t, opts):
                    wv.append("randomize")
                tall += 120 if opts.get("multiline") else 30
            if images.is_link(v) and str(v[0]) in api:
                slot["link"] = len(links) + 1
                links.append([slot["link"], nid(v[0]), v[1], nid(k), len(ins), slot["type"]])
            ins.append(slot)
        outs = [{"name": n, "type": t if isinstance(t, str) else "COMBO", "links": []}
                for n, t in zip(d.get("output_name") or d.get("output", []), d.get("output", []))]
        size = [320, 60 + 22 * max(len(ins), len(outs)) + tall]
        x, y = column(k), below.get(column(k), 0)
        below[x] = y + size[1] + 60
        nodes[k] = {"id": nid(k), "type": ct, "pos": [x * 400, y], "size": size, "flags": {}, "order": len(nodes), "mode": 0,
                    "inputs": ins, "outputs": outs, "properties": {"Node name for S&R": ct}, "widgets_values": wv}
        title = (api[k].get("_meta") or {}).get("title")
        if title and title != ct:
            nodes[k]["title"] = title
    for l in links:
        outs = nodes[str(l[1])]["outputs"]
        if l[2] < len(outs):
            outs[l[2]]["links"].append(l[0])
    return {"last_node_id": max((n["id"] for n in nodes.values() if isinstance(n["id"], int)), default=0),
            "last_link_id": len(links), "nodes": list(nodes.values()), "links": links, "groups": [], "config": {}, "extra": {}, "version": 0.4}


def with_values(ui: dict, api: dict, info: dict) -> dict:
    """The editor's graph with the values `api` has now (Coral changes values, never the graph)."""
    ui = copy.deepcopy(ui)
    was = images.convert(ui, info)
    nodes = {str(n["id"]): n for n in ui["nodes"]}
    links = {l[0]: l for l in ui.get("links", []) if isinstance(l, list)}
    for k, node in api.items():
        n = nodes.get(k)
        for name, v in node.get("inputs", {}).items():
            if n is None or images.is_link(v) or was.get(k, {}).get("inputs", {}).get(name) == v:
                continue
            link = next((links.get(i.get("link")) for i in n.get("inputs", []) if i["name"] == name), None)
            src = nodes.get(str(link[1])) if link else None
            if src and src["type"] == "PrimitiveNode":       # the value comes from there
                src["widgets_values"] = [v, *(src.get("widgets_values") or [])[1:]]
                continue
            wv = n.get("widgets_values")
            if isinstance(wv, dict):
                wv[name] = v
            elif (at := images.widget_slots(info[n["type"]], wv or []).get(name)) is not None:
                wv[at] = v
    return ui


# ── sharing ─────────────────────────────────────────────────────────────────
def _sum(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _api_sum(w: dict) -> str:
    return _sum(json.dumps(w.get("api", {}), sort_keys=True).encode())


def _write(p: Path, data: bytes) -> None:
    p.parent.mkdir(parents=True, exist_ok=True)
    tmp = p.with_name(f".{p.name}.part")
    tmp.write_bytes(data)
    os.replace(tmp, p)


def _from_editor(data: dict, name: str, old: dict | None, info: dict, rewrite) -> dict:
    """Coral's workflow for a file of the editor's; `old` keeps what only Coral knows about it."""
    mark = (data.get("extra") or {}).get("coral") or {}
    try:
        w = images.wrap(name, images.convert(data, info, rewrite), "yours", data, str(mark.get("about") or ""))
    except images.ImageError as e:
        w = {**images.wrap(name, {}, "yours", data), "note": str(e)}
    except Exception as e:                                    # one odd file doesn't stop the others
        w = {**images.wrap(name, {}, "yours", data), "note": f"couldn't read it ({type(e).__name__}: {e})"}
    w |= {k: mark[k] for k in ("magic", "edit") if mark.get(k)}
    if old:
        for k in ("id", "name", "about", "source", "order", "magic", "edit"):
            if k in old:
                w[k] = old[k]
        for k, targets in old.get("params", {}).items():      # where they were, if that's still there
            if kept := [t for t in targets if t[1] in w["api"].get(t[0], {}).get("inputs", {})]:
                w["params"][k] = kept
        known = {(m["folder"], m["file"]): m for m in old.get("models", [])}
        w["models"] = [known.get((m["folder"], m["file"]), m) for m in w["models"]]
    return w


def _for_editor(w: dict, info: dict) -> bytes:
    ui = w.get("ui")
    if not ui:
        ui = to_ui(w["api"], info)
    elif w.get("api"):
        ui = with_values(ui, w["api"], info)
    mark = {"id": w["id"], **{k: w[k] for k in ("magic", "edit", "about") if w.get(k)}}
    return json.dumps({**ui, "extra": {**(ui.get("extra") or {}), "coral": mark}}, indent=1).encode()


def _place(w: dict, taken=()) -> str:
    """A free file name for it, relative to FLOWS_DIR."""
    stem = re.sub(r'[\\/:*?"<>|\x00-\x1f]+', "-", w["name"]).strip(" .") or w["id"]
    base, n = ("Reef/" if w.get("source") == "reef" else "") + stem, 1
    rel = f"{base}.json"
    while rel in taken or (FLOWS_DIR / rel).exists():
        n += 1
        rel = f"{base} {n}.json"
    return rel


def share(info: dict, port: int) -> list[str]:
    """Bring both sides together; says what changed, a line each."""
    images.WORKFLOWS_DIR.mkdir(parents=True, exist_ok=True)
    with open(images.WORKFLOWS_DIR / ".lock", "w") as lock:   # the daemon and `coral image run` may both
        fcntl.flock(lock, fcntl.LOCK_EX)
        return _share(info, ollama_to_coral(port))


def _share(info: dict, rewrite) -> list[str]:
    out: list[str] = []
    rec: dict[str, dict] = {}
    if FLOWS_DIR.is_dir():                                    # gone: nothing there was deleted, start over
        try:
            rec = json.loads(SHARED.read_text())
        except (OSError, ValueError):
            pass
    before = json.dumps(rec, sort_keys=True)
    FLOWS_DIR.mkdir(parents=True, exist_ok=True)
    images.convert_pending(info, rewrite)
    flows = {w["id"]: w for w in images.workflows()}
    files = {}
    for p in sorted(FLOWS_DIR.rglob("*.json")):
        rel = p.relative_to(FLOWS_DIR)
        if p.is_file() and not any(x.startswith(".") for x in rel.parts):
            files[rel.as_posix()] = p.read_bytes()
    owner = {r["file"]: wid for wid, r in rec.items()}

    # What the editor has that's new or different.
    for rel, raw in files.items():
        wid, name = owner.get(rel), Path(rel).stem
        if wid and rec[wid]["sum"] == _sum(raw) and wid in flows:
            continue
        if not wid:                                           # renamed there?
            wid = next((i for i, r in rec.items() if r["file"] not in files and r["sum"] == _sum(raw) and i in flows), None)
            if wid:
                rec[wid]["file"] = rel
                if flows[wid].get("source") != "reef":
                    flows[wid] = images.save_workflow({**flows[wid], "name": name})
                    rec[wid]["name"] = name
                out.append(f"→ Coral: {name} (renamed)")
                continue
        elif wid not in flows and rec[wid]["sum"] == _sum(raw):
            continue                                          # deleted in Coral, below
        try:
            data = json.loads(raw)
        except ValueError:
            continue
        if not isinstance(data, dict):
            continue
        if isinstance(data.get("nodes"), list):
            if not wid:                                       # one of Coral's whose record is gone?
                mark = ((data.get("extra") or {}).get("coral") or {}).get("id")
                wid = next((i for i, w in flows.items() if i not in rec and (i == mark or (w.get("source") != "reef" and w["name"] == name))), None)
            w = _from_editor(data, name, flows.get(wid), info, rewrite)
        elif data and all(isinstance(n, dict) and "class_type" in n for n in data.values()):
            w = images.wrap(name, data)                       # an API export, kept there
        else:
            continue
        if wid not in flows:
            rec.pop(wid, None)
            base, n = w["id"], 2
            while w["id"] in flows or w["id"] in rec:
                w["id"], n = f"{base}-{n}", n + 1
        flows[w["id"]] = images.save_workflow(w)
        rec[w["id"]] = {"file": rel, "sum": _sum(raw), "api": _api_sum(w), "name": w["name"]}
        out.append(f"→ Coral: {w['name']}" + (f" ({w['note']})" if w.get("note") else ""))

    # What's gone from one side.
    for wid, r in list(rec.items()):
        if wid not in flows:
            if not (images.WORKFLOWS_DIR / f"{wid}.json").exists():       # (there but unreadable: leave it)
                (FLOWS_DIR / r["file"]).unlink(missing_ok=True)
                del rec[wid]
                out.append(f"→ ComfyUI: {r['name']} (deleted)")
        elif r["file"] not in files:
            del rec[wid]
            if r["api"] == _api_sum(flows[wid]) and images.delete_workflow(wid):
                out.append(f"→ Coral: {r['name']} (deleted)")
                del flows[wid]
                if back := next((w for w in images.workflows() if w["id"] == wid), None):
                    flows[wid] = back                         # Reef's, as it came

    # What Coral has that's new or different.
    for wid, w in flows.items():
        r = rec.get(wid)
        if r and r["api"] == _api_sum(w) and r["name"] == w["name"]:
            continue
        try:
            raw = _for_editor(w, info)
        except images.ImageError:
            continue                                          # a node that isn't installed: not yet
        rel = r["file"] if r and r["name"] == w["name"] else _place(w, {x["file"] for x in rec.values()})
        _write(FLOWS_DIR / rel, raw)
        if r and r["file"] != rel:
            (FLOWS_DIR / r["file"]).unlink(missing_ok=True)
        rec[wid] = {"file": rel, "sum": _sum(raw), "api": _api_sum(w), "name": w["name"]}
        out.append(f"→ ComfyUI: {w['name']}")

    if json.dumps(rec, sort_keys=True) != before:
        _write(SHARED, json.dumps(rec, indent=1).encode())
    return out


def _stamp() -> list:
    out = []
    for d in (images.WORKFLOWS_DIR, FLOWS_DIR):
        for p in sorted(d.rglob("*.json") if d == FLOWS_DIR else d.glob("*.json")):
            try:
                st = p.stat()
                out.append((str(p), st.st_mtime_ns, st.st_size))
            except OSError:
                pass
    return out


async def watch(running, info: dict, port: int, wanted=lambda: True, say=print, every: float = 2) -> None:
    """Share while `running()`, whenever a file on either side changes, and once more at the end."""
    last, more = None, True
    while more:
        more = running()
        now = _stamp()
        if now != last and wanted():
            last = now
            try:
                for line in await asyncio.to_thread(share, info, port):
                    say(line)
            except Exception as e:
                say(f"couldn't share the workflows: {type(e).__name__}: {e}")
        if more:
            await asyncio.sleep(every)
