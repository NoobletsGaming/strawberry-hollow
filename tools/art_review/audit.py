#!/usr/bin/env python3
"""Compare selected local PNGs using an explicitly authorized vision request."""
import argparse
import base64
import fcntl
import http.client
import json
import os
import pwd
import stat
import struct
import subprocess
import sys
import urllib.error
import urllib.request
import zlib
from decimal import Decimal
from pathlib import Path

ENDPOINT = "https://api.openai.com/v1/responses"
MODEL = "gpt-4.1-2025-04-14"
MAX_IMAGES = 6
MAX_DIMENSION = 2048
MAX_FILE_BYTES = 40 * 1024 * 1024
RESERVATION_CENTS = 15
CEILING_CENTS = 500
MAX_RESPONSE_BYTES = 8 * 1024 * 1024
KEYCHAIN_SERVICE = "Strawberry Hollow Art API"
PROMPT = """Review the game captures against the supplied approved character references.
References precede captures in the order supplied. For Chibi, the everyday
turnaround is reference 1, the approved face is C (sapphire eyes and soft jaw),
and the approved hair shape is B with layered strands, rear length B1 and
compact proportions B from study 007. Reference 2 is the face sheet and
reference 3 the hair-shapes sheet when present. Other sheet variants provide
context only. Preserve the approved silhouette and design.

Assess facial softness and expression, visible hair strands and silhouette,
physical garment construction and folds, and flat-looking rendering. Separate
probable mesh, rig, pose and camera differences from lighting and material
differences. State uncertainty when a view cannot establish the cause. Give
specific visible evidence for each capture, prioritize actionable fidelity
issues, and suggest small checks or corrections that preserve the design.
Do not redesign the character. Return a concise Markdown review."""
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


class AuditError(Exception):
    """An error safe to display without paths, API messages, or credentials."""


def _chunk(kind, data):
    return (struct.pack(">I", len(data)) + kind + data
            + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff))


