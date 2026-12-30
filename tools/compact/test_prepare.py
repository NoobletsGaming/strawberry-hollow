"""Tests for Android compact preparation, discovery and APK checks."""

import hashlib
import io
from contextlib import redirect_stdout
from pathlib import Path, PurePosixPath
import re
import shutil
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch
import zipfile

import build
import prepare
import repack
from test_repack import make_index


class SharedExclusionsTest(unittest.TestCase):
    def test_windows_trims_the_reviewed_android_assets_only(self):
        config = (build.ROOT / "export_presets.cfg").read_text(encoding="utf-8")
        windows = config.split("[preset.0.options]", 1)[0]
        self.assertIn('platform="Windows Desktop"', windows)
        filters = prepare.get_setting(windows, "exclude_filter").split(",")
        self.assertEqual([item for item in filters if "*" not in item], prepare.load_exclusions())
        self.assertFalse(set(filters).intersection(prepare.REPLACED_PNGS))


def make_stage(stage):
    shutil.copyfile(build.ROOT / "project.godot", stage / "project.godot")
    config = (build.ROOT / "export_presets.cfg").read_text(encoding="utf-8")
    config = re.sub(r"(?m)^version/code=\d+", 'version/code=123', config, count=1)
    if re.search(r'(?m)^version/name=', config):
        config = re.sub(r'(?m)^version/name=[^\r\n]*', 'version/name="1.2.3+build.123"', config, count=1)
    else:
        config = config.replace('version/code=123', 'version/code=123\nversion/name="1.2.3+build.123"', 1)
    (stage / "export_presets.cfg").write_text(config, encoding="utf-8")
    (stage / ".compact-stage").touch()
    for name in [*prepare.load_exclusions(), *prepare.REPLACED_PNGS]:
        path = stage / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.touch()
    for name in prepare.REPLACED_PNGS:
        webp = (stage / name).with_suffix(".webp")
        webp.touch()
        Path(str(webp) + ".import").write_text('[remap]\nimporter="keep"\n', encoding="utf-8")
    return config


def android_section(config):
    return config.split("[preset.1]", 1)[1].split("[preset.2]", 1)[0]


class PrepareTests(unittest.TestCase):
    def test_regular_preserves_identity_and_stamped_version(self):
        with tempfile.TemporaryDirectory() as folder:
            stage = Path(folder).resolve()
            original = make_stage(stage)
            prepare.prepare(stage)
            prepared = (stage / "export_presets.cfg").read_text(encoding="utf-8")
            android = android_section(prepared)
            self.assertIn('custom_features="compact"', android)
            self.assertIn('package/unique_name="com.strawberryhollow.chibi"', android)
            self.assertNotIn('package/name="Chibi Compact"', android)
            self.assertIn('version/code=123', android)
            self.assertIn('version/name="1.2.3+build.123"', android)
            for name in [*prepare.load_exclusions(), *prepare.REPLACED_PNGS]:
                self.assertIn(name, android)
            self.assertEqual(original.split("[preset.1]", 1)[0], prepared.split("[preset.1]", 1)[0])
            self.assertEqual(original.split("[preset.2]", 1)[1], prepared.split("[preset.2]", 1)[1])
            prepare.prepare(stage)
            self.assertEqual(prepared, (stage / "export_presets.cfg").read_text(encoding="utf-8"))

    def test_trial_changes_only_identity_and_keeps_version(self):
        with tempfile.TemporaryDirectory() as folder:
            stage = Path(folder).resolve()
            make_stage(stage)
            prepare.prepare(stage, trial=True)
            android = android_section((stage / "export_presets.cfg").read_text(encoding="utf-8"))
            self.assertIn('package/unique_name="com.strawberryhollow.chibi.compact"', android)
            self.assertIn('package/name="Chibi Compact"', android)
            self.assertIn('version/code=123', android)
            self.assertIn('version/name="1.2.3+build.123"', android)

    def test_marker_and_converted_texture_are_required(self):
        with tempfile.TemporaryDirectory() as folder:
            stage = Path(folder).resolve()
            original = make_stage(stage)
            (stage / ".compact-stage").unlink()
            with self.assertRaises(ValueError):
                prepare.prepare(stage)
            (stage / ".compact-stage").touch()
            (stage / prepare.REPLACED_PNGS[0]).with_suffix(".webp").unlink()
            with self.assertRaises(ValueError):
                prepare.prepare(stage)
            self.assertEqual(original, (stage / "export_presets.cfg").read_text(encoding="utf-8"))


