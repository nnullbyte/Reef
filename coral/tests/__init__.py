"""Coral's tests: python3 -m unittest discover -s coral/tests -t coral

Everything Coral keeps goes to a folder of the tests' own, set before it's imported (not in /tmp,
which the sandbox has one of its own of)."""
import atexit
import os
import shutil
import tempfile

ROOT = os.path.realpath(tempfile.mkdtemp(prefix="coral-tests-", dir="/var/tmp"))
atexit.register(shutil.rmtree, ROOT, ignore_errors=True)
os.makedirs(ROOT + "/home")
os.environ |= {"HOME": ROOT + "/home", "XDG_CONFIG_HOME": ROOT + "/home/.config", "XDG_DATA_HOME": ROOT + "/home/.local/share", "CORAL_OWN_ENGINE": "1"}
os.environ.pop("CORAL_HOME", None)
