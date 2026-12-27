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

    def test_new_project_is_flat(self):
        self.assertEqual(self.p.name, "Window Managers")
        self.assertEqual(movie.named(self.p.name), self.p)
        project = self.p / "Window Managers.blick"
        self.assertEqual(set(self.p.iterdir()), {self.p / movie.MARKER, project})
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
            *[json.loads((p / movie.MARKER).read_text())["id"] for p in [self.p, other]]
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
        cam = self.p / "Window Managers - CAMERA 2.mov"
        cam.write_bytes(b"live")
        final = self.p / "Window Managers - Final (1).mp4"
        final.write_bytes(b"finished")
        (self.p / "Take 01 - Original - Program.mov").write_bytes(b"raw")
        data = {
            "status": "complete",
            "files": [
                {"source": "camera", "path": cam.name},
                {"source": "unsafe", "path": "../other.mov"},
            ],
        }
        (self.p / "Take.session.json").write_text(json.dumps(data))
        (self.p / "Partial.session.json").write_text("{")
        (self.p / "attempt.session.json").write_text(json.dumps(dict(data, status="incomplete")))
        self.assertEqual(list(movie.takes(self.p)), [{"camera": cam}])
        self.assertEqual(list(movie.exports()), [final])
        self.assertEqual(movie.export_kind(final), "final")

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
        recording["folder"] = "~/Movies/Window Managers"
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
                [c.args[0] for c in command.call_args_list], ["get", "plan", "apply", "get", "get"]
            )
            apply = command.call_args_list[2].args
            self.assertEqual(apply[-2:], ("--revision", "8"))
            self.assertEqual(
                json.loads(apply[2]),
                {
                    "recording": {
                        "folder": "~/Movies/Window Managers",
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
                    side_effect=[{"state": "idle"}, None, own, other, {"state": "idle", "path": ""}]
                )
                with self.assertRaises(RuntimeError):
                    movie.render(call, path)
                self.assertEqual(
                    any(c.args == ("render.cancel",) for c in call.call_args_list), own == other
                )

    def test_shortcut_follows_saved_edit_and_codec(self):
        def request(method):
            if method == "project.get":
                return {"path": str(self.p / "Alternate.blick"), "duration_ns": 100}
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
                "media.list": [{"hash": "used", "path": str(self.p / "Take.mov")}],
            }[method]

        self.assertEqual(shortcut.destination(request), self.p / "Window Managers - Export.mp4")
        self.assertEqual(Path(state["path"]), self.p / "Window Managers - Cut.blick")


if __name__ == "__main__":
    unittest.main()
