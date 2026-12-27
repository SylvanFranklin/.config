#!/opt/homebrew/bin/python3
"""Render the open Blick project into its project folder, then show the file in Finder.

Uses the Blick script server (Settings > Scripting).
Docs: https://blickeditor.com/documentation#scripting
"""

import json
import os
import socket
import struct
import subprocess
import sys
import zlib
from functools import partial
from pathlib import Path

sys.dont_write_bytecode = True
import video_project as movie

SERVER = os.path.expanduser("~/Library/Application Support/blick/script_server.json")
HEADER = struct.Struct("<8sBBBB32sIIIQ")
HANDSHAKE, COMMAND = 1, 5
BUSY = ("video", "audio", "muxing")


def notify(text):
    print(text)
    subprocess.run(
        [
            "/usr/bin/osascript",
            "-e",
            "on run a",
            "-e",
            'display notification (item 1 of a) with title "Blick render"',
            "-e",
            "end run",
            text,
        ],
        check=False,
    )


def read(conn, size):
    data = b""
    while len(data) < size:
        part = conn.recv(size - len(data))
        if not part:
            raise RuntimeError("Blick closed the connection")
        data += part
    return data


def event(conn, kind, name, body):
    name = name.encode()
    conn.sendall(
        HEADER.pack(b"DIHEDRON", 0, 1, kind, len(name), name, len(body), zlib.crc32(body), 0, 0)
        + body
    )
    reply = json.loads(read(conn, HEADER.unpack(read(conn, HEADER.size))[6]))
    if "error" in reply:
        raise RuntimeError(reply["error"]["message"])
    return reply["result"]


def call(conn, command, **params):
    return event(conn, COMMAND, command, json.dumps(params).encode() if params else b"")


def choose_folder():
    question = (
        'text returned of (display dialog "Name this video in a few words. '
        'Your edit and exports will go together in Movies." '
        'with title "Blick" default answer "" buttons {"Cancel", "Save"} '
        'default button "Save" cancel button "Cancel")'
    )
    reply = subprocess.run(
        ["/usr/bin/osascript", "-e", question], capture_output=True, text=True, check=False
    )
    if reply.returncode:
        raise RuntimeError("Render cancelled.")
    folder = movie.MOVIES / movie.title_for(reply.stdout.rstrip("\n"))
    if movie.is_project(folder):
        return movie.named(folder.name)
    return movie.create(folder.name, blank=False)


def destination(request):
    project = request("project.get")
    if not project["duration_ns"]:
        raise RuntimeError("Add footage to the timeline first.")
    path = Path(project["path"])
    folder = movie.project_for(path) if project["path"] else None
    if folder is None:
        used = {clip["media"] for clip in request("clips.list")}
        candidates = {
            movie.project_for(Path(m["path"])) for m in request("media.list") if m["hash"] in used
        }
        matches = [p for p in candidates if p is not None]
        folder = matches[0] if len(matches) == 1 else choose_folder()
        if request("project.get") != project:
            raise RuntimeError("The project changed. Press ⌘R again in the intended edit.")
        movie.ensure_part(folder, "edit")
        save = movie.main_edit(folder)
        if os.path.lexists(save):
            save = movie.fresh(save.parent / (folder.name + " - Cut.blick"))
        request("project.save", path=str(save))
        if request("project.get")["path"] != str(save) or not save.is_file():
            raise RuntimeError("Blick could not save a project copy.")
    codec = request("render.settings.get")["codec"]
    extension = ".mov" if codec == "prores" else ".mp4"
    return movie.fresh(folder / (folder.name + " - Export" + extension), render=True)


def main():
    with open(SERVER) as f:
        server = json.load(f)
    with socket.create_connection(("127.0.0.1", server["port"]), 30) as conn:
        event(conn, HANDSHAKE, "", server["token"].encode())
        request = partial(call, conn)
        if request("render.status")["state"] in BUSY:
            raise RuntimeError("A render is already in progress.")
        if not movie.idle():
            raise RuntimeError("Finish recording in Isocast before rendering.")
        dest = destination(request)
        status = movie.render(request, dest, on_start=lambda: notify("Rendering " + dest.name))
    subprocess.run(["/usr/bin/open", "-R", dest], check=True)
    if status["warnings"]:
        notify(f"Check {dest.name}. Blick reported {len(status['warnings'])} warning(s).")
    else:
        notify("Finished " + dest.name)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
        notify(str(error))
        sys.exit(1)
