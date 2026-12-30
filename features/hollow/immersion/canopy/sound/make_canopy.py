"""Render an original seamless woodland canopy bed using Python 3 alone.

The noises, filters, drifting envelopes and scattered leaf movements are all
periodic over the full bed. No source recording is used to create the audio.
Pass --reference PATH to compare measurements with an existing PCM WAV.
"""
from array import array
import argparse
import cmath
import math
from pathlib import Path
import random
import sys
import wave

RATE = 24000
SECONDS = 36
N = RATE * SECONDS
SEED = 481926
TARGET_RMS = 10 ** (-30.0 / 20)
MAX_PEAK = 10 ** (-12.0 / 20)
OUT = Path(__file__).with_name("canopy.wav")


def smooth(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3.0 - 2.0 * x)


def lowpass(samples, cutoff):
    """One pole with its initial state taken from the end of the period."""
    a = 1.0 - math.exp(-2.0 * math.pi * cutoff / RATE)
    state = 0.0
    # At the lowest cutoff, this is over 200 time constants.
    for x in samples[-8192:]:
        state += a * (x - state)
    result = array('f')
    for x in samples:
        state += a * (x - state)
        result.append(state)
    return result


def band_noise(rng, low, high):
    """Two high-pass and two low-pass stages, closed around the loop."""
    noise = array('f', (rng.uniform(-1.0, 1.0) for _ in range(N)))
    for _ in range(2):
        below = lowpass(noise, low)
        noise = array('f', (x - y for x, y in zip(noise, below)))
    noise = lowpass(lowpass(noise, high), high)
    gain = math.sqrt(sum(x * x for x in noise) / N)
    return array('f', (x / gain for x in noise))


def drift(rng, min_gap, max_gap):
    """Aperiodic smooth variation with a continuous, unmarked loop seam."""
    knots = [(0.0, rng.uniform(0.0, 1.0))]
    while True:
        at = knots[-1][0] + rng.uniform(min_gap, max_gap)
        if at >= SECONDS:
            break
        knots.append((at, rng.uniform(0.0, 1.0)))
    knots.append((float(SECONDS), knots[0][1]))
    offset = rng.randrange(N)
    curve = array('f', [0.0]) * N
    for (t0, v0), (t1, v1) in zip(knots, knots[1:]):
        start, stop = round(t0 * RATE), round(t1 * RATE)
        for i in range(start, stop):
            u = smooth((i - start) / (stop - start))
            curve[(i + offset) % N] = v0 + (v1 - v0) * u
    return curve


def stroke(envelope, start, seconds, strength, skew):
    """A soft leaf sweep, including when it crosses the loop boundary."""
    frames = max(2, round(seconds * RATE))
    first = round(start * RATE)
    for i in range(frames):
        u = i / (frames - 1)
        shape = smooth(u / skew) if u < skew else 1.0 - smooth((u - skew) / (1.0 - skew))
        envelope[(first + i) % N] += strength * shape


def leaf_movements(rng):
    """Unequal groups of little brushes, with quiet space between groups."""
    shape = array('f', [0.0]) * N
    # Irregular cluster intervals prevent the bed from breathing in waves.
    at = rng.uniform(-1.0, 0.0)
    while at < SECONDS - 1.0:
        length = rng.uniform(.25, 1.15)
        strength = rng.uniform(.20, .68)
        stroke(shape, at, length, strength, rng.uniform(.15, .47))
        for _ in range(rng.choice((0, 0, 1, 1, 2, 3))):
            stroke(shape, at + rng.uniform(.08, .82) * length,
                   rng.uniform(.075, .34), strength * rng.uniform(.18, .49),
                   rng.uniform(.18, .55))
        at += length + rng.uniform(.08, 1.30)
    return shape


def leaf_contacts(rng):
    """Occasional small dry contacts, softened and grouped irregularly."""
    shape = array('f', [0.0]) * N
    at = rng.uniform(-.2, .6)
    while at < SECONDS:
        strength = rng.uniform(.045, .13)
        for j in range(rng.choice((1, 1, 2, 2, 3))):
            stroke(shape, at, rng.uniform(.019, .065), strength * rng.uniform(.65, 1.0),
                   rng.uniform(.16, .38))
            at += rng.uniform(.04, .14)
        at += rng.uniform(.7, 3.8)
    return shape


