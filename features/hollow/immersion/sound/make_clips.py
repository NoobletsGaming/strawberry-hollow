"""Render the original meadow calls to PCM. Python 3 standard library only.

Run from anywhere. The generated WAVs are 24 kHz, mono, signed 16-bit PCM.
"""
from array import array
from pathlib import Path
import math
import random
import sys
import wave

RATE = 24000
TAU = 2 * math.pi


def smooth(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def birds(kind, variant):
    rng = random.Random(109 + variant * 83 + (0 if kind == 'wren' else 500))
    # Short, asymmetrical glides, with a shared upturned introductory note.
    phrases = {
        'wren': [
            [(0.015,.12,2050,2650),(.15,.10,2530,2150),(.29,.19,2200,3150),(.51,.10,2870,2480),(.65,.20,2480,2960)],
            [(.012,.19,2920,2150),(.22,.15,2300,1720),(.39,.10,1880,1590)],
            [(0.018,.12,2070,2650),(.16,.13,2460,2170),(.32,.15,2300,2880),(.51,.11,2760,3100),(.65,.10,3040,2750),(.78,.22,2690,2320)],
        ],
        'answer': [
            [(.018,.16,1550,1940),(.21,.17,1820,2070)],
            [(.012,.17,1620,2030),(.22,.14,1850,2130),(.39,.11,2060,1930)],
            [(.015,.18,1580,2070),(.23,.14,1830,2210),(.40,.13,2030,2240)],
        ],
    }
    notes = phrases[kind][variant]
    n = int((notes[-1][0] + notes[-1][1] + .055) * RATE)
    out = [0.0] * n
    for j, (start, dur, f0, f1) in enumerate(notes):
        phase = rng.random() * TAU
        noise_lp = 0.0
        for k in range(int(dur * RATE)):
            u = k / (dur * RATE)
            t = k / RATE
            # Uneven pitch bend and a fine flutter keep the whistle from sounding keyed.
            pitch = f0 + (f1 - f0) * smooth(u)
            if kind == 'wren':
                pitch *= .88
            trill = 65 if kind == 'wren' else 26
            pitch += trill * math.sin(TAU * (u * (3.7 + .55*j))) * math.sin(math.pi*u)
            if kind == 'wren' and variant == 1:
                pitch += 95 * math.sin(TAU * u * 5.3) * math.sin(math.pi*u)
            phase += TAU * pitch / RATE
            env = smooth(u / .13) * (1 - smooth((u - .57) / .43))
            env *= .80 + .20 * math.sin(TAU * (u * (3.1 + .33*j) + .1))
            noise = rng.uniform(-1, 1)
            noise_lp += .27 * (noise - noise_lp)
            tone = math.sin(phase) + .21 * math.sin(phase * 2 + .25) + .045 * math.sin(phase * 3)
            breath = .17 if kind == 'answer' else .065
            value = env * (tone + breath * (noise - noise_lp))
            ix = int(start * RATE) + k
            if ix < n:
                out[ix] += value
    return out


def texture(kind, variant):
    rng = random.Random(830 + variant * 147 + {'flutter': 0, 'reed': 30, 'cricket': 60}[kind])
    seconds = {'flutter': [.32,.40], 'reed': [1.65,1.95], 'cricket': [.86,1.08]}[kind][variant]
    low = mid = 0.0
    carrier = 0.0
    out = []
    for i in range(int(seconds * RATE)):
        t = i / RATE
        u = t / seconds
        x = rng.uniform(-1, 1)
        low += .065 * (x - low)
        mid += .40 * (x - mid)
        grain = (mid - low) * .75 + low * .60
        if kind == 'flutter':
            env = 0.0
            for centre in ([.19,.49,.75] if variant == 0 else [.15,.39,.64,.83]):
                env += math.exp(-((u - centre) / .085) ** 2)
            # Filter away sharp buzz while retaining the soft rush of each wing.
            value = (mid - low) * env * .55 + low * env * .55
        elif kind == 'reed':
            # Uneven sweeps and a few sparse stalk contacts, with no loop seam.
            swell = .50 * math.sin(math.pi*u) ** 1.5
            swell *= .70 + .30 * math.sin(TAU * (u * (1.65 + .17*variant) + .1))
            flick = 0.0
            for c in ([.23,.48,.51,.78] if variant == 0 else [.18,.39,.65,.70,.83]):
                flick += math.exp(-((u-c) / .009) ** 2)
            value = grain * swell + (x - mid) * flick * .085
        else:
            # Two broken bouts of stridulation, never a continuous tone.
            gate = 0.0
            for c in ([.23,.64] if variant == 0 else [.18,.49,.79]):
                gate += math.exp(-((u-c) / .115) ** 4)
            pulse = (.5 + .5 * math.sin(TAU * (t * (34 + 3*variant)))) ** 3
            carrier += TAU * (3050 + 115*variant + 22*math.sin(t*18)) / RATE
            value = gate * pulse * (math.sin(carrier) * .55 + (mid-low) * .025)
        out.append(value * smooth(u / .035) * (1 - smooth((u-.93) / .07)))
    return out


def pcm(values):
    # Remove the tiny finite-buffer DC component with an edge-weighted correction.
    weights = [smooth(i / 100) * smooth((len(values)-1-i) / 100) for i in range(len(values))]
    dc = sum(values) / sum(weights)
    values = [v - dc * w for v, w in zip(values, weights)]
    peak = max(abs(v) for v in values)
    data = array('h', (round(v / peak * 0.44 * 32767) for v in values))
    if sys.byteorder != 'little':
        data.byteswap()
    return data.tobytes()


def main():
    for kind, count in [('wren',3),('answer',3),('flutter',2),('reed',2),('cricket',2)]:
        for variant in range(count):
            values = birds(kind, variant) if kind in ('wren','answer') else texture(kind, variant)
            path = Path(__file__).with_name('%s_%d.wav' % (kind, variant))
            with wave.open(str(path), 'wb') as output:
                output.setnchannels(1)
                output.setsampwidth(2)
                output.setframerate(RATE)
                output.writeframes(pcm(values))


if __name__ == '__main__':
    main()
