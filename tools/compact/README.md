# Chibi Compact for Android

This optional ARM64 debug build installs as `com.strawberryhollow.chibi.compact` with its own saves. It uses the regular Android preset in a temporary copy. Normal builds keep their existing assets and package name.

## Build on Windows

Use Git with LFS files checked out, Python 3.12, Godot 4.8 stable with matching export templates, JDK 17 and an Android SDK configured in Godot (platform 36, command-line tools and Build Tools 36.1.0). Use your existing Android debug keystore. From the project root in PowerShell, with the Godot console executable on PATH and ANDROID_HOME set, run

```powershell
python -m pip install zstandard==0.26.0
python tools/compact/build.py --godot (Get-Command Godot_v4.8-stable_win64_console.exe).Source --build-tools "$env:ANDROID_HOME/build-tools/36.1.0" --keystore "$env:APPDATA/Godot/keystores/debug.keystore"
```

The signer uses the standard Android debug credentials. For custom debug credentials set `GODOT_ANDROID_KEYSTORE_DEBUG_USER` and `GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD` in your environment. Keep keys outside the checkout.

The builder copies current files listed by `git ls-files`, including local edits. Stage any new required files first. Allow several GB of scratch space. It replaces `builds/android-compact/Chibi-Compact.apk` only after checking signatures, alignment, ZIP checksums and the ARM64 engine. Check the printed size against the 300,000,000-byte trial target as content changes.

## Maintain and verify

- Recheck `exclude.txt` when adding scenes, catalog entries or dynamic loads. The list covers 126 specific source paths at bda5b84. Update the count guard in `prepare.py` when revising the list.
- Keep the map lists in `convert.gd` and `prepare.py` in sync. Conversion checks decoded format, pixels and generated mipmaps for 14 lossless WebPs. Bark's normal map stays PNG. The compact feature selects these maps and pads synthesized opening loops beyond their playback endpoints for the Android mixer.
- The repacker round-trips already compressed RSCC resources, updates the sparse index and checks each indexed asset. Raw RSRC offsets must remain intact. Selected texture entries use ZIP Deflate.
- Run `python -m unittest discover -s tools/compact`. Install the signed APK on a test device, open Play, select the intro in the Atlas and play through the ride into Act I. Check woodland textures, audio, the return to the Atlas and Android logs. Repeat this smoke test after engine or asset changes.
