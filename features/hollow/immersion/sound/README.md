# Meadow sound library

`songbook.gd` returns cached, dry `AudioStreamWAV` one-shots. Instantiate it once and call `wave(id, variant)`. Unknown IDs return `null` and variants wrap, including negative indices. The caller owns playback, spatial placement, gain, pitch and bus routing.

| ID | Variants | Use |
| --- | --- | --- |
| `wren` | 3 | Short slurred calls, including a descending burble |
| `answer` | 3 | Lower, airy replies |
| `flutter` | 2 | Soft, short wing movements |
| `reed` | 2 | Aperiodic dry grass swishes |
| `cricket` | 2 | Broken, pulsing night calls |

The original sounds are mono, 24 kHz, signed 16-bit PCM. Run `python make_clips.py` from this folder to regenerate the WAVs with Python 3 alone. Keep the Godot WAV import compression disabled to preserve the PCM. These files contain no loops or playback logic.