def render():
    rng = random.Random(SEED)
    # The distant field is warm and broad, without sub-bass or bright hiss.
    air = band_noise(rng, 105.0, 320.0)
    bough = band_noise(rng, 170.0, 680.0)
    leaf = band_noise(rng, 350.0, 1320.0)
    under = band_noise(rng, 210.0, 760.0)
    slow = drift(rng, 2.6, 6.3)
    middle = drift(rng, .9, 3.4)
    bough_drift = drift(rng, 1.8, 4.8)
    near = drift(rng, .74, 2.7)
    strokes = leaf_movements(rng)
    contacts = leaf_contacts(rng)
    under_strokes = array('f', [0.0]) * N
    at = rng.uniform(-.3, .1)
    while at < SECONDS:
        stroke(under_strokes, at, rng.uniform(.31, 1.30),
               rng.uniform(.16, .65), rng.uniform(.21, .64))
        at += rng.uniform(1.1, 3.2)

    result = array('f')
    for i in range(N):
        # Broad, independent lulls keep the canopy from swelling like surf.
        wind = .22 + .76 * smooth(.04 + .80 * slow[i] + .16 * middle[i])
        bough_gain = .10 + .26 * smooth(.10 + .74 * bough_drift[i] + .16 * middle[i])
        leaf_gain = .008 + .012 * near[i] + .15 * min(strokes[i], 1.6) + contacts[i]
        under_gain = .015 + .18 * min(under_strokes[i], 1.2)
        result.append(air[i] * wind + bough[i] * bough_gain
                      + leaf[i] * leaf_gain + under[i] * under_gain)

    dc = sum(result) / N
    rms = math.sqrt(sum((x - dc) ** 2 for x in result) / N)
    peak = max(abs(x - dc) for x in result)
    gain = min(TARGET_RMS / rms, MAX_PEAK / peak)
    pcm = array('h', (round((x - dc) * gain * 32767.0) for x in result))
    return pcm


def db(x):
    return 20.0 * math.log10(max(x, 1.0e-12))


def fft(values):
    n = len(values)
    j = 0
    for i in range(1, n):
        bit = n >> 1
        while j & bit:
            j ^= bit
            bit >>= 1
        j ^= bit
        if i < j:
            values[i], values[j] = values[j], values[i]
    size = 2
    while size <= n:
        w = cmath.exp(-2j * math.pi / size)
        for start in range(0, n, size):
            z = 1 + 0j
            for i in range(start, start + size // 2):
                u, v = values[i], values[i + size // 2] * z
                values[i], values[i + size // 2] = u + v, u - v
                z *= w
        size *= 2
    return values


def measure(samples, rate):
    n = len(samples)
    rms = math.sqrt(sum(x * x for x in samples) / n) / 32768.0
    peak = max(abs(x) for x in samples) / 32768.0
    step = math.sqrt(sum((samples[i] - samples[i - 1]) ** 2 for i in range(1, n)) / (n - 1))
    win = rate // 10
    levels = sorted(db(math.sqrt(sum(x * x for x in samples[i:i + win]) / win) / 32768.0)
                    for i in range(0, n - win + 1, win))
    bounds = (0, 200, 500, 1000, 2000, 4000, 8000, rate / 2 + 1)
    bounds = sorted(set(x for x in bounds if x <= rate / 2 + 1))
    power = [0.0] * (len(bounds) - 1)
    size = 2048
    hann = [.5 - .5 * math.cos(2 * math.pi * i / size) for i in range(size)]
    stride = max(size, ((n // 32) // size) * size)
    for start in range(0, n - size, stride):
        spec = fft([complex(samples[start + i] * hann[i]) for i in range(size)])
        for k in range(1, size // 2):
            f = k * rate / size
            for b in range(len(power)):
                if bounds[b] <= f < bounds[b + 1]:
                    power[b] += abs(spec[k]) ** 2
                    break
    total = sum(power)
    return {"seconds": n / rate, "rms_dbfs": db(rms), "peak_dbfs": db(peak),
            "dc_samples": sum(samples) / n, "step_rms": step,
            "seam_step": abs(samples[0] - samples[-1]),
            "rms_100ms_dbfs": [levels[int((len(levels) - 1) * p)] for p in (.1, .5, .9)],
            "band_pct": [(round(bounds[b]), round(bounds[b + 1]), round(100 * power[b] / total, 1))
                         for b in range(len(power))]}


def read_pcm(path):
    with wave.open(str(path), 'rb') as source:
        if source.getsampwidth() != 2 or source.getnchannels() != 1:
            raise ValueError("Reference must be mono 16-bit PCM")
        data = array('h', source.readframes(source.getnframes()))
        if sys.byteorder != 'little':
            data.byteswap()
        return data, source.getframerate()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--reference', type=Path, help='Optional reference PCM WAV for measurements only')
    args = parser.parse_args()
    data = render()
    disk = array('h', data)
    if sys.byteorder != 'little':
        disk.byteswap()
    with wave.open(str(OUT), 'wb') as target:
        target.setnchannels(1)
        target.setsampwidth(2)
        target.setframerate(RATE)
        target.writeframes(disk.tobytes())
    print('CANOPY', measure(data, RATE))
    if args.reference:
        reference, rate = read_pcm(args.reference)
        print('REFERENCE', measure(reference, rate))


if __name__ == '__main__':
    main()
