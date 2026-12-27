"""Build and verify the compact Android APK in a disposable project copy."""

import argparse
import errno
import hashlib
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

import prepare
import repack

ROOT = Path(__file__).resolve().parents[2]
TOOLS = ROOT / "tools/compact"
BUILD_ROOT = ROOT / "builds"
OUTPUT = BUILD_ROOT / "android/Chibi.apk"
TRIAL_OUTPUT = BUILD_ROOT / "android-compact/Chibi-Compact.apk"
SIGNING_PREFIX = "GODOT_ANDROID_KEYSTORE_DEBUG_"


def run(*args, **kwargs):
    return subprocess.run(list(map(str, args)), check=True, **kwargs)


def tool_names():
    return ("apksigner.bat", "zipalign.exe") if os.name == "nt" else ("apksigner", "zipalign")


def resolve_build_tools(override=None, environ=None):
    env = os.environ if environ is None else environ
    if override is not None:
        directory = Path(override).expanduser().resolve()
    else:
        sdk = env.get("ANDROID_HOME") or env.get("ANDROID_SDK_ROOT")
        if sdk:
            sdk = Path(sdk).expanduser()
        elif env.get("LOCALAPPDATA"):
            sdk = Path(env["LOCALAPPDATA"]) / "Android/Sdk"
        elif env.get("USERPROFILE"):
            sdk = Path(env["USERPROFILE"]) / "AppData/Local/Android/Sdk"
        else:
            raise FileNotFoundError("Set ANDROID_HOME or ANDROID_SDK_ROOT, or pass --build-tools")
        versions = sdk / "build-tools"
        if not versions.is_dir():
            raise FileNotFoundError(f"Android build-tools directory not found: {versions}")
        stable = [
            path for path in versions.iterdir()
            if path.is_dir() and re.fullmatch(r"\d+(?:\.\d+)+", path.name)
        ]
        if not stable:
            raise FileNotFoundError(f"No stable Android build-tools versions in {versions}")
        directory = max(stable, key=lambda path: tuple(map(int, path.name.split(".")))).resolve()
    for name in tool_names():
        if not (directory / name).is_file():
            raise FileNotFoundError(f"Missing Android build tool: {directory / name}")
    return directory


def resolve_keystore(override=None, environ=None):
    env = os.environ if environ is None else environ
    if override is not None:
        key = Path(override)
    elif env.get(SIGNING_PREFIX + "PATH"):
        key = Path(env[SIGNING_PREFIX + "PATH"])
    elif env.get("APPDATA"):
        key = Path(env["APPDATA"]) / "Godot/keystores/debug.keystore"
    else:
        raise FileNotFoundError("Set GODOT_ANDROID_KEYSTORE_DEBUG_PATH or pass --keystore")
    key = key.expanduser().resolve()
    if not key.is_file():
        raise FileNotFoundError(f"Android debug keystore not found: {key}")
    return key


def signing_environment(key, environ=None):
    env = dict(os.environ if environ is None else environ)
    env[SIGNING_PREFIX + "PATH"] = str(key)
    env.setdefault(SIGNING_PREFIX + "USER", "androiddebugkey")
    env.setdefault(SIGNING_PREFIX + "PASSWORD", "android")
    if not env[SIGNING_PREFIX + "USER"]:
        raise ValueError("The Android debug key alias must not be empty")
    return env


def stage_project(game):
    # Copy tracked files as they are on disk, including the stamped preset.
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


def verify_compact_assets(apk):
    with zipfile.ZipFile(apk) as archive:
        names = set(repack.unique_infos(archive))
        indexed = repack.parse_index(archive.read(repack.INDEX_NAME))
        for source in [*prepare.load_exclusions(), *prepare.REPLACED_PNGS]:
            raw = "assets/" + source
            digest = hashlib.md5(("res://" + source).encode("utf-8")).hexdigest()
            imported = "assets/.godot/imported/" + PurePosixPath(source).name + "-" + digest + "."
            if raw in names or raw + ".import" in names or any(name.startswith(imported) for name in names):
                raise ValueError(f"Excluded asset is present in APK: {source}")
        required = [
            ("assets/" + str(PurePosixPath(source).with_suffix(".webp")), b"WEBP")
            for source in prepare.REPLACED_PNGS
        ]
        required.append(("assets/" + prepare.TEXTURE_ROOT + "/surfaces/bark_N.png", b"PNG"))
        for name, kind in required:
            if name not in names or name not in indexed:
                raise ValueError(f"Required compact asset missing from APK: {name}")
            with archive.open(name) as stream:
                header = stream.read(12)
            valid = (header[:4] == b"RIFF" and header[8:12] == b"WEBP") if kind == b"WEBP" \
                else header[:8] == b"\x89PNG\r\n\x1a\n"
            if not valid:
                raise ValueError(f"Incorrect image format in APK: {name}")


