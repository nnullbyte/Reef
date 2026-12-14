#!/usr/bin/env python3
"""The wallpaper's subject, cut out, so the clock widget can sit behind it (services/Depth).

  depth.py cutout <picture> <out.png>   the picture with everything but its subject made
                                        transparent (ISNet, onnxruntime on the CPU)
  depth.py status                       "ready", or what's missing
  depth.py install                      downloads the model, and makes a venv with
                                        onnxruntime when the system has none

Where things live: $REEF_DEPTH_DIR, else the checkout's .local/depth (a development tree),
else $XDG_DATA_HOME/reef/depth. The model is <dir>/models/isnet-general-use.onnx; the venv,
when needed, is <dir> itself. onnxruntime comes from the system (python-onnxruntime-cpu)
or that venv; numpy and Pillow from the system.
"""
import hashlib
import os
import subprocess
import sys
import urllib.request

MODEL = "isnet-general-use.onnx"
MODEL_URL = "https://github.com/danielgatis/rembg/releases/download/v0.0.0/" + MODEL
MODEL_SHA256 = "60920e99c45464f2ba57bee2ad08c919a52bbf852739e96947fbb4358c0d964a"
SIZE = 1024
MAX_EDGE = 2560
HERE = os.path.dirname(os.path.abspath(__file__))


def home():
    if os.environ.get("REEF_DEPTH_DIR"):
        return os.environ["REEF_DEPTH_DIR"]
    dev = os.path.normpath(os.path.join(HERE, "..", "..", ".local", "depth"))
    if os.path.isdir(dev):
        return dev
    data = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    return os.path.join(data, "reef", "depth")


def model_path():
    return os.path.join(home(), "models", MODEL)


def have_runtime():
    try:
        import onnxruntime  # noqa: F401
        return True
    except ImportError:
        return False


def venv_python():
    p = os.path.join(home(), "bin", "python3")
    return p if os.path.exists(p) else ""


def reexec_in_venv():
    """Runs this script again with the venv's Python when the system has no onnxruntime."""
    py = venv_python()
    # (the venv's python3 is a symlink to the system's: tell them apart by sys.prefix)
    if py and os.path.realpath(sys.prefix) != os.path.realpath(home()) and not os.environ.get("REEF_DEPTH_REEXEC"):
        os.execve(py, [py, *sys.argv], dict(os.environ, REEF_DEPTH_REEXEC="1"))


def status():
    missing = []
    if not os.path.exists(model_path()):
        missing.append("model")
    if not have_runtime() and not venv_python():
        missing.append("onnxruntime")
    return "ready" if not missing else "missing " + " ".join(missing)


def cutout(src, out):
    if not have_runtime():
        reexec_in_venv()
    import numpy as np
    import onnxruntime as ort
    from PIL import Image

    img = Image.open(src).convert("RGB")
    x = np.asarray(img.resize((SIZE, SIZE), Image.BILINEAR), dtype=np.float32)
    x = x / max(float(x.max()), 1e-6) - 0.5
    x = x.transpose(2, 0, 1)[None]
    opts = ort.SessionOptions()
    opts.intra_op_num_threads = max(1, (os.cpu_count() or 2) // 2)
    sess = ort.InferenceSession(model_path(), opts, providers=["CPUExecutionProvider"])
    pred = sess.run(None, {sess.get_inputs()[0].name: x})[0][0, 0]
    lo, hi = float(pred.min()), float(pred.max())
    mask = (pred - lo) / max(hi - lo, 1e-6)
    # At most MAX_EDGE on its long side: it's drawn screen-sized, and a camera-sized one
    # would decode to ~90 MB.
    scale = min(1.0, MAX_EDGE / max(img.size))
    if scale < 1:
        img = img.resize((round(img.width * scale), round(img.height * scale)), Image.LANCZOS)
    alpha = Image.fromarray((mask * 255).astype(np.uint8)).resize(img.size, Image.BILINEAR)
    img.putalpha(alpha)
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    tmp = out + ".tmp.png"
    img.save(tmp)
    os.replace(tmp, out)


def install():
    d = home()
    os.makedirs(os.path.join(d, "models"), exist_ok=True)
    if not have_runtime() and not venv_python():
        print("making a venv with onnxruntime in", d, flush=True)
        subprocess.run([sys.executable, "-m", "venv", "--system-site-packages", d], check=True)
        subprocess.run([os.path.join(d, "bin", "pip"), "install", "-q", "onnxruntime"], check=True)
    m = model_path()
    if not os.path.exists(m):
        print("downloading", MODEL, "(~180 MB)", flush=True)
        tmp = m + ".part"
        urllib.request.urlretrieve(MODEL_URL, tmp)
        h = hashlib.sha256()
        with open(tmp, "rb") as f:
            for chunk in iter(lambda: f.read(1 << 20), b""):
                h.update(chunk)
        if h.hexdigest() != MODEL_SHA256:
            os.remove(tmp)
            sys.exit("the model's checksum doesn't match; not installed")
        os.replace(tmp, m)
    print(status())


def main():
    a = sys.argv[1:]
    if a[:1] == ["cutout"] and len(a) == 3:
        cutout(a[1], a[2])
    elif a[:1] == ["status"]:
        print(status())
    elif a[:1] == ["install"]:
        install()
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
