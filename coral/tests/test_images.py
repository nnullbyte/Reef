"""Coral's ComfyUI: the same workflows as its editor (imgshare.py), and `coral image run`."""
import asyncio
import inspect
import json
import os
import signal
import socket
import sys
from unittest import mock

import httpx

from coral import api, images, imgrun, imgshare
from coral.agent import Agent
from coral.config import Settings
from coral.daemon import Daemon
from coral.imgtools import ImageTools
from coral.mcp import MCPManager

from .fake import Case

INFO = {
    "Loader": {"input": {"required": {"unet_name": [["a.gguf", "b.gguf"]]}}, "output": ["MODEL", "CLIP"], "output_name": ["MODEL", "CLIP"]},
    "CLIPTextEncode": {"input": {"required": {"text": ["STRING", {"multiline": True}], "clip": ["CLIP"]}}, "output": ["CONDITIONING"]},
    "EmptyLatentImage": {"input": {"required": {"width": ["INT", {"default": 512}], "height": ["INT", {"default": 512}], "batch_size": ["INT", {"default": 1}]}},
                         "output": ["LATENT"]},
    "KSampler": {"input": {"required": {"model": ["MODEL"], "seed": ["INT", {"control_after_generate": True}], "steps": ["INT", {}], "cfg": ["FLOAT", {}],
                                        "positive": ["CONDITIONING"], "negative": ["CONDITIONING"], "latent_image": ["LATENT"]},
                           "optional": {"denoise": ["FLOAT", {"default": 1.0}]}}, "output": ["LATENT"]},
    "LoadImage": {"input": {"required": {"image": [["example.png"], {"image_upload": True}]}}, "output": ["IMAGE", "MASK"]},
    "Resize": {"input": {"required": {"input": ["COMFY_MATCHTYPE_V3", {}], "how": ["COMFY_DYNAMICCOMBO_V3", {"options": [
        {"key": "by", "inputs": {"required": {"times": ["FLOAT", {}]}}}, {"key": "to", "inputs": {"required": {"width": ["INT", {}], "height": ["INT", {}]}}}]}],
        "method": ["COMBO", {"options": ["area", "lanczos"]}]}}, "output": ["IMAGE"]},
    "MagicPrompt": {"input": {"required": {"clip": ["CLIP"], "prompt": ["STRING", {"multiline": True}]}, "optional": {"images": ["COMFY_AUTOGROW_V3", {
        "template": {"input": {"required": {"image": ["IMAGE", {}]}}, "names": ["image1", "image2"]}}]}}, "output": ["STRING"]},
    "SaveImage": {"input": {"required": {"images": ["LATENT"], "filename_prefix": ["STRING", {"default": "x"}]}}, "output": []},
}
API = {
    "1": {"class_type": "Loader", "inputs": {"unet_name": "b.gguf"}},
    "2": {"class_type": "CLIPTextEncode", "inputs": {"text": "a reef", "clip": ["1", 1]}},
    "3": {"class_type": "CLIPTextEncode", "inputs": {"text": "blurry", "clip": ["1", 1]}},
    "4": {"class_type": "EmptyLatentImage", "inputs": {"width": 1024, "height": 768, "batch_size": 1}},
    "5": {"class_type": "KSampler", "inputs": {"model": ["1", 0], "seed": 7, "steps": 8, "cfg": 1.5, "positive": ["2", 0], "negative": ["3", 0],
                                              "latent_image": ["4", 0], "denoise": 0.9}},
    "6": {"class_type": "SaveImage", "inputs": {"images": ["5", 0], "filename_prefix": "reef"}},
}
# The same, from a picture and with a prompt that a node writes out.
EDIT = {**API,
    "2": {"class_type": "CLIPTextEncode", "inputs": {"text": ["9", 0], "clip": ["1", 1]}},
    "7": {"class_type": "LoadImage", "inputs": {"image": "example.png"}},
    "8": {"class_type": "Resize", "inputs": {"input": ["7", 0], "how": "to", "how.width": 64, "how.height": 32, "method": "lanczos"}},
    "9": {"class_type": "MagicPrompt", "inputs": {"clip": ["1", 1], "prompt": "at night", "images.image1": ["8", 0], "images.image2": ["7", 0]}},
}
# As much of ComfyUI as starting it takes.
COMFY = '''
import http.server, json, sys
INFO = json.load(open("info.json"))
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body = json.dumps(INFO if self.path == "/object_info" else {}).encode()
        self.send_response(200); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_POST(self):
        open("upload", "wb").write(self.rfile.read(int(self.headers["Content-Length"])))
        body = b'{"name": "given.png"}'
        self.send_response(200); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def log_message(self, *_): pass
class S(http.server.ThreadingHTTPServer):
    allow_reuse_address = True
open("args.json", "w").write(json.dumps(sys.argv[1:]))
try:
    S(("127.0.0.1", int(sys.argv[sys.argv.index("--port") + 1])), H).serve_forever()
except KeyboardInterrupt:
    pass
'''


