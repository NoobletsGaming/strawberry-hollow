import tempfile
import unittest
from pathlib import Path

from export_output_guard import checked_output_path, checked_output_root


class ExportOutputGuardTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.game = self.base / "game"
        self.game.mkdir()
        (self.game / "project.godot").touch()
        self.output = self.base / "output"

    def test_explicit_separate_root_required(self):
        for path in (None, self.game, self.game / "out", self.base):
            with self.subTest(path=path), self.assertRaises(ValueError):
                checked_output_root(path, self.game)
        self.assertEqual(checked_output_root(self.output, self.game), self.output.resolve())

    def test_other_checkouts_and_escaping_paths_are_rejected(self):
        other = self.base / "other"
        other.mkdir()
        (other / "project.godot").touch()
        with self.assertRaises(ValueError):
            checked_output_root(other / "export", self.game)
        with self.assertRaises(ValueError):
            checked_output_path(self.output / ".." / "game" / "file", self.output, self.game)
        self.assertEqual(
            checked_output_path(self.output / "assets" / "file", self.output, self.game),
            (self.output / "assets" / "file").resolve(),
        )

    def test_symlink_escape_is_rejected(self):
        self.output.mkdir()
        try:
            (self.output / "assets").symlink_to(self.game, target_is_directory=True)
        except OSError:
            self.skipTest("Directory symlinks are unavailable")
        with self.assertRaises(ValueError):
            checked_output_path(self.output / "assets" / "file", self.output, self.game)


if __name__ == "__main__":
    unittest.main()
