#!/opt/homebrew/bin/python3
"""Render the open Blick project to ~/Movies, then show the file in Finder.

Uses the Blick script server (Settings > Scripting).
Docs: https://blickeditor.com/documentation#scripting
"""
import json, os, socket, struct, subprocess, sys, time, zlib

OUT_DIR = os.path.expanduser("~/Movies")
SERVER = os.path.expanduser("~/Library/Application Support/blick/script_server.json")
HEADER = struct.Struct("<8sBBBB32sIIIQ")
HANDSHAKE, COMMAND = 1, 5
BUSY = ("video", "audio", "muxing")


def notify(text):
    print(text)
    subprocess.run(["/usr/bin/osascript", "-e", "on run a",
                    "-e", 'display notification (item 1 of a) with title "Blick render"',
                    "-e", "end run", text])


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
    conn.sendall(HEADER.pack(b"DIHEDRON", 0, 1, kind, len(name), name,
                             len(body), zlib.crc32(body), 0, 0) + body)
    reply = json.loads(read(conn, HEADER.unpack(read(conn, HEADER.size))[6]))
    if "error" in reply:
        raise RuntimeError(reply["error"]["message"])
    return reply["result"]


def call(conn, command, **params):
    return event(conn, COMMAND, command, json.dumps(params).encode() if params else b"")


def main():
    with open(SERVER) as f:
        server = json.load(f)
    with socket.create_connection(("127.0.0.1", server["port"]), 30) as conn:
        event(conn, HANDSHAKE, "", server["token"].encode())
        if call(conn, "render.status")["state"] in BUSY:
            raise RuntimeError("A render is already in progress")

        project = os.path.splitext(os.path.basename(call(conn, "project.get")["path"]))[0]
        stem = f"{project or 'untitled'} {time.strftime('%Y-%m-%d %H-%M-%S')}"
        call(conn, "render.start", path=os.path.join(OUT_DIR, stem + ".mp4"))
        notify("Started: " + stem)

        # Until the render thread starts, the status is idle or that of the last render.
        started, deadline = False, time.time() + 30
        while True:
            status = call(conn, "render.status")
            state = status["state"]
            ours = os.path.basename(status["path"]).startswith(stem)
            if ours and state == "done":
                break
            if ours and state == "failed":
                raise RuntimeError(f"Failed: {status['failure']} {status['detail']}")
            if ours and state in BUSY:
                started = True
            elif started:
                raise RuntimeError("Render cancelled")
            elif time.time() > deadline:
                raise RuntimeError("Render did not start")
            time.sleep(0.5)

    subprocess.run(["/usr/bin/open", "-R", status["path"]], check=True)
    notify("Done: " + os.path.basename(status["path"]))


try:
    main()
except (OSError, RuntimeError) as error:
    notify(str(error) if isinstance(error, RuntimeError) else f"Cannot reach Blick: {error}")
    sys.exit(1)