def inputs(a: dict) -> dict:
    return {k: (n["class_type"], n["inputs"]) for k, n in a.items()}


class Folders(Case):
    """Coral's workflows and ComfyUI, in this test's own folder."""

    def setUp(self):
        super().setUp()
        user = self.dir / "comfyui" / "user"
        for m, names in ((images, {"COMFY_DIR": self.dir / "comfyui", "WORKFLOWS_DIR": self.dir / "workflows", "REEF_WORKFLOWS": self.dir / "reef"}),
                         (imgshare, {"USER_DIR": user, "FLOWS_DIR": user / "default" / "workflows", "SHARED": user / "default" / "coral-shared.json"})):
            p = mock.patch.multiple(m, **names)
            p.start()
            self.addCleanup(p.stop)
        self.mine = images.save_workflow({**images.wrap("Mine", API), "about": "for reefs", "magic": "m"})

    def file(self, name="Mine"):
        return imgshare.FLOWS_DIR / f"{name}.json"


class Sharing(Folders):
    def share(self):
        return imgshare.share(INFO, 1)

    def edit(self, name="Mine", to="", steps=0):
        ui = json.loads(self.file(name).read_text())
        next(n for n in ui["nodes"] if n["id"] == 5)["widgets_values"][2] = steps
        self.file(to or name).write_text(json.dumps(ui))

    def steps(self, wid="mine"):
        return images.values(images.workflow(wid))["steps"]

    def ids(self):
        return [w["id"] for w in images.workflows() if w["source"] == "yours"]

    def test_there_and_back(self):
        ui = imgshare.to_ui(API, INFO)
        self.assertEqual(inputs(images.convert(ui, INFO)), inputs(API))
        self.assertEqual(next(n for n in ui["nodes"] if n["id"] == 5)["widgets_values"], [7, "randomize", 8, 1.5, 0.9])
        with self.assertRaises(images.ImageError):
            imgshare.to_ui({"1": {"class_type": "Nobody", "inputs": {}}}, INFO)

    def test_choices_and_lists_that_grow(self):
        ui = imgshare.to_ui(EDIT, INFO)
        self.assertEqual(inputs(images.convert(ui, INFO)), inputs(EDIT))
        new = imgshare.with_values(ui, images.apply({"api": EDIT}, {"8.how.height": 48, "9.prompt": "at noon"}), INFO)
        got = images.convert(new, INFO)
        self.assertEqual((got["8"]["inputs"]["how.height"], got["8"]["inputs"]["method"], got["9"]["inputs"]["prompt"]), (48, "lanczos", "at noon"))
        p = images.find_params(EDIT)
        self.assertEqual((p["prompt"], p["image"]), ([["9", "prompt"]], [["7", "image"]]))

    def test_an_edit_workflow_stays_one(self):
        images.save_workflow({**images.wrap("Mine", EDIT), "edit": True})
        self.share()
        self.edit(to="Copy", steps=3)
        self.edit(steps=4)
        self.share()
        self.assertTrue(images.workflow("copy")["edit"] and images.workflow("mine")["edit"])

    def test_a_value_from_a_primitive_changes_there(self):
        ui = imgshare.to_ui(API, INFO)
        ui["nodes"].append({"id": 9, "type": "PrimitiveNode", "widgets_values": [8, "fixed"]})
        ui["links"].append([99, 9, 0, 5, 2, "INT"])
        next(i for i in next(n for n in ui["nodes"] if n["id"] == 5)["inputs"] if i["name"] == "steps")["link"] = 99
        new = imgshare.with_values(ui, images.apply({"api": API}, {"5.steps": 20, "5.cfg": 3.0}), INFO)
        got = images.convert(new, INFO)["5"]["inputs"]
        self.assertEqual((got["steps"], got["cfg"]), (20, 3.0))
        self.assertEqual(new["nodes"][-1]["widgets_values"], [20, "fixed"])

    def test_both_ways_and_then_nothing(self):
        self.assertEqual(self.share(), ["→ ComfyUI: Mine"])
        self.assertEqual(self.share(), [])
        self.edit(steps=12)
        self.assertEqual(self.share(), ["→ Coral: Mine"])
        w = images.workflow("mine")
        self.assertEqual((self.steps(), w["about"], w["magic"]), (12, "for reefs", "m"))
        images.save_workflow(images.change(w, {"steps": 30})[0])
        self.assertEqual(self.share(), ["→ ComfyUI: Mine"])
        self.assertEqual(images.convert(json.loads(self.file().read_text()), INFO)["5"]["inputs"]["steps"], 30)
        self.assertEqual(self.share(), [])

    def test_changed_in_both_the_editors_wins(self):
        self.share()
        self.edit(steps=12)
        images.save_workflow(images.change(images.workflow("mine"), {"steps": 30})[0])
        self.share()
        self.assertEqual(self.steps(), 12)

    def test_a_copy_is_a_new_one(self):
        self.share()
        self.edit(to="Copy", steps=3)
        self.share()
        self.assertEqual((self.ids(), images.workflow("copy")["magic"], self.steps()), (["copy", "mine"], "m", 8))

    def test_renamed_and_deleted(self):
        self.share()
        self.file().rename(self.file("Other"))
        self.share()
        self.assertEqual((images.workflow("mine")["name"], self.ids()), ("Other", ["mine"]))
        images.save_workflow({**images.workflow("mine"), "name": "Third"})
        self.share()
        self.assertEqual((self.file("Other").exists(), self.file("Third").exists()), (False, True))
        self.file("Third").unlink()
        self.share()
        self.assertEqual(self.ids(), [])
        images.save_workflow(self.mine)
        self.share()
        images.delete_workflow("mine")
        self.share()
        self.assertFalse(self.file().exists())

    def test_nothing_is_deleted_when_comfyuis_folder_goes(self):
        self.share()
        imgshare.USER_DIR.rename(self.dir / "gone")
        self.share()
        self.assertEqual((self.ids(), self.file().exists()), (["mine"], True))
        imgshare.SHARED.unlink()                                  # only the record: no copies either
        self.share()
        self.assertEqual(self.ids(), ["mine"])

    def test_what_coral_cant_read_is_left_alone(self):
        self.share()
        self.file("Broken").write_text("{")
        self.file("List").write_text("[]")
        self.file("Sub").write_text(json.dumps({"nodes": [], "links": [], "definitions": {"subgraphs": [{}]}}))
        (images.WORKFLOWS_DIR / "mine.json").write_text("{")
        self.share()
        self.assertIn("subgraphs", images.workflow("sub")["note"])
        self.assertTrue(all(self.file(n).exists() for n in ("Mine", "Broken", "List", "Sub")))

    def test_reefs_come_back(self):
        images.REEF_WORKFLOWS.mkdir()
        (images.REEF_WORKFLOWS / "r.json").write_text(json.dumps({**images.wrap("R", API), "id": "reef-r", "source": "reef"}))
        self.share()
        self.edit("Reef/R", steps=2)
        self.share()
        self.assertEqual(self.steps("reef-r"), 2)
        self.file("Reef/R").unlink()
        self.share()
        self.assertEqual((self.steps("reef-r"), self.file("Reef/R").exists()), (8, True))


