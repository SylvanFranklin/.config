#!/usr/bin/env python3
"""Open a temporary skim tab, then select or create a local Herdr space."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time


def command(*args):
    result = subprocess.run(["herdr-app", *args], text=True, capture_output=True, check=True)
    return json.loads(result.stdout)


def main():
    script = Path(__file__).with_suffix(".sh")
    with tempfile.TemporaryDirectory(prefix="herdr-picker-") as temporary:
        result = Path(temporary) / "selection"
        state = command("ls")
        local = [space for space in state["spaces"] if not space["machine"]]
        if not local:
            command("do", "space.new", "--folder", str(Path.home()), "--machine", "")
            local = [space for space in command("ls")["spaces"] if not space["machine"]]
        space = next((space for space in local if space["active"]), local[0])
        created = command("do", "tab.new", "--space", space["id"], "--folder", str(Path.home()),
                          "--name", "Choose space", "--argv",
                          json.dumps(["/bin/bash", str(script), str(result)]))
        terminal = created["terminal"]
        tab_id = None
        while True:
            state = command("ls")
            tab_id = next((tab["id"] for space in state["spaces"] for tab in space["tabs"]
                           if any(t["terminal"] == terminal for t in tab["terminals"])), None)
            if result.exists() or tab_id is None:
                break
            time.sleep(0.2)
        if not tab_id:
            return
        selected = result.read_text() if result.exists() else ""
        # Close the picker before switching so it cannot close the target tab.
        command("do", "tab.close", "--id", tab_id, "--confirmed", "true")
        if not selected:
            return
        folder = os.path.normpath(os.path.join(str(Path.home()), selected))
        if not os.path.isdir(folder):
            return
        state = command("ls")
        existing = next((space for space in state["spaces"] if not space["machine"]
                         and space["folder"] and os.path.isdir(space["folder"])
                         and os.path.samefile(space["folder"], folder)), None)
        if existing:
            command("do", "space.select", "--id", existing["id"])
        else:
            command("do", "space.new", "--folder", folder, "--machine", "")


if __name__ == "__main__":
    main()
