# Water sounds

The original 24 kHz mono 16-bit PCM files are rendered by `python make_clips.py` using only Python's standard library. No recorded source or musical material is used.

| ID | Variant 0 | Variant 1 |
| --- | --- | --- |
| `current` | 12 s tumbling flow | 14 s shallower flow |
| `ring` | Small pool plip and short ripples | Longer, softer ripple sequence |
| `rush` | Short wet reed brush | Longer wet reed brush |

Import `current_0.wav` and `current_1.wav` with compression disabled and forward looping from frame 0 through the full file. The generator uses an 850 ms equal-power crossfade at the wrap. Import `ring` and `rush` with looping disabled and compression disabled. The library only loads and caches streams. The caller owns positional players, bus routing, gain, distance and fades.

The sandboxed test checks the import settings, sample levels, distinct variants, one-shot ends and loop discontinuity against typical sample-to-sample changes.
