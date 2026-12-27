"""Focused tests for the unsigned Godot sparse APK repacker."""

import struct
import tempfile
import unittest
import zipfile
from pathlib import Path

import repack


def make_index(assets):
    data = bytearray(104)
    struct.pack_into("<4sI", data, 0, b"GDPC", 4)
    struct.pack_into("<Q", data, 32, len(data))
    data.extend(struct.pack("<I", len(assets)))
    for name, content in assets.items():
        path = name.removeprefix("assets/").encode("utf-8")
        path += bytes(-len(path) % 4)
        data.extend(struct.pack("<I", len(path)))
        data.extend(path)
        data.extend(struct.pack("<QQ", 0, len(content)))
        data.extend(repack.md5(content))
        data.extend(struct.pack("<I", 0))
    return bytes(data)


class IndexTests(unittest.TestCase):
    def test_update_only_size_and_digest(self):
        assets = {"assets/a.scn": b"first", "assets/b.res": b"second"}
        original = make_index(assets)
        entries = repack.parse_index(original)
        changed = repack.update_index(original, entries, {"assets/a.scn": b"smaller"})
        updated = repack.parse_index(changed)
        self.assertEqual(updated["assets/a.scn"].size, 7)
        self.assertEqual(updated["assets/a.scn"].digest, repack.md5(b"smaller"))
        self.assertEqual(updated["assets/b.res"], entries["assets/b.res"])
        start = entries["assets/a.scn"].fields_at + 8
        self.assertEqual(changed[:start], original[:start])
        self.assertEqual(changed[start + 24:], original[start + 24:])

    def test_rejects_invalid_index(self):
        original = make_index({"assets/a.scn": b"a"})
        for damaged in (b"", b"BAD!" + original[4:], original[:-1], original + b"x"):
            with self.subTest(length=len(damaged)), self.assertRaises(ValueError):
                repack.parse_index(damaged)

    def test_signature_filter(self):
        for name in ("META-INF/MANIFEST.MF", "meta-inf/A.sf", "META-INF/A.RSA", "META-INF/SIG-X"):
            self.assertTrue(repack.is_signature(name))
        for name in ("META-INF/NOTICE.txt", "META-INF/services/a", "assets/A.SF"):
            self.assertFalse(repack.is_signature(name))


@unittest.skipIf(repack.zstd is None, "zstandard is not installed")
class ResourceTests(unittest.TestCase):
    def test_round_trip_and_raw_resource_untouched(self):
        payload = b"a resource payload" * 100
        for size in (1, len(payload), len(payload) + 1):
            self.assertEqual(repack.decode_rscc(repack.encode_rscc(payload, size, 1)), payload)
        raw = b"RSRC" + payload
        self.assertIs(repack.compact_resource(raw), raw)
        resource = repack.encode_rscc(payload, 64, 1)
        compacted = repack.compact_resource(resource)
        self.assertLess(len(compacted), len(resource))
        self.assertEqual(repack.decode_rscc(compacted), payload)

    def test_repack_updates_index_and_keeps_other_metadata(self):
        payload = b"scene content" * 1000
        assets = {
            "assets/a.scn": repack.encode_rscc(payload, 64, 1),
            "assets/b.res": b"RSRCraw absolute offsets",
            "assets/t.ctex": b"texture" * 1000,
        }
        with tempfile.TemporaryDirectory() as temp:
            source, output = Path(temp) / "in.apk", Path(temp) / "out.apk"
            with zipfile.ZipFile(source, "w", zipfile.ZIP_STORED) as archive:
                archive.writestr(repack.INDEX_NAME, make_index(assets))
                for name, content in assets.items():
                    archive.writestr(name, content)
                archive.writestr("META-INF/TEST.SF", b"signature")
                archive.writestr("META-INF/NOTICE.txt", b"keep")
                archive.writestr("lib/arm64-v8a/libtest.so", b"native")
            self.assertEqual(repack.repack(source, output), (1, 1))
            self.assertEqual(repack.validate_apk(output), 3)
            with zipfile.ZipFile(output) as archive:
                self.assertNotIn("META-INF/TEST.SF", archive.namelist())
                self.assertEqual(archive.read("META-INF/NOTICE.txt"), b"keep")
                self.assertEqual(archive.read("assets/b.res"), assets["assets/b.res"])
                self.assertEqual(repack.decode_rscc(archive.read("assets/a.scn")), payload)
                self.assertEqual(archive.getinfo("assets/t.ctex").compress_type, zipfile.ZIP_DEFLATED)
                native = archive.getinfo("lib/arm64-v8a/libtest.so")
                with output.open("rb") as stream:
                    stream.seek(native.header_offset + 26)
                    name_len, extra_len = struct.unpack("<HH", stream.read(4))
                self.assertEqual((native.header_offset + 30 + name_len + extra_len) % 16384, 0)
            with self.assertRaises(FileExistsError):
                repack.repack(source, output)

    def test_failed_validation_removes_only_new_output(self):
        with tempfile.TemporaryDirectory() as temp:
            source, output = Path(temp) / "in.apk", Path(temp) / "out.apk"
            with zipfile.ZipFile(source, "w") as archive:
                archive.writestr(repack.INDEX_NAME, make_index({"assets/a.res": b"original"}))
                archive.writestr("assets/a.res", b"tampered")
            with self.assertRaises(ValueError):
                repack.repack(source, output)
            self.assertTrue(source.exists())
            self.assertFalse(output.exists())


if __name__ == "__main__":
    unittest.main()
