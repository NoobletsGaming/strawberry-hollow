"""Build the side-by-side Android test app in a disposable project copy."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]
TOOLS = ROOT / "tools/compact"
OUTPUT = ROOT / "builds/android-compact/Chibi-Compact.apk"


def run(*args, **kwargs):
    subprocess.run(list(map(str, args)), check=True, **kwargs)


def stage_project(game):
    # Use the files on disk, including edits, but never copy caches, keys or APKs.
    files = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT)
    for name in os.fsdecode(files).split("\0"):
        if not name:
            continue
        source = ROOT / name
        if source.is_symlink() or not source.is_file():
            raise ValueError(f"Expected a regular tracked file: {name}")
        dest = game / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, dest)
    (game / ".compact-stage").touch()


def build(engine, tools, key):
    signer = tools / ("apksigner.bat" if os.name == "nt" else "apksigner")
    align = tools / ("zipalign.exe" if os.name == "nt" else "zipalign")
    for path in (engine, signer, align, key):
        if not path.is_file():
            raise FileNotFoundError(path)
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    (ROOT / "builds/.gdignore").touch()
    # Same volume for atomic replacement of the last successful build.
    with tempfile.TemporaryDirectory(dir=OUTPUT.parent) as folder:
        work = Path(folder)
        game = work / "game"
        stage_project(game)
        godot = [engine, "--headless", "--path", game]
        env = dict(os.environ, STAGED_GAME_PATH=str(game))
        run(*godot, "--editor", "--import", "--quit", env=env)
        run(*godot, "--script", "res://tools/launch.gd", "--", "--",
            "--headless", "--script", "res://tools/compact/convert.gd", env=env)
        run(sys.executable, TOOLS / "prepare.py", game, env=env)
        base, raw, aligned, final = (work / (name + ".apk") for name in
                                     ("base", "raw", "aligned", "compact"))
        run(*godot, "--export-debug", "Android", base, env=env)
        run(sys.executable, TOOLS / "repack.py", base, raw)
        run(align, "-P", "16", "4", raw, aligned)
        signing_env = os.environ.copy()
        signing_env.setdefault("GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD", "android")
        run(signer, "sign", "--ks", key, "--ks-key-alias",
            os.environ.get("GODOT_ANDROID_KEYSTORE_DEBUG_USER", "androiddebugkey"),
            "--ks-pass", "env:GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD",
            "--out", final, aligned, env=signing_env)
        run(signer, "verify", "--verbose", final)
        run(align, "-c", "-P", "16", "4", final)
        with zipfile.ZipFile(final) as archive:
            bad = archive.testzip()
            if bad:
                raise ValueError(f"Bad ZIP checksum: {bad}")
            if "lib/arm64-v8a/libgodot_android.so" not in archive.namelist():
                raise ValueError("Missing ARM64 Godot runtime")
        final.replace(OUTPUT)
    print(f"Built {OUTPUT} ({OUTPUT.stat().st_size:,} bytes)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--build-tools", type=Path, required=True)
    parser.add_argument("--keystore", type=Path, required=True, help="Local debug keystore")
    args = parser.parse_args()
    build(args.godot.resolve(), args.build_tools.resolve(), args.keystore.resolve())
