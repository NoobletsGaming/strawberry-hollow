"""Repack a Godot 4 sparse Android APK into an unsigned, smaller APK.

Requires zstandard 0.26 or compatible. Run ``python repack.py input.apk output.apk``.
The destination must not exist. Sign the resulting APK separately before installation.
"""

import argparse
import copy
import hashlib
import shutil
import struct
import zipfile
import zlib
from dataclasses import dataclass
from pathlib import Path, PurePosixPath

try:
    import zstandard as zstd
except ImportError:
    zstd = None


INDEX_NAME = "assets/assets.sparsepck"
MIB = 1024 * 1024


def md5(data):
    return hashlib.md5(data).digest()


@dataclass(frozen=True)
class IndexEntry:
    size: int
    digest: bytes
    fields_at: int


def parse_index(data):
    """Read the v4 sparse pack index, retaining the locations of mutable fields."""
    if len(data) < 36 or data[:4] != b"GDPC" or struct.unpack_from("<I", data, 4)[0] != 4:
        raise ValueError("Expected a Godot v4 sparse pack")
    cursor = struct.unpack_from("<Q", data, 32)[0]
    if cursor < 36 or cursor + 4 > len(data):
        raise ValueError("Invalid sparse pack index offset")
    count = struct.unpack_from("<I", data, cursor)[0]
    cursor += 4
    entries = {}
    for _ in range(count):
        if cursor + 4 > len(data):
            raise ValueError("Truncated sparse pack path length")
        size = struct.unpack_from("<I", data, cursor)[0]
        cursor += 4
        if not size or size % 4 or cursor + size + 36 > len(data):
            raise ValueError("Invalid sparse pack entry length")
        padded = data[cursor:cursor + size]
        cursor += size
        path, _, padding = padded.partition(b"\0")
        if any(padding):
            raise ValueError("Invalid sparse pack path padding")
        name = path.decode("utf-8")
        parts = PurePosixPath(name)
        if not name or parts.is_absolute() or ".." in parts.parts or "\\" in name:
            raise ValueError(f"Invalid sparse pack path {name!r}")
        apk_name = "assets/" + name
        if apk_name in entries:
            raise ValueError(f"Duplicate sparse pack path {name!r}")
        _, length = struct.unpack_from("<QQ", data, cursor)
        digest = bytes(data[cursor + 16:cursor + 32])
        entries[apk_name] = IndexEntry(length, digest, cursor)
        cursor += 36
    if cursor != len(data):
        raise ValueError("Unexpected bytes after sparse pack index")
    return entries


def update_index(data, entries, replacements):
    updated = bytearray(data)
    for name, replacement in replacements.items():
        entry = entries[name]
        struct.pack_into("<Q", updated, entry.fields_at + 8, len(replacement))
        updated[entry.fields_at + 16:entry.fields_at + 32] = md5(replacement)
    return bytes(updated)


def decode_rscc(data):
    if zstd is None:
        raise RuntimeError("Install zstandard with python -m pip install zstandard")
    if len(data) < 24 or data[:4] != b"RSCC" or data[-4:] != b"RSCC":
        raise ValueError("Invalid RSCC header or footer")
    mode, block_size, length = struct.unpack_from("<III", data, 4)
    if mode != 2 or not block_size:
        raise ValueError(f"Unsupported RSCC compression mode {mode}")
    count = length // block_size + 1
    offset = 16 + 4 * count
    if offset + 4 > len(data):
        raise ValueError("Truncated RSCC block table")
    sizes = struct.unpack_from(f"<{count}I", data, 16)
    if offset + sum(sizes) + 4 != len(data):
        raise ValueError("RSCC block sizes do not match the resource")
    decoder = zstd.ZstdDecompressor()
    blocks = []
    for i, size in enumerate(sizes):
        expected = min(block_size, length - i * block_size)
        block = decoder.decompress(data[offset:offset + size], max_output_size=max(1, expected))
        if len(block) != expected:
            raise ValueError("Incorrect RSCC block length")
        blocks.append(block)
        offset += size
    return b"".join(blocks)


