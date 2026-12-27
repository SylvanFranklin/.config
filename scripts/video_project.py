#!/opt/homebrew/bin/python3
"""Keep one video, its takes and its editable Blick project together in Movies."""

import argparse
import datetime as dt
import json
import os
import re
import stat
import subprocess
import sys
import time
from pathlib import Path

MOVIES = Path.home() / "Movies"
TEMPLATE = Path(__file__).resolve().with_name("Blank.blick")
ISOCAST = Path("/Applications/Isocast.app/Contents/MacOS/isocast")
MARKER = ".isocast-project.json"
RAW_PREFIX = "Isocast -"
PARTS = {
    "root": "",
    "edit": "Blick",
    "audio": "Blick/Audio",
    "assets": "Assets",
    "fonts": "Assets/Fonts",
    "thumbnails": "Thumbnails",
    "footage": "Footage",
    "transcripts": "Blick/Transcripts",
}
GENERIC = re.compile(
    r"^(untitled([ _-].*)?|isocast|exports?|untitled_output|new project|new video…|\.\.?|cacheclip)$",
    re.IGNORECASE,
)


def title_for(name):
    title = " ".join(name.split())
    if (
        not title
        or len(title.encode()) > 120
        or title.startswith((".", "~", "-"))
        or title.endswith(".")
        or re.search(r'[\\/:*?"<>|{}\x00-\x1f]', name)
        or GENERIC.fullmatch(title)
        or re.match(r"^\d{4}[-_ ]?\d\d[-_ ]?\d\d", title)
    ):
        raise ValueError("Choose a short topic name such as Browser Benchmarks.")
    return title


def recordings(folder):
    # A distinct native name keeps the projects distinguishable in Isocast.
    return folder / f"{RAW_PREFIX} {folder.name}"


def part(folder, key):
    return recordings(folder) if key == "raw" else folder / PARTS[key]


def ensure_part(folder, key):
    path = part(folder, key)
    cursor = folder
    for component in path.relative_to(folder).parts:
        cursor /= component
        if cursor.is_symlink():
            raise ValueError(f"Choose a regular folder for {cursor.name}.")
        cursor.mkdir(mode=0o700, exist_ok=True)
    return path


def main_edit(folder):
    return part(folder, "edit") / (folder.name + ".blick")


def is_project(folder):
    raw = recordings(folder)
    marker = raw / MARKER
    if folder.parent != MOVIES or folder.is_symlink() or raw.is_symlink() or marker.is_symlink():
        return False
    try:
        data = json.loads(marker.read_text())
        return bool(
            data.get("version") == 1
            and isinstance(data.get("id"), str)
            and data["id"]
            and data.get("prefix")
        )
    except (OSError, ValueError, AttributeError):
        return False


def project_for(path):
    """Find the topic folder for nested sources, saves and final exports."""
    try:
        relative = path.absolute().relative_to(MOVIES)
    except ValueError:
        return None
    if not relative.parts or ".." in relative.parts:
        return None
    root = MOVIES / relative.parts[0]
    if not is_project(root):
        return None
    cursor = root
    for component in relative.parts[1:]:
        cursor /= component
        if cursor.is_symlink():
            return None
    return root


def projects():
    return sorted(
        (d for d in MOVIES.iterdir() if not d.name.startswith(".") and is_project(d)),
        key=lambda d: d.name.casefold(),
    )


def named(title):
    folder = MOVIES / title_for(title)
    if not is_project(folder):
        raise ValueError(f"No video project named {title}. Use movie list or movie new.")
    # Use the spelling stored on disk, also on case-insensitive volumes.
    return next((d for d in projects() if d.samefile(folder)), folder)


def fresh(path, *, render=False):
    """Reserve no names here. Writers must still refuse overwrites."""
    for n in range(1, 10000):
        p = path if n == 1 else path.with_stem(f"{path.stem} {n:02}")
        if os.path.lexists(p):
            continue
        if render:
            chunks = p.with_name(p.name + ".chunks")
            # Blick itself creates an empty cache when it opens the Render tab.
            if os.path.lexists(chunks) and (
                chunks.is_symlink() or not chunks.is_dir() or any(chunks.iterdir())
            ):
                continue
        return p
    raise RuntimeError(f"Too many versions of {path.name}")


def mark(folder):
    """Use the native marker so Isocast joins this project for every take."""
    if folder.parent != MOVIES or folder.is_symlink() or not folder.is_dir():
        raise ValueError("Projects need a regular folder directly inside Movies.")
    if is_project(folder):
        return
    if title_for(folder.name) != folder.name:
        raise ValueError("Use one space between words in the project name.")
    now = dt.datetime.now().astimezone()
    stamp = now.strftime("%Y%m%d-%H%M%S")
    ids = {json.loads((recordings(d) / MARKER).read_text())["id"] for d in projects()}
    n, identifier = 1, stamp
    while identifier in ids:
        n += 1
        identifier = f"{stamp}-{n}"
    meta = {
        "version": 1,
        "id": identifier,
        "prefix": RAW_PREFIX,
        "created_at": now.isoformat(timespec="seconds"),
    }
    with (ensure_part(folder, "raw") / MARKER).open("x") as f:
        json.dump(meta, f, indent=2)


