# Young wren sounds

`young_sound.gd` caches dry, mono 24 kHz signed 16-bit PCM one-shots. The caller owns placement, timing, gain and pitch. Unknown kinds return `null` and variants wrap.

| Kind | Variants | Duration | Use |
| --- | --- | --- | --- |
| `peep` | 0–2 | 0.46, 0.293, 0.6 s | A pair of uncertain notes, one rising note, or a three-note reply |
| `hop` | 0–1 | 0.235, 0.185 s | Moss cushion or soft wood contact |

`throat(variant, seconds)` gives the voiced envelope of the matching `peep` clip. Advance seconds by playback pitch and return to rest after the phrase. `make_clips.py` regenerates the WAVs using Python 3 alone. Import with compression and looping disabled.