class DiscoveryTests(unittest.TestCase):
    def test_highest_stable_tools_and_explicit_failures(self):
        with tempfile.TemporaryDirectory() as folder:
            sdk = Path(folder) / "Android/Sdk"
            for version in ("9.0.0", "35.0.0", "36.1.0", "37.0.0-rc1"):
                tools = sdk / "build-tools" / version
                tools.mkdir(parents=True)
                for name in build.tool_names():
                    (tools / name).touch()
            chosen = build.resolve_build_tools(environ={"LOCALAPPDATA": folder})
            self.assertEqual(chosen.name, "36.1.0")
            self.assertEqual(build.resolve_build_tools(chosen, {}), chosen)
            with self.assertRaises(FileNotFoundError):
                build.resolve_build_tools(environ={"ANDROID_HOME": str(sdk / "missing"),
                                                   "ANDROID_SDK_ROOT": str(sdk)})
            (chosen / build.tool_names()[0]).unlink()
            with self.assertRaises(FileNotFoundError):
                build.resolve_build_tools(environ={"ANDROID_SDK_ROOT": str(sdk)})

    def test_keystore_precedence_and_signing_environment(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            default = root / "Godot/keystores/debug.keystore"
            default.parent.mkdir(parents=True)
            default.touch()
            supplied = root / "ci.keystore"
            supplied.touch()
            prefix = build.SIGNING_PREFIX
            env = {"APPDATA": folder, prefix + "PATH": str(supplied),
                   prefix + "USER": "ci-alias", prefix + "PASSWORD": "ci-password",
                   prefix + "CERT_SHA256": "a" * 64}
            self.assertEqual(build.resolve_keystore(environ=env), supplied.resolve())
            self.assertEqual(build.resolve_keystore(default, env), default.resolve())
            self.assertEqual(build.resolve_keystore(environ={"APPDATA": folder}), default.resolve())
            signed = build.signing_environment(supplied.resolve(), env)
            self.assertEqual(signed[prefix + "USER"], "ci-alias")
            self.assertEqual(signed[prefix + "PASSWORD"], "ci-password")
            self.assertEqual(signed[prefix + "CERT_SHA256"], "a" * 64)
            with self.assertRaises(FileNotFoundError):
                build.resolve_keystore(root / "missing", env)


class AssetVerificationTests(unittest.TestCase):
    def test_required_images_and_exclusions(self):
        images = {
            "assets/" + str(PurePosixPath(name).with_suffix(".webp")): b"RIFF\x04\x00\x00\x00WEBP"
            for name in prepare.REPLACED_PNGS
        }
        bark = "assets/" + prepare.TEXTURE_ROOT + "/surfaces/bark_N.png"
        images[bark] = b"\x89PNG\r\n\x1a\n"
        excluded = prepare.load_exclusions()[0]
        imported = ("assets/.godot/imported/" + PurePosixPath(excluded).name + "-"
                    + hashlib.md5(("res://" + excluded).encode()).hexdigest() + ".scn")
        with tempfile.TemporaryDirectory() as folder:
            apk = Path(folder) / "test.apk"

            def write_apk(assets, extra=None):
                with zipfile.ZipFile(apk, "w") as archive:
                    archive.writestr(repack.INDEX_NAME, make_index(assets))
                    for name, data in {**assets, **(extra or {})}.items():
                        archive.writestr(name, data)

            write_apk(images)
            build.verify_compact_assets(apk)
            for extra in ({"assets/" + excluded: b"raw"}, {imported: b"imported"}):
                write_apk(images, extra)
                with self.assertRaises(ValueError):
                    build.verify_compact_assets(apk)
            write_apk({name: data for name, data in images.items() if name != bark})
            with self.assertRaises(ValueError):
                build.verify_compact_assets(apk)
            write_apk({**images, bark: b"bad"})
            with self.assertRaises(ValueError):
                build.verify_compact_assets(apk)


class SignerVerificationTests(unittest.TestCase):
    def test_accepts_both_apksigner_digest_formats(self):
        digest = "a1" * 32
        env = {build.SIGNING_PREFIX + "CERT_SHA256": digest}
        for label in ("V3.0 Signer: certificate SHA-256 digest",
                      "Signer #1 certificate SHA-256 digest"):
            with self.subTest(label=label):
                result = SimpleNamespace(stdout=f"Verifies\n{label}: {digest}\n")
                with patch.object(build, "run", return_value=result) as run, redirect_stdout(io.StringIO()):
                    build.verify_signer("apksigner", "test.apk", env)
                run.assert_called_once_with("apksigner", "verify", "--verbose", "--print-certs",
                                            "test.apk", env=env, capture_output=True,
                                            text=True, errors="replace")

    def test_rejects_missing_or_mismatched_digest(self):
        env = {build.SIGNING_PREFIX + "CERT_SHA256": "a1" * 32}
        for output in ("Verifies\n", "Signer #1 certificate SHA-256 digest: " + "b2" * 32,
                       "V3.0 Signer: certificate SHA-256 digest: " + "b2" * 32):
            with self.subTest(output=output):
                with patch.object(build, "run", return_value=SimpleNamespace(stdout=output)), \
                        redirect_stdout(io.StringIO()), self.assertRaises(ValueError):
                    build.verify_signer("apksigner", "test.apk", env)


if __name__ == "__main__":
    unittest.main()