def cbor_text(value):
    raw = value.encode("utf-8")
    n = len(raw)
    if n < 24:
        return bytes([0x60 + n]) + raw
    if n <= 255:
        return b"\x78" + bytes([n]) + raw
    return b"\x79" + n.to_bytes(2, "big") + raw


def blank_data(folder):
    """Only fill the three string fields of a local, empty 1440p60 Blick save."""
    path = main_edit(folder)
    data = TEMPLATE.read_bytes()
    fields = (
        ("project_path", "", str(path)),
        ("render_dir", "", str(folder)),
        ("render_filename", "Export", path.stem + " - Export"),
    )
    for key, old, value in fields:
        token = cbor_text(key) + cbor_text(old)
        if data.count(token) != 1:
            raise RuntimeError("Unexpected blank Blick template. Existing edits are unchanged.")
        data = data.replace(token, cbor_text(key) + cbor_text(value), 1)
    return data


def create(title, *, blank=True):
    folder = MOVIES / title_for(title)
    if os.path.lexists(folder):
        raise ValueError(
            f"{folder.name} already exists. Choose it from the list or use a different name."
        )
    path = main_edit(folder)
    data = blank_data(folder) if blank else None
    folder.mkdir(mode=0o700)
    mark(folder)
    for key in ("audio", "thumbnails", "fonts"):
        ensure_part(folder, key)
    if data is not None:
        with path.open("xb") as f:
            f.write(data)
    return folder


def isocast(*args):
    p = subprocess.run(
        [ISOCAST, "--engine", "local", *args],
        capture_output=True,
        text=True,
        timeout=20,
        check=False,
    )
    if p.returncode:
        raise RuntimeError(
            (p.stderr or p.stdout or "Isocast could not apply the project settings.").strip()
        )
    return p.stdout


def idle():
    return json.loads(isocast("status", "--json"))["state"] == "idle"


def current():
    folder = Path(json.loads(isocast("get", "--json"))["setup"]["recording"]["folder"]).expanduser()
    project = project_for(folder)
    if project is None or folder != recordings(project):
        raise RuntimeError("Choose a project in Video Projects first.")
    return project


def select(folder):
    if not is_project(folder):
        raise ValueError("This folder has no Isocast project marker.")
    if not idle():
        raise RuntimeError("Finish recording in Isocast before switching projects.")
    live = json.loads(isocast("get", "--json"))
    title = title_for(folder.name)
    if title != folder.name:
        raise ValueError("Project folder spelling differs from the recording destination.")
    patch = {
        "recording": {
            "folder": f"~/Movies/{title}/{recordings(folder).name}",
            "program": {"filename": title + " - Program"},
            "iso": {"filename": title + " - {SOURCE}"},
        }
    }
    record = live["setup"]["recording"]
    if record["folder"] == patch["recording"]["folder"] and all(
        record[k]["filename"] == patch["recording"][k]["filename"] for k in ("program", "iso")
    ):
        return
    record["folder"] = patch["recording"]["folder"]
    for key in ("program", "iso"):
        record[key]["filename"] = patch["recording"][key]["filename"]
    args = ["--patch", json.dumps(patch, ensure_ascii=False)]
    isocast("plan", *args)
    if not idle():
        raise RuntimeError("Recording began. The previous project is still selected.")
    isocast("apply", *args, "--revision", str(live["revision"]))
    if json.loads(isocast("get", "--json"))["setup"] != live["setup"]:
        raise RuntimeError("Isocast settings changed. Check the active profile before recording.")


def takes(folder):
    """Yield completed Isocast takes with local filenames, oldest first."""
    if is_project(folder):
        folder = recordings(folder)
    if folder.is_symlink():
        return
    by_start = []
    for manifest in folder.glob("*.session.json"):
        if manifest.is_symlink() or not manifest.is_file():
            continue
        try:
            data = json.loads(manifest.read_text())
            if data.get("status") != "complete":
                continue
            files = {}
            for row in data["files"]:
                name = row["path"]
                if not isinstance(name, str) or Path(name).name != name:
                    continue
                path = folder / name
                if not path.is_symlink() and path.is_file():
                    files[row["source"].lower()] = path
                    if row.get("kind") == "camera":
                        files.setdefault("camera", path)
            if files:
                by_start.append((str(data.get("started_at", "")), manifest.name, files))
        except (OSError, ValueError, KeyError, AttributeError, TypeError):
            continue
    for _, _, files in sorted(by_start):
        yield files