def png_bytes(path):
    """Validate a bounded PNG and remove metadata before any upload."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
        with os.fdopen(fd, "rb") as source:
            if not stat.S_ISREG(os.fstat(source.fileno()).st_mode):
                raise AuditError("Image must be a regular local file.")
            data = source.read(MAX_FILE_BYTES + 1)
    except OSError:
        raise AuditError("Cannot read a selected image.") from None
    if len(data) > MAX_FILE_BYTES or not data.startswith(PNG_SIGNATURE):
        raise AuditError("Image must be a PNG within the file size limit.")
    pos = 8
    kept = []
    compressed = bytearray()
    header = None
    ended = False
    saw_data = False
    data_ended = False
    palette = False
    palette_entries = 0
    transparency = False
    while pos < len(data):
        if pos + 12 > len(data):
            raise AuditError("Invalid PNG structure.")
        length = struct.unpack_from(">I", data, pos)[0]
        kind = data[pos + 4:pos + 8]
        end = pos + 12 + length
        if end > len(data):
            raise AuditError("Invalid PNG structure.")
        body = data[pos + 8:pos + 8 + length]
        crc = struct.unpack_from(">I", data, pos + 8 + length)[0]
        if zlib.crc32(kind + body) & 0xffffffff != crc:
            raise AuditError("Invalid PNG checksum.")
        if header is None and kind != b"IHDR":
            raise AuditError("Invalid PNG header.")
        if kind == b"IHDR":
            if header is not None or length != 13:
                raise AuditError("Invalid PNG header.")
            width, height, depth, color, comp, filt, interlace = struct.unpack(">IIBBBBB", body)
            valid = {0: (1, 2, 4, 8, 16), 2: (8, 16), 3: (1, 2, 4, 8),
                     4: (8, 16), 6: (8, 16)}
            if (not 1 <= width <= MAX_DIMENSION or not 1 <= height <= MAX_DIMENSION
                    or depth not in valid.get(color, ()) or comp or filt
                    or interlace not in (0, 1)):
                raise AuditError("Unsupported PNG or dimensions exceed 2048.")
            header = width, height, depth, color, interlace
        elif kind == b"IDAT":
            if data_ended or (header[3] == 3 and not palette):
                raise AuditError("Invalid PNG image data.")
            saw_data = True
            compressed.extend(body)
        elif kind == b"IEND":
            if length or not saw_data or end != len(data):
                raise AuditError("Invalid PNG ending.")
            ended = True
        else:
            if saw_data:
                data_ended = True
            if kind == b"PLTE":
                if (saw_data or palette or header[3] in (0, 4) or not length
                        or length % 3 or length > 768):
                    raise AuditError("Invalid PNG palette.")
                palette = True
                palette_entries = length // 3
                if header[3] == 3 and palette_entries > 2 ** header[2]:
                    raise AuditError("Invalid PNG palette.")
            elif kind == b"tRNS":
                color = header[3]
                valid_length = ((color == 0 and length == 2)
                                or (color == 2 and length == 6)
                                or (color == 3 and palette and 1 <= length <= palette_entries))
                if saw_data or transparency or not valid_length:
                    raise AuditError("Invalid PNG transparency.")
                transparency = True
            elif not kind or not (kind[0] & 32):
                raise AuditError("Unsupported PNG chunk.")
        if kind in (b"IHDR", b"PLTE", b"tRNS", b"IDAT", b"IEND"):
            kept.append(_chunk(kind, body))
        pos = end
        if ended:
            break
    if not ended:
        raise AuditError("Incomplete PNG.")
    width, height, depth, color, interlace = header
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[color]
    passes = [(0, 0, 1, 1)] if not interlace else [
        (0, 0, 8, 8), (4, 0, 8, 8), (0, 4, 4, 8), (2, 0, 4, 4),
        (0, 2, 2, 4), (1, 0, 2, 2), (0, 1, 1, 2)]
    rows = []
    for x, y, dx, dy in passes:
        w = max(0, (width - x + dx - 1) // dx)
        h = max(0, (height - y + dy - 1) // dy)
        if w and h:
            rows.extend([1 + (w * channels * depth + 7) // 8] * h)
    expected = sum(rows)
    try:
        decoder = zlib.decompressobj()
        raw = decoder.decompress(compressed, expected + 1)
    except zlib.error:
        raise AuditError("Invalid compressed PNG data.") from None
    if len(raw) != expected or not decoder.eof or decoder.unused_data:
        raise AuditError("Invalid PNG scanlines.")
    offset = 0
    for length in rows:
        if raw[offset] > 4:
            raise AuditError("Invalid PNG filter.")
        offset += length
    return PNG_SIGNATURE + b"".join(kept), (width, height)


def select_images(references, captures):
    if not references or not captures or len(references) + len(captures) > MAX_IMAGES:
        raise AuditError("Select at least one reference and one capture, up to six images total.")
    return [png_bytes(p) for p in [*references, *captures]]


def payload_for(images, reference_count):
    content = [{"type": "input_text", "text": PROMPT + (
        f" There are {reference_count} reference images followed by "
        f"{len(images) - reference_count} capture images.")}]
    for data, _ in images:
        encoded = base64.b64encode(data).decode("ascii")
        content.append({"type": "input_image", "image_url": "data:image/png;base64," + encoded,
                        "detail": "high"})
    return {"model": MODEL, "input": [{"role": "user", "content": content}],
            "store": False, "max_output_tokens": 2500, "tools": []}


def keychain_key():
    try:
        account = pwd.getpwuid(os.getuid()).pw_name
        result = subprocess.run(
            ["/usr/bin/security", "find-generic-password", "-a", account,
             "-s", KEYCHAIN_SERVICE, "-w"], capture_output=True, timeout=15, check=False)
    except (OSError, subprocess.SubprocessError, KeyError):
        raise AuditError("Keychain lookup failed.") from None
    if result.returncode:
        raise AuditError("Keychain lookup failed.")
    try:
        key = result.stdout.decode("utf-8").strip()
    except UnicodeError:
        raise AuditError("Keychain lookup failed.") from None
    if not key or any(ord(c) < 33 or ord(c) > 126 for c in key):
        raise AuditError("Keychain returned an invalid credential.")
    return key


def ledger_path():
    return (Path.home() / "Library" / "Application Support" / "Strawberry Hollow"
            / "art-review" / "usage.json")


def reserve_send(path):
    """Reserve before sending. Failed or ambiguous requests retain the reservation."""
    path = Path(path)
    try:
        path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        fd = os.open(path, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "r+", encoding="utf-8") as ledger:
            fcntl.flock(ledger.fileno(), fcntl.LOCK_EX)
            info = os.fstat(ledger.fileno())
            if not stat.S_ISREG(info.st_mode) or info.st_mode & 0o077:
                raise AuditError("Usage ledger must be a private regular file.")
            raw = ledger.read(4097)
            if len(raw) > 4096:
                raise AuditError("Usage ledger is invalid.")
            if raw:
                try:
                    record = json.loads(raw)
                    count = record["reservations"]
                    if type(count) is not int or count < 0 or set(record) != {"reservations"}:
                        raise ValueError
                except (ValueError, TypeError, KeyError):
                    raise AuditError("Usage ledger is invalid.") from None
            else:
                count = 0
            if (count + 1) * RESERVATION_CENTS > CEILING_CENTS:
                raise AuditError("Local usage ceiling reached.")
            count += 1
            ledger.seek(0)
            ledger.write(json.dumps({"reservations": count}) + "\n")
            ledger.truncate()
            ledger.flush()
            os.fsync(ledger.fileno())
            return count
    except AuditError:
        raise
    except OSError:
        raise AuditError("Cannot update the local usage ledger.") from None


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def send_request(payload, key):
    request = urllib.request.Request(
        ENDPOINT, data=json.dumps(payload).encode("utf-8"), method="POST",
        headers={"Authorization": "Bearer " + key, "Content-Type": "application/json"})
    opener = urllib.request.build_opener(NoRedirect())
    try:
        with opener.open(request, timeout=120) as response:
            body = response.read(MAX_RESPONSE_BYTES + 1)
        if len(body) > MAX_RESPONSE_BYTES:
            raise AuditError("API response exceeded the size limit.")
        result = json.loads(body)
        if not isinstance(result, dict) or result.get("status") != "completed":
            raise AuditError("API did not complete the review.")
        return result
    except AuditError:
        raise
    except urllib.error.HTTPError as error:
        raise AuditError(f"HTTP {int(error.code)}. Local reservation retained.") from None
    except (OSError, ValueError, urllib.error.URLError, http.client.HTTPException,
            RecursionError) as error:
        # Do not print exception messages, HTTP bodies, URLs or request headers.
        reason = type(getattr(error, "reason", error)).__name__
        raise AuditError(f"API request failed ({reason}). Local reservation retained.") from None


def report_text(result):
    texts = []
    output = result.get("output")
    if not isinstance(output, list):
        raise AuditError("API returned no review text.")
    for item in output:
        if not isinstance(item, dict) or item.get("type") != "message":
            continue
        content = item.get("content")
        if not isinstance(content, list):
            continue
        for part in content:
            if isinstance(part, dict) and part.get("type") == "output_text":
                text = part.get("text")
                if isinstance(text, str) and text.strip():
                    texts.append(text.strip())
    if not texts:
        raise AuditError("API returned no review text.")
    usage = result.get("usage", {})
    incoming = usage.get("input_tokens") if isinstance(usage, dict) else None
    outgoing = usage.get("output_tokens") if isinstance(usage, dict) else None
    estimate = "Unavailable"
    if type(incoming) is int and type(outgoing) is int and incoming >= 0 and outgoing >= 0:
        cost = (Decimal(incoming) * 2 + Decimal(outgoing) * 8) / Decimal(1_000_000)
        estimate = f"${cost:.6f} ({incoming} input and {outgoing} output tokens)"
    return ("# Character fidelity audit\n\n" + "\n\n".join(texts)
            + "\n\n## Usage\n\nLocal estimate at $2/$8 per million tokens "
            + "(not account billing)\n\n" + estimate + "\n")


def check_output(path):
    path = Path(path)
    if not path.is_absolute() or not path.parent.is_dir() or os.path.lexists(path):
        raise AuditError("Output must be an absolute, new file in an existing directory.")
    return path


def write_report(path, report):
    try:
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as out:
            out.write(report)
    except OSError:
        raise AuditError("Cannot create the new private report.") from None


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--reference", action="append", required=True, metavar="PNG")
    parser.add_argument("--capture", action="append", required=True, metavar="PNG")
    parser.add_argument("--output", required=True, metavar="/ABSOLUTE/REPORT.md")
    parser.add_argument("--send", action="store_true", help="Authorize one paid API request")
    args = parser.parse_args(argv)
    try:
        output = check_output(args.output)
        images = select_images(args.reference, args.capture)
        if not args.send:
            dimensions = ", ".join(f"{w}x{h}" for _, (w, h) in images)
            print(f"Preview only. {len(args.reference)} references, {len(args.capture)} captures.")
            print(f"PNG dimensions in order: {dimensions}")
            print(f"Model {MODEL}. One send reserves $0.15 from the $5 local ceiling.")
            print("No credentials, network requests, ledger changes or report writes.")
            return 0
        payload = payload_for(images, len(args.reference))
        key = keychain_key()
        reserve_send(ledger_path())
        result = send_request(payload, key)
        del key
        write_report(output, report_text(result))
        print("Private report created. The local reservation is retained.")
        return 0
    except AuditError as error:
        print(f"Audit failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
