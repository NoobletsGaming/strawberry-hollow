# Seasonal foley

These eight original one-shots are mono, 24 kHz, signed 16-bit PCM. Run `python make_clips.py` to reproduce them with the Python standard library. Use disabled WAV import compression to retain the original samples.

The two variants of each gesture are a strand settling into moss, a dry leaf shivering, a soft seed pod impact and rattle, and a hollow stem bending. `leafbook.gd` loads and caches them on request. Playback, positioning and gain belong to the caller.