def export_kind(path):
    """Match our versioned exports and Blick's native collision suffixes."""
    name = re.escape(path.parent.name)
    match = re.fullmatch(name + r" - (Export|Final)(?: \d+| \(\d+\))?", path.stem, re.IGNORECASE)
    if match and path.suffix.lower() in (".mov", ".mp4", ".m4v", ".mkv", ".mxf"):
        return match[1].lower()


def exports():
    for folder in projects():
        for path in folder.iterdir():
            if (
                export_kind(path)
                and not path.is_symlink()
                and path.is_file()
                and path.stat().st_size
            ):
                yield path


def tidy(folder):
    """Keep native recording metadata and disposable caches out of Finder."""
    if not is_project(folder):
        return
    for parent in (folder, part(folder, "edit"), recordings(folder)):
        if parent.is_symlink() or not parent.is_dir():
            continue
        for p in parent.iterdir():
            if p.is_symlink() or not p.exists():
                continue
            cache = p.is_dir() and (
                p.name == "cache" or p.name.endswith((".mp4.chunks", ".mov.chunks"))
            )
            manifest = (
                parent == recordings(folder) and p.is_file() and p.name.endswith(".session.json")
            )
            if (cache or manifest) and not p.stat().st_flags & stat.UF_HIDDEN:
                subprocess.run(["/usr/bin/chflags", "hidden", p], check=True)


def render(call, dest, *, on_start=None):
    """Run a single Blick render. Protect live Isocast recordings if one starts."""
    busy = ("video", "audio", "muxing")
    if call("render.status")["state"] in busy:
        raise RuntimeError("A render is already in progress.")
    if fresh(dest, render=True) != dest:
        raise FileExistsError(f"Choose a fresh render path for {dest.name}.")
    if not idle():
        raise RuntimeError("Finish recording in Isocast before rendering.")
    dest.parent.mkdir(parents=True, exist_ok=True)
    call("render.start", path=str(dest))
    started = False
    deadline = time.monotonic() + 30
    while True:
        status = call("render.status")
        state = status["state"]
        ours = status["path"] == str(dest)
        if ours and state == "done":
            if not dest.is_file() or not dest.stat().st_size:
                raise RuntimeError(f"Blick did not write {dest.name}.")
            tidy(dest.parent)
            return status
        if ours and state == "failed":
            raise RuntimeError(f"Render failed. {status['failure']} {status['detail']}")
        if ours and state in busy:
            if not started and on_start:
                on_start()
            started = True
            try:
                recording = not idle()
            except (OSError, RuntimeError, ValueError, subprocess.SubprocessError):
                # Losing contact with Isocast after starting is not proof of a recording.
                recording = False
            if recording:
                current_render = call("render.status")
                if current_render["path"] == str(dest) and current_render["state"] in busy:
                    call("render.cancel")
                    raise RuntimeError("Stopped this render to protect your Isocast recording.")
        elif started:
            raise RuntimeError("Render interrupted.")
        elif time.monotonic() > deadline:
            raise RuntimeError("Blick did not start the requested render.")
        time.sleep(0.5)


def main():
    if len(sys.argv) == 1:
        subprocess.run(
            ["/usr/bin/open", Path.home() / "Applications/Video Projects.app"], check=True
        )
        return
    ap = argparse.ArgumentParser(description=__doc__)
    sub = ap.add_subparsers(dest="action", required=True)
    for verb in ["new", "use", "edit", "open", "tidy"]:
        sub.add_parser(verb).add_argument("title", nargs="+" if verb in ("new", "use") else "*")
    sub.add_parser("list")
    where = sub.add_parser("where", help="Print the topic folder or a selected location")
    where.add_argument("title", nargs="*")
    where.add_argument("--part", choices=[*PARTS, "raw"], default="root")
    args = ap.parse_args()
    if args.action == "list":
        for d in projects():
            print(d.name)
        return
    title = " ".join(getattr(args, "title", []))
    if args.action == "new":
        if not idle():
            raise RuntimeError("Finish recording before starting a new project.")
        folder = create(title)
    else:
        folder = named(title) if title else current()
    if args.action in ("new", "use", "edit"):
        select(folder)
    if args.action == "where":
        print(part(folder, args.part))
        return
    tidy(folder)
    if args.action == "edit":
        path = main_edit(folder)
        if not path.is_file() or path.is_symlink() or path.parent.is_symlink():
            raise RuntimeError(f"Missing {path.name}. The other files are still in {folder}.")
        subprocess.run(["/usr/bin/open", "-a", "Blick", path], check=True)
    if args.action in ("open", "edit"):
        subprocess.run(["/usr/bin/open", folder], check=True)
    print(folder)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(str(error))
