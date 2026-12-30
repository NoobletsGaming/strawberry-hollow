# Android APK builds

The Android and All targets and release CI use compact packaging by default. The signed ARM64 debug APK at `builds/android/Chibi.apk` keeps the regular package ID `com.strawberryhollow.chibi` and the version from the Android preset. CI stamps that version before staging. Updates require the same signing certificate as the installed app.

## Build on Windows

Use Git with LFS files checked out, Python 3.12, Godot 4.8 stable with matching export templates, JDK 17 and the Android SDK with platform 36, command-line tools and Build Tools 36.1.0. Set `ANDROID_HOME` to your SDK and configure Godot to use the same SDK and Java installation.

From the project root in PowerShell, install the Python dependency once and build with the Godot console executable on PATH.

```powershell
python -m pip install zstandard==0.26.0
$engine = (Get-Command Godot_v4.8-stable_win64_console.exe).Source
.\tools\build.ps1 -Target Android -GodotPath $engine
```

The default local key is `%APPDATA%/Godot/keystores/debug.keystore`. To use a custom debug key, set `GODOT_ANDROID_KEYSTORE_DEBUG_PATH`, `GODOT_ANDROID_KEYSTORE_DEBUG_USER` and `GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD` in the environment. Keep keys outside the checkout.

The builder copies current files listed by `git ls-files`, including local edits. Stage new required files first. Allow several GB of scratch space. The build verifies signatures, alignment, packaged assets and the ARM64 engine before publication. Check the printed size against the 300,000,000-byte target as content changes. Direct Godot exports bypass these steps and default to `builds/android-raw/Chibi.apk`.

## Separate trial app

For an independent install with its own saves, run `python tools/compact/build.py --godot $engine --trial`. This produces `builds/android-compact/Chibi-Compact.apk` with the package ID `com.strawberryhollow.chibi.compact`.

## Maintain and verify

- Recheck `exclude.txt` when adding scenes, catalog entries or dynamic loads. Keep the exact source exclusions in the Windows Desktop preset in sync. Desktop retains its original PNG textures. The list covers 126 specific source paths at bda5b84. Update the count guard in `prepare.py` when revising the list.
- Keep the map lists in `convert.gd` and `prepare.py` in sync. Conversion checks decoded format, pixels and generated mipmaps for 14 lossless WebPs. Bark's normal map stays PNG. The compact feature selects these maps and pads synthesized opening loops beyond their playback endpoints for the Android mixer.
- The repacker round-trips already compressed RSCC resources, updates the sparse index and checks each indexed asset. Raw RSRC offsets must remain intact. Selected texture entries use ZIP Deflate.
- Run `python -m unittest discover -s tools/compact`. Install the signed APK on a test device, open Play, select the intro in the Atlas and play through the ride into Act I. Check woodland textures, audio, the return to the Atlas and Android logs. Repeat this smoke test after engine or asset changes.