class Running(Folders):
    def setUp(self):
        super().setUp()
        images.python().parent.mkdir(parents=True)
        images.python().symlink_to(sys.executable)
        (images.COMFY_DIR / ".reef-ready").touch()
        (images.COMFY_DIR / "main.py").write_text(COMFY)
        (images.COMFY_DIR / "info.json").write_text(json.dumps(INFO))
        with socket.socket() as a, socket.socket() as b:
            a.bind(("127.0.0.1", 0))
            b.bind(("127.0.0.1", 0))
            self.s = Settings(comfy_port=a.getsockname()[1], daemon_port=b.getsockname()[1], image_dir=str(self.dir / "out"))
        self.args = images.COMFY_DIR / "args.json"

    async def until(self, ok):
        for _ in range(200):
            if (await ok()) if inspect.iscoroutinefunction(ok) else ok():
                return
            await asyncio.sleep(0.05)
        self.fail("it didn't happen")

    async def up(self):
        return await imgrun._up(f"http://127.0.0.1:{self.s.comfy_port}")

    async def ctrl_c(self, t, sig=signal.SIGINT):
        await asyncio.sleep(0.3)
        os.kill(os.getpid(), sig)
        self.assertEqual(await asyncio.wait_for(t, 15), 0)
        self.assertFalse(await self.up())

    async def test_run_until_ctrl_c(self):
        t = asyncio.create_task(imgrun.run(self.s, browser=False, extra=["--lowvram"]))
        await self.until(self.file().exists)
        self.assertEqual(json.loads(self.args.read_text())[-1], "--lowvram")
        self.assertEqual(await imgrun.run(self.s, browser=False), 1)            # one's enough
        await self.ctrl_c(t)

    async def test_stops_when_started_in_the_background(self):
        self.addCleanup(signal.signal, signal.SIGINT, signal.signal(signal.SIGINT, signal.SIG_IGN))
        t = asyncio.create_task(imgrun.run(self.s, browser=False))
        await self.until(self.file().exists)
        await self.ctrl_c(t, signal.SIGTERM)

    async def test_not_shared_when_turned_off(self):
        self.s.image_share = False
        t = asyncio.create_task(imgrun.run(self.s, browser=False))
        await self.until(self.up)
        await asyncio.sleep(1)
        await self.ctrl_c(t, signal.SIGTERM)
        self.assertFalse(self.file().exists())

    async def test_a_picture_to_change(self):
        images.save_workflow({**images.wrap("Changer", EDIT), "edit": True, "models": []})
        images.save_workflow({**images.wrap("Mine", API), "models": []})
        side = Daemon(self.s).img
        self.addAsyncCleanup(side.comfy.stop)
        ran = []

        async def run(api, emit):
            ran.append(api)
            return ["/out.png"]

        async def emit(ev):
            pass
        side.comfy.run = run
        pic = self.put("a cat.png", "PNG")
        self.assertEqual(await side.make({"prompt": "a hat", "image": str(pic)}, emit), ["/out.png"])      # finds the one that edits
        self.assertEqual((ran[0]["7"]["inputs"]["image"], ran[0]["9"]["inputs"]["prompt"]), ("coral/given.png [temp]", "a hat"))
        sent = (images.COMFY_DIR / "upload").read_bytes()
        self.assertTrue(b"PNG" in sent and b"a cat" not in sent)
        await side.make({"prompt": "a reef"}, emit)                                                         # and never for a new picture
        self.assertEqual(ran[1]["2"]["inputs"]["text"], "a reef")
        for req, why in (({"workflow": "changer"}, "add the one to change"), ({"workflow": "mine", "image": str(pic)}, "doesn't start from a picture"),
                         ({"image": str(self.put("notes.txt", ""))}, "isn't a picture"), ({"image": str(self.dir / "no.png")}, "couldn't read")):
            with self.assertRaisesRegex(images.ImageError, why):
                await side.make({"prompt": "x", **req}, emit)
        self.assertFalse(side.making)

    async def test_the_agent_reads_a_picture_by_the_rules(self):
        a = Agent(self.dir, MCPManager(), self.s)
        a.set_images(ImageTools(None))
        self.assertEqual(a.images.path("a.png"), self.dir / "a.png")
        self.assertEqual(a.decide("make_image", {"prompt": "x"}).action, "allow")
        self.assertEqual(a.decide("make_image", {"prompt": "x", "image": "a.png"}).action, "allow")
        self.assertEqual(a.decide("make_image", {"prompt": "x", "image": "~/.ssh/a.png"}).action, "deny")
        self.assertFalse(api.allowed("POST", "/coral/images/make", {}))

    async def test_takes_over_from_the_daemon(self):
        d = Daemon(self.s)
        srv = await asyncio.start_server(d.handle, "127.0.0.1", self.s.daemon_port)
        self.addCleanup(srv.close)
        self.addAsyncCleanup(d.img.comfy.stop)
        k, _, v = api.token().partition(": ")
        async with httpx.AsyncClient(base_url=f"http://127.0.0.1:{self.s.daemon_port}", headers={k: v}, timeout=20) as c:
            self.assertEqual((await c.post("/coral/images/comfy", json={})).status_code, 200)
        self.assertTrue(self.file().exists())
        d.img.making = True
        self.assertEqual(await imgrun.run(self.s, browser=False), 1)
        d.img.making = False
        theirs = d.img.comfy.proc
        t = asyncio.create_task(imgrun.run(self.s, browser=False))
        await asyncio.wait_for(theirs.wait(), 10)
        await self.until(self.up)
        await d.img.comfy.start()                                 # the daemon uses the one that's there
        self.assertEqual((d.img.comfy.state, d.img.comfy.proc), ("ready", None))
        await self.ctrl_c(t)
