"""Offline tests for movie and the Blick shortcut using disposable project folders."""

import importlib.util
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))
import video_project as movie

spec = importlib.util.spec_from_file_location("render_shortcut", SCRIPTS / "blick-render.py")
shortcut = importlib.util.module_from_spec(spec)
spec.loader.exec_module(shortcut)


class VideoProjectTests(unittest.TestCase):
    def setUp(self):
        root = tempfile.TemporaryDirectory()
        self.addCleanup(root.cleanup)
        self.root = Path(root.name).resolve()
        self.movies = self.root / "Movies"
        self.movies.mkdir()
        patched = patch.object(movie, "MOVIES", self.movies)
        patched.start()
        self.addCleanup(patched.stop)
        self.p = movie.create("Window    Managers")

    def test_new_project_separates_recording_and_edit(self):
        self.assertEqual(self.p.name, "Window Managers")
        self.assertEqual(movie.named(self.p.name), self.p)
        project = self.p / "Blick/Window Managers.blick"
        self.assertEqual(
            {p.name for p in self.p.iterdir()},
            {"Blick", "Isocast - Window Managers", "Assets", "Thumbnails"},
        )
        self.assertTrue((movie.recordings(self.p) / movie.MARKER).is_file())
        self.assertEqual(movie.main_edit(self.p), project)
        self.assertEqual(movie.part(self.p, "fonts"), self.p / "Assets/Fonts")
        self.assertEqual(movie.part(self.p, "audio"), self.p / "Blick/Audio")
        self.assertTrue(movie.part(self.p, "audio").is_dir())
        self.assertTrue(movie.part(self.p, "fonts").is_dir())
        self.assertEqual(movie.ensure_part(self.p, "transcripts"), self.p / "Blick/Transcripts")
        self.assertTrue((self.p / "Blick/Transcripts").is_dir())
        data = project.read_bytes()
        for key, value in [
            ("project_path", str(project)),
            ("render_dir", str(self.p)),
            ("render_filename", self.p.name + " - Export"),
        ]:
            self.assertIn(movie.cbor_text(key) + movie.cbor_text(value), data)
        with self.assertRaises(ValueError):
            movie.create(self.p.name)
        self.assertEqual(project.read_bytes(), data)
        other = movie.create("Édition • Windows")
        self.assertEqual(len(movie.projects()), 2)
        self.assertNotEqual(
            *[
                json.loads((movie.recordings(p) / movie.MARKER).read_text())["id"]
                for p in [self.p, other]
            ]
        )

    def test_rejects_generic_and_invalid_names(self):
        for name in [
            "",
            "../Movies",
            "a:b",
            "a/b",
            "Untitled",
            ".cache",
            "2026-12-19 foo",
            "20261227-125900",
            "line\nbreak",
            "{SOURCE}",
            "new video…",
        ]:
            with self.subTest(name=name), self.assertRaises(ValueError):
                movie.create(name)
        self.assertEqual(movie.projects(), [self.p])

    def test_ignores_aliases_and_bad_markers(self):
        (self.movies / "Alias").symlink_to(self.p)
        (self.movies / "TV").mkdir()
        (self.movies / "TV" / movie.MARKER).write_text("[]")
        self.assertEqual(movie.projects(), [self.p])

    def test_discovery_separates_recordings_from_exports(self):
        raw = movie.recordings(self.p)
        cam = raw / "Window Managers - CAMERA 2.mov"
        cam.write_bytes(b"live")
        final = self.p / "Window Managers - Final (1).mp4"
        final.write_bytes(b"finished")
        (raw / "Take 01 - Original - Program.mov").write_bytes(b"raw")
        data = {
            "status": "complete",
            "files": [
                {"source": "camera", "path": cam.name},
                {"source": "unsafe", "path": "../other.mov"},
            ],
        }
        (raw / "Take.session.json").write_text(json.dumps(data))
        (raw / "Partial.session.json").write_text("{")
        (raw / "attempt.session.json").write_text(json.dumps(dict(data, status="incomplete")))
        self.assertEqual(list(movie.takes(self.p)), [{"camera": cam}])
        self.assertEqual(list(movie.exports()), [final])
        self.assertEqual(movie.export_kind(final), "final")

    def test_nested_project_lookup_and_current(self):
        for name in (
            "Blick/Audio/Take.wav",
            "Blick/Main.blick",
            "Assets/Fonts/Display.ttf",
            "Footage/Phone.mov",
            "Final.mp4",
        ):
            self.assertEqual(movie.project_for(self.p / name), self.p)
        status = json.dumps({"setup": {"recording": {"folder": str(movie.recordings(self.p))}}})
        with patch.object(movie, "isocast", return_value=status):
            self.assertEqual(movie.current(), self.p)
        self.assertIsNone(movie.project_for(self.p / "../out"))
        self.assertIsNone(movie.project_for(self.root / "unrelated.blick"))
        (self.p / "Blick/Audio").rmdir()
        (self.p / "Blick/Audio").symlink_to(self.root)
        self.assertIsNone(movie.project_for(self.p / "Blick/Audio/Unsuitable.wav"))
        with self.assertRaises(ValueError):
            movie.ensure_part(self.p, "audio")

    def test_two_sources_in_one_project_do_not_prompt(self):
        state = {"path": "", "duration_ns": 10}

        def request(method, **params):
            if method == "project.save":
                state["path"] = params["path"]
                Path(state["path"]).touch(exist_ok=False)
                return True
            return {
                "project.get": dict(state),
                "render.settings.get": {"codec": "h264"},
                "clips.list": [{"media": "screen"}, {"media": "sound"}],
                "media.list": [
                    {
                        "hash": "screen",
                        "path": str(movie.recordings(self.p) / "Screen.mov"),
                    },
                    {
                        "hash": "sound",
                        "path": str(self.p / "Blick/Audio/Narration.wav"),
                    },
                ],
            }[method]

        with patch.object(
            shortcut, "choose_folder", side_effect=AssertionError("Unexpected prompt")
        ):
            self.assertEqual(shortcut.destination(request).parent, self.p)
        self.assertEqual(Path(state["path"]).parent, self.p / "Blick")

    def test_native_metadata_stays_with_the_raw_footage(self):
        raw = movie.recordings(self.p)
        clip = raw / "Window Managers - Program.mov"
        clip.write_bytes(b"program")
        manifest = raw / "Take.session.json"
        manifest.write_text(
            json.dumps(
                {
                    "status": "complete",
                    "files": [{"source": "program", "path": clip.name}],
                }
            )
        )
        other = self.p / "Unrelated.session.json"
        other.touch()
        cache = self.p / "Blick/cache"
        cache.mkdir()
        with patch.object(movie.subprocess, "run") as run:
            movie.tidy(self.p)
        self.assertEqual({op.args[0][-1] for op in run.call_args_list}, {manifest, cache})
        self.assertTrue(
            all(op.args[0][:2] == ["/usr/bin/chflags", "hidden"] for op in run.call_args_list)
        )
        self.assertEqual(list(movie.takes(raw)), [{"program": clip}])

    def test_versions_skip_existing_movies_and_partial_renders(self):
        path = self.p / "Movie.mp4"
        path.touch()
        (self.p / "Movie 02.mp4.chunks").mkdir()
        self.assertEqual(movie.fresh(path, render=True).name, "Movie 02.mp4")
        (self.p / "Movie 02.mp4.chunks" / "one").touch()
        (self.p / "Movie 03.mp4").symlink_to(self.p / "missing")
        self.assertEqual(movie.fresh(path, render=True).name, "Movie 04.mp4")

    def test_selection_changes_only_destination_and_names(self):
        recording = {
            "folder": "~/Movies",
            "program": {"filename": "old", "enabled": True},
            "iso": {"filename": "other", "encoder": "unchanged"},
        }
        settings = {"recording": recording, "microphone": "external"}
        snapshot = json.dumps({"revision": 8, "setup": settings})
        recording["folder"] = "~/Movies/Window Managers/Isocast - Window Managers"
        recording["program"]["filename"] = "Window Managers - Program"
        recording["iso"]["filename"] = "Window Managers - {SOURCE}"
        expected = json.dumps({"revision": 9, "setup": settings})
        with (
            patch.object(movie, "idle", return_value=True),
            patch.object(
                movie, "isocast", side_effect=[snapshot, "", "", expected, expected]
            ) as command,
        ):
            movie.select(self.p)
            movie.select(self.p)
            self.assertEqual(
                [c.args[0] for c in command.call_args_list],
                ["get", "plan", "apply", "get", "get"],
            )
            apply = command.call_args_list[2].args
            self.assertEqual(apply[-2:], ("--revision", "8"))
            self.assertEqual(
                json.loads(apply[2]),
                {
                    "recording": {
                        "folder": "~/Movies/Window Managers/Isocast - Window Managers",
                        "program": {"filename": "Window Managers - Program"},
                        "iso": {"filename": "Window Managers - {SOURCE}"},
                    }
                },
            )

    def test_completed_export_is_revealed_only_after_blick_writes_it(self):
        path = self.p / "Video.mp4"
        result = {"state": "done", "path": str(path), "warnings": []}
        with patch.object(movie, "idle", return_value=True):
            call = Mock(side_effect=[{"state": "idle"}, None, result])
            with self.assertRaises(RuntimeError):
                movie.render(call, path)

            def request(method, **params):
                if method == "render.start":
                    Path(params["path"]).write_bytes(b"rendered")
                else:
                    return result if path.exists() else {"state": "idle"}

            self.assertEqual(movie.render(request, path), result)

    def test_recording_protects_selection_and_render(self):
        call = Mock(return_value={"state": "idle"})
        with patch.object(movie, "idle", return_value=False):
            with self.assertRaises(RuntimeError):
                movie.select(self.p)
            with self.assertRaises(RuntimeError):
                movie.render(call, self.p / "Video.mp4")
        call.assert_called_once_with("render.status")

    def test_stops_only_own_render_on_recording(self):
        path = self.p / "Video.mp4"
        own = {"state": "video", "path": str(path)}
        for other in [own, {"state": "video", "path": "another.mp4"}]:
            with (
                self.subTest(other=other),
                patch.object(movie, "idle", side_effect=[True, False]),
                patch.object(movie.time, "sleep"),
            ):
                call = Mock(
                    side_effect=[
                        {"state": "idle"},
                        None,
                        own,
                        other,
                        {"state": "idle", "path": ""},
                    ]
                )
                with self.assertRaises(RuntimeError):
                    movie.render(call, path)
                self.assertEqual(
                    any(c.args == ("render.cancel",) for c in call.call_args_list),
                    own == other,
                )

    def test_shortcut_follows_saved_edit_and_codec(self):
        def request(method):
            if method == "project.get":
                return {
                    "path": str(self.p / "Blick/Alternate.blick"),
                    "duration_ns": 100,
                }
            self.assertEqual(method, "render.settings.get")
            return {"codec": "prores"}

        dest = shortcut.destination(request)
        self.assertEqual(dest, self.p / "Window Managers - Export.mov")
        dest.touch()
        self.assertEqual(shortcut.destination(request).name, "Window Managers - Export 02.mov")

    def test_unsaved_project_uses_its_actual_media(self):
        state = {"path": "", "duration_ns": 10}

        def request(method, **params):
            if method == "project.save":
                state["path"] = params["path"]
                Path(state["path"]).touch(exist_ok=False)
                return True
            return {
                "project.get": dict(state),
                "render.settings.get": {"codec": "h264"},
                "clips.list": [{"media": "used"}],
                "media.list": [
                    {"hash": "used", "path": str(movie.recordings(self.p) / "Take.mov")}
                ],
            }[method]

        self.assertEqual(shortcut.destination(request), self.p / "Window Managers - Export.mp4")
        self.assertEqual(Path(state["path"]), self.p / "Blick/Window Managers - Cut.blick")


if __name__ == "__main__":
    unittest.main()