def encode_rscc(payload, block_size, level):
    if zstd is None:
        raise RuntimeError("Install zstandard with python -m pip install zstandard")
    if block_size <= 0 or len(payload) > 0xFFFFFFFF:
        raise ValueError("Invalid RSCC block size or payload length")
    encoder = zstd.ZstdCompressor(level=level)
    blocks = [encoder.compress(payload[i * block_size:(i + 1) * block_size])
              for i in range(len(payload) // block_size + 1)]
    header = struct.pack("<4sIII", b"RSCC", 2, block_size, len(payload))
    table = struct.pack(f"<{len(blocks)}I", *(len(block) for block in blocks))
    return header + table + b"".join(blocks) + b"RSCC"


def compact_resource(original):
    """Leave raw RSRC untouched because its internal offsets are absolute."""
    if not original.startswith(b"RSCC"):
        return original
    payload = decode_rscc(original)
    block_size, level = (4 * MIB, 21) if len(payload) <= 4 * MIB else (8 * MIB, 19)
    candidate = encode_rscc(payload, block_size, level)
    if decode_rscc(candidate) != payload:
        raise ValueError("RSCC round-trip failed")
    return candidate if len(candidate) < len(original) else original


def is_signature(name):
    parts = name.upper().split("/")
    if len(parts) != 2 or parts[0] != "META-INF":
        return False
    base = parts[1]
    return (base == "MANIFEST.MF" or base.startswith("SIG-")
            or base.endswith((".SF", ".RSA", ".DSA", ".EC")))


def deflate_size(data):
    encoder = zlib.compressobj(9, zlib.DEFLATED, -15)
    return len(encoder.compress(data) + encoder.flush())


def unique_infos(archive):
    infos = {}
    for info in archive.infolist():
        if info.filename in infos:
            raise ValueError(f"Duplicate APK entry {info.filename!r}")
        if info.flag_bits & 1:
            raise ValueError(f"Encrypted APK entry {info.filename!r}")
        infos[info.filename] = info
    return infos


def validate_apk(path):
    """Check ZIP CRCs and every indexed asset's size and MD5."""
    with zipfile.ZipFile(path) as archive:
        infos = unique_infos(archive)
        entries = parse_index(archive.read(INDEX_NAME))
        for name, entry in entries.items():
            if name not in infos or infos[name].file_size != entry.size:
                raise ValueError(f"Missing or incorrectly sized indexed asset {name!r}")
        for name, info in infos.items():
            digest = hashlib.md5() if name in entries else None
            with archive.open(info) as stream:
                for chunk in iter(lambda: stream.read(MIB), b""):
                    if digest is not None:
                        digest.update(chunk)
            if digest is not None and digest.digest() != entries[name].digest:
                raise ValueError(f"Incorrect MD5 for indexed asset {name!r}")
    return len(entries)


def align_stored(info, position):
    """Align stored ZIP data to 4 bytes, or native libraries to 16 KiB."""
    if info.compress_type != zipfile.ZIP_STORED or info.is_dir():
        return
    alignment = 16384 if info.filename.lower().endswith(".so") else 4
    base = position + 30 + len(info.filename.encode("utf-8")) + len(info.extra)
    if base % alignment:
        padding = -(base + 6) % alignment
        info.extra += struct.pack("<HHH", 0xD935, padding + 2, alignment) + bytes(padding)


def repack(source, destination):
    source, destination = Path(source), Path(destination)
    if source.resolve() == destination.resolve():
        raise ValueError("Input and output must differ")
    if destination.exists():
        raise FileExistsError(f"Output already exists: {destination}")

    with zipfile.ZipFile(source) as archive:
        infos = unique_infos(archive)
        index_data = archive.read(INDEX_NAME)
        entries = parse_index(index_data)
        replacements = {}
        deflated = set()
        for name, info in infos.items():
            if name.lower().endswith((".scn", ".res")):
                with archive.open(info) as stream:
                    magic = stream.read(4)
                if magic != b"RSCC":
                    continue
                if name not in entries:
                    raise ValueError(f"RSCC resource is absent from sparse index: {name!r}")
                original = archive.read(info)
                entry = entries[name]
                if len(original) != entry.size or md5(original) != entry.digest:
                    raise ValueError(f"Invalid original resource index entry: {name!r}")
                candidate = compact_resource(original)
                if candidate is not original:
                    replacements[name] = candidate
            elif name.lower().endswith(".ctex"):
                data = archive.read(info)
                if deflate_size(data) < info.compress_size:
                    deflated.add(name)

        updated_index = update_index(index_data, entries, replacements)
        created = False
        try:
            with destination.open("xb") as output:
                created = True
                with zipfile.ZipFile(output, "w", allowZip64=True) as result:
                    result.comment = archive.comment
                    for name, original_info in infos.items():
                        if is_signature(name):
                            continue
                        info = copy.copy(original_info)
                        if name in deflated:
                            info.compress_type = zipfile.ZIP_DEFLATED
                            info._compresslevel = 9
                        align_stored(info, output.tell())
                        with result.open(info, "w") as target:
                            if name == INDEX_NAME:
                                target.write(updated_index)
                            elif name in replacements:
                                target.write(replacements[name])
                            else:
                                with archive.open(original_info) as original:
                                    shutil.copyfileobj(original, target, MIB)
            validate_apk(destination)
        except BaseException:
            if created:
                destination.unlink(missing_ok=True)
            raise
    return len(replacements), len(deflated)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    try:
        resources, textures = repack(args.input, args.output)
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile) as error:
        parser.exit(1, f"Repack failed: {error}\n")
    print(f"Wrote unsigned APK with {resources} smaller resources and {textures} deflated textures")


if __name__ == "__main__":
    main()
