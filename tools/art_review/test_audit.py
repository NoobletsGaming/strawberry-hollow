"""Offline tests. All credential and HTTP operations are mocked."""
import concurrent.futures
import contextlib
import io
import json
import os
import struct
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

import audit


def png(width=2, height=2, extras=()):
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    # Oversize tests need only the header, as validation stops there.
    raw = (b"\0" + b"\x88\x99\xaa" * min(width, 8)) * min(height, 8)
    return (audit.PNG_SIGNATURE + audit._chunk(b"IHDR", header)
            + b"".join(audit._chunk(k, v) for k, v in extras)
            + audit._chunk(b"IDAT", audit.zlib.compress(raw))
            + audit._chunk(b"IEND", b""))


class AuditTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.dir = Path(self.tmp.name)
        self.ref = self.dir / "private-reference.png"
        self.cap = self.dir / "private-capture.png"
        self.out = self.dir / "report.md"
        self.ledger = self.dir / "state" / "usage.json"
        self.ref.write_bytes(png(extras=[(b"tEXt", b"private filename")]))
        self.cap.write_bytes(png())

    def args(self, *extra):
        return ["--reference", str(self.ref), "--capture", str(self.cap),
                "--output", str(self.out), *extra]

    def test_preview_never_reads_key_or_sends_or_writes(self):
        with patch.object(audit, "keychain_key", side_effect=AssertionError), \
             patch.object(audit, "send_request", side_effect=AssertionError), \
             patch.object(audit, "reserve_send", side_effect=AssertionError), \
             patch.object(audit, "ledger_path", side_effect=AssertionError), \
             contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(audit.main(self.args()), 0)
        self.assertIn("Preview only", output.getvalue())
        self.assertNotIn(str(self.dir), output.getvalue())
        self.assertFalse(self.out.exists())
        self.assertFalse(self.ledger.exists())

    def test_png_sanitization_and_payload(self):
        images = audit.select_images([self.ref], [self.cap])
        self.assertEqual(images[0][1], (2, 2))
        self.assertNotIn(b"private filename", images[0][0])
        body = audit.payload_for(images, 1)
        self.assertEqual(body["model"], audit.MODEL)
        self.assertFalse(body["store"])
        self.assertEqual(body["tools"], [])
        self.assertEqual(body["max_output_tokens"], 2500)
        content = body["input"][0]["content"]
        self.assertEqual([v["type"] for v in content], ["input_text", "input_image", "input_image"])
        self.assertNotIn(self.ref.name, json.dumps(body))
        self.assertTrue(content[1]["image_url"].startswith("data:image/png;base64,"))

    def test_invalid_images_and_counts(self):
        for data in [b"not PNG", png(2049, 1), png(1, 2049), png()[:-1],
                     png(extras=[(b"tRNS", b"private")]),
                     png()[:-5] + b"xxxxx"]:
            with self.subTest(data=data[:16]):
                self.ref.write_bytes(data)
                with self.assertRaises(audit.AuditError):
                    audit.select_images([self.ref], [self.cap])
        for refs, caps in [([], [self.cap]), ([self.cap], []), ([self.cap] * 6, [self.cap])]:
            with self.assertRaises(audit.AuditError):
                audit.select_images(refs, caps)
        with self.assertRaises(audit.AuditError):
            audit.png_bytes(self.dir / "missing")

    def test_ledger_is_locked_persistent_and_bounded(self):
        def attempt(_):
            try:
                return audit.reserve_send(self.ledger)
            except audit.AuditError:
                return None
        with concurrent.futures.ThreadPoolExecutor(max_workers=12) as pool:
            results = list(pool.map(attempt, range(60)))
        self.assertEqual(sorted(v for v in results if v is not None), list(range(1, 34)))
        self.assertEqual(json.loads(self.ledger.read_text())["reservations"], 33)
        self.assertEqual(self.ledger.stat().st_mode & 0o077, 0)
        with self.assertRaises(audit.AuditError):
            audit.reserve_send(self.ledger)

    def test_corrupt_or_public_ledger_fails_closed(self):
        self.ledger.parent.mkdir()
        self.ledger.write_text("{broken")
        self.ledger.chmod(0o600)
        with self.assertRaises(audit.AuditError):
            audit.reserve_send(self.ledger)
        self.ledger.write_text('{"reservations": 0}')
        self.ledger.chmod(0o644)
        with self.assertRaises(audit.AuditError):
            audit.reserve_send(self.ledger)

    def test_output_never_overwrites(self):
        self.out.write_text("existing")
        with patch.object(audit, "keychain_key", side_effect=AssertionError):
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(audit.main(self.args("--send")), 1)
        self.assertEqual(self.out.read_text(), "existing")
        with self.assertRaises(audit.AuditError):
            audit.write_report(self.out, "replacement")
        with self.assertRaises(audit.AuditError):
            audit.check_output("relative.md")

    def test_live_path_mocked_and_private(self):
        result = {"output": [{"type": "message", "content": [
            {"type": "output_text", "text": "Review"}]}],
            "usage": {"input_tokens": 1000, "output_tokens": 100}}
        with patch.object(audit, "keychain_key", return_value="fake-secret") as key, \
             patch.object(audit, "ledger_path", return_value=self.ledger), \
             patch.object(audit, "send_request", return_value=result) as send, \
             contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(audit.main(self.args("--send")), 0)
        key.assert_called_once()
        send.assert_called_once()
        self.assertNotIn("fake-secret", output.getvalue())
        self.assertEqual(self.out.stat().st_mode & 0o077, 0)
        self.assertIn("$0.002800", self.out.read_text())
        self.assertEqual(json.loads(self.ledger.read_text())["reservations"], 1)

    def test_failure_keeps_reservation_and_hides_error(self):
        opener = MagicMock()
        opener.open.side_effect = OSError("fake-secret and private path")
        with patch.object(audit, "keychain_key", return_value="fake-secret"), \
             patch.object(audit, "ledger_path", return_value=self.ledger), \
             patch.object(audit.urllib.request, "build_opener", return_value=opener), \
             contextlib.redirect_stderr(io.StringIO()) as error:
            self.assertEqual(audit.main(self.args("--send")), 1)
        self.assertNotIn("fake-secret", error.getvalue())
        self.assertFalse(self.out.exists())
        self.assertEqual(json.loads(self.ledger.read_text())["reservations"], 1)
        opener.open.assert_called_once()

    def test_auth_failure_displays_only_status_and_does_not_retry(self):
        opener = MagicMock()
        opener.open.side_effect = audit.urllib.error.HTTPError(
            audit.ENDPOINT, 401, "private", {}, io.BytesIO(b"fake-secret"))
        with patch.object(audit.urllib.request, "build_opener", return_value=opener):
            with self.assertRaises(audit.AuditError) as error:
                audit.send_request({}, "fake-secret")
        self.assertEqual(str(error.exception), "HTTP 401. Local reservation retained.")
        opener.open.assert_called_once()

    def test_keychain_is_only_called_through_fixed_command(self):
        result = subprocess.CompletedProcess([], 0, stdout=b"fake-secret\n", stderr=b"")
        with patch.object(audit.subprocess, "run", return_value=result) as run:
            self.assertEqual(audit.keychain_key(), "fake-secret")
        command = run.call_args.args[0]
        self.assertEqual(command[0:3], ["/usr/bin/security", "find-generic-password", "-a"])
        self.assertEqual(command[-3:], ["-s", audit.KEYCHAIN_SERVICE, "-w"])
        self.assertIsNone(audit.NoRedirect().redirect_request(None, None, 302, "", {}, "https://other"))

    def test_malformed_response_is_safe(self):
        for result in [{}, {"output": None}, {"output": [{"type": "message", "content": None}]}]:
            with self.assertRaises(audit.AuditError):
                audit.report_text(result)


if __name__ == "__main__":
    unittest.main()