def verify_signer(signer, apk, env):
    result = run(signer, "verify", "--verbose", "--print-certs", apk, env=env,
                 capture_output=True, text=True, errors="replace")
    print(result.stdout, end="")
    expected = env.get(SIGNING_PREFIX + "CERT_SHA256")
    if expected:
        match = re.search(r"(?im)^(?:Signer #1|V\d+(?:\.\d+)? Signer:) certificate SHA-256 digest:\s*([\da-f:]+)\s*$", result.stdout)
        if not match or match.group(1).replace(":", "").lower() != expected.replace(":", "").lower():
            raise ValueError("APK signer does not match GODOT_ANDROID_KEYSTORE_DEBUG_CERT_SHA256")


def publish(final, output):
    output.parent.mkdir(parents=True, exist_ok=True)
    try:
        final.replace(output)
    except OSError as error:
        if error.errno != errno.EXDEV:
            raise
        temporary = None
        try:
            with tempfile.NamedTemporaryFile(dir=output.parent, prefix=".compact-", suffix=".apk",
                                             delete=False) as stream:
                temporary = Path(stream.name)
                with final.open("rb") as source:
                    shutil.copyfileobj(source, stream)
            temporary.replace(output)
        finally:
            if temporary is not None:
                temporary.unlink(missing_ok=True)


def build(engine, tools, key, output, trial=False):
    if repack.zstd is None:
        raise RuntimeError("Install zstandard==0.26.0 in the Python used to build the APK")
    signer, align = (tools / name for name in tool_names())
    for path in (engine, signer, align, key):
        if not path.is_file():
            raise FileNotFoundError(path)
    BUILD_ROOT.mkdir(parents=True, exist_ok=True)
    (BUILD_ROOT / ".gdignore").touch(exist_ok=True)
    env = signing_environment(key)
    # Keep project paths short even when the caller's output path is deeply nested.
    with tempfile.TemporaryDirectory(dir=BUILD_ROOT, prefix="compact-") as folder:
        work = Path(folder)
        game = work / "game"
        stage_project(game)
        env["STAGED_GAME_PATH"] = str(game)
        godot = [engine, "--headless", "--path", game]
        run(*godot, "--editor", "--import", "--quit", env=env)
        run(*godot, "--script", "res://tools/launch.gd", "--", "--",
            "--headless", "--script", "res://tools/compact/convert.gd", env=env)
        run(sys.executable, TOOLS / "prepare.py", game, *(["--trial"] if trial else []), env=env)
        base, raw, aligned, final = (work / (name + ".apk") for name in
                                     ("base", "raw", "aligned", "compact"))
        run(*godot, "--export-debug", "Android", base, env=env)
        run(sys.executable, TOOLS / "repack.py", base, raw, env=env)
        run(align, "-P", "16", "4", raw, aligned, env=env)
        run(signer, "sign", "--ks", key, "--ks-key-alias", env[SIGNING_PREFIX + "USER"],
            "--ks-pass", "env:" + SIGNING_PREFIX + "PASSWORD", "--out", final, aligned, env=env)
        verify_signer(signer, final, env)
        run(align, "-c", "-P", "16", "4", final, env=env)
        repack.validate_apk(final)
        verify_compact_assets(final)
        with zipfile.ZipFile(final) as archive:
            if "lib/arm64-v8a/libgodot_android.so" not in archive.namelist():
                raise ValueError("Missing ARM64 Godot runtime")
        publish(final, output)
    print(f"Built {output} ({output.stat().st_size:,} bytes)")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True, help="Godot editor executable")
    parser.add_argument("--build-tools", type=Path, help="Android build-tools version directory")
    parser.add_argument("--keystore", type=Path, help="Android debug keystore")
    parser.add_argument("--output", type=Path, help="Destination APK")
    parser.add_argument("--trial", action="store_true", help="Use the side-by-side trial package")
    args = parser.parse_args()
    engine = args.godot.expanduser().resolve()
    output = (args.output or (TRIAL_OUTPUT if args.trial else OUTPUT)).expanduser().resolve()
    if output.suffix.lower() != ".apk":
        parser.error("--output must name an APK")
    try:
        tools = resolve_build_tools(args.build_tools)
        key = resolve_keystore(args.keystore)
        build(engine, tools, key, output, args.trial)
    except (OSError, ValueError, RuntimeError, subprocess.CalledProcessError, zipfile.BadZipFile) as error:
        parser.exit(1, f"Compact build failed: {error}\n")


if __name__ == "__main__":
    main()
