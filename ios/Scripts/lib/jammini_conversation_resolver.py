#!/usr/bin/env python3

from __future__ import annotations

import runpy
import subprocess
from pathlib import Path


script_dir = Path(__file__).resolve().parent
workspace_root = subprocess.check_output(
    ["git", "-C", str(script_dir), "rev-parse", "--show-toplevel"],
    text=True,
    stderr=subprocess.DEVNULL,
).strip()
target = Path(workspace_root) / "docs/agent_communication/scripts/lib/jammini_conversation_resolver.py"
runpy.run_path(str(target), run_name="__main__")
