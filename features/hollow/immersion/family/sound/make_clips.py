"""Render the young wren's original, dry calls and landings.

Run with Python 3 and no additional packages. Output is mono, signed 16-bit,
24 kHz PCM. All timings and voiced envelopes match young_sound.gd.
"""
from array import array
from pathlib import Path
import math
import random
import sys
import wave

RATE = 24000
TAU = math.tau
# Each note is (start, duration, pitch start, pitch end, strength).
NOTES = [
    [(.012, .16, 1710, 2070, .78), (.225, .19, 2020, 1760, 1.0)],
    [(.018, .23, 1830, 2130, 1.0)],
    [(.012, .14, 1700, 1970, .82), (.205, .16, 1950, 2170, 1.0),
     (.415, .14, 2080, 1840, .68)],
]


def smooth(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3.0 - 2.0 * x)


def throat(u, i):
    return (smooth(u / .16) * (1.0 - smooth((u - .58) / .42))
            * (.84 + .16 * math.sin(TAU * (u * (2.2 + .23 * i) + .08))))


def peep(variant):
    rng = random.Random(3091 + variant * 127)
    notes = NOTES[variant]
    size = round((notes[-1][0] + notes[-1][1] + .045) * RATE)
    samples = [0.0] * size
    for i, (start, duration, f0, f1, strength) in enumerate(notes):
        phase = rng.random() * TAU
        breath = 0.0
        for k in range(round(duration * RATE)):
            u = k / (duration * RATE)
            # A little unsteady ascent and a softer, downward finish.
            pitch = f0 + (f1 - f0) * smooth(u)
            pitch += 29 * math.sin(TAU * (2.7 * u + .11 * i)) * math.sin(math.pi * u)
            phase += TAU * pitch / RATE
            x = rng.uniform(-1.0, 1.0)
            breath += .19 * (x - breath)
            voice = (math.sin(phase) + .12 * math.sin(2 * phase + .3)
                     + .018 * math.sin(3 * phase + .7))
            value = (voice + .13 * (x - breath)) * throat(u, i) * strength
            at = round(start * RATE) + k
            if at < size:
                samples[at] += value
    return samples


def hop(variant):
    rng = random.Random(7103 + variant * 41)
    seconds = .235 if variant == 0 else .185
    low = middle = phase = 0.0
    samples = []
    for k in range(round(seconds * RATE)):
        t = k / RATE
        x = rng.uniform(-1.0, 1.0)
        low += .055 * (x - low)
        middle += .26 * (x - middle)
        if variant == 0:
            # A brief moss cushion, with a few irregular fibre contacts.
            envelope = smooth(t / .008) * math.exp(-t / .047)
            grain = sum(math.exp(-((t - c) / .006) ** 2)
                        for c in (.025, .061, .097))
            value = (low * .85 + (middle - low) * .34) * envelope
            value += .11 * grain * (middle - low)
        else:
            # A short woody toe tap followed by a very light brushing tail.
            envelope = smooth(t / .0025) * math.exp(-t / .020)
            phase += TAU * (410 + 75 * math.exp(-t / .013)) / RATE
            value = .36 * math.sin(phase) * envelope
            value += (middle - low) * envelope * .36
            value += .11 * (middle - low) * smooth(t / .012) * math.exp(-t / .038)
        value *= 1.0 - smooth((t - seconds * .82) / (seconds * .18))
        samples.append(value)
    return samples


def pcm(samples, target_peak):
    # Remove residual DC without introducing a click at either end.
    weights = [smooth(i / 100) * smooth((len(samples) - 1 - i) / 100)
               for i in range(len(samples))]
    dc = sum(samples) / sum(weights)
    samples = [v - dc * w for v, w in zip(samples, weights)]
    peak = max(abs(v) for v in samples)
    data = array('h', (round(v / peak * target_peak * 32767) for v in samples))
    if sys.byteorder != 'little':
        data.byteswap()
    return data.tobytes()


def main():
    for kind, count, render, level in [('peep', 3, peep, .40), ('hop', 2, hop, .29)]:
        for variant in range(count):
            path = Path(__file__).with_name('%s_%d.wav' % (kind, variant))
            with wave.open(str(path), 'wb') as output:
                output.setnchannels(1)
                output.setsampwidth(2)
                output.setframerate(RATE)
                output.writeframes(pcm(render(variant), level))


if __name__ == '__main__':
    main()
