"""Render original seasonal foley using only the Python standard library.

Each output is a dry, mono 24 kHz signed 16-bit PCM WAV. No audio is sampled.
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
    x = min(1.0, max(0.0, x))
    return x*x*(3-2*x)


class Band:
    """A damped, constant-peak bandpass for the body of each material."""
    def __init__(self, hz, q):
        w = TAU * hz / RATE
        a = math.sin(w) / (2*q)
        self.b0 = a / (1+a)
        self.a1 = -2*math.cos(w) / (1+a)
        self.a2 = (1-a) / (1+a)
        self.x1 = self.x2 = self.y1 = self.y2 = 0.0

    def sample(self, x):
        y = self.b0*(x-self.x2) - self.a1*self.y1 - self.a2*self.y2
        self.x2, self.x1 = self.x1, x
        self.y2, self.y1 = self.y1, y
        return y


def bump(t, centre, width):
    return math.exp(-((t-centre)/width)**2)


def burst(t, start, attack, decay):
    d = t-start
    if d <= 0:
        return 0.0
    return smooth(d/attack) * math.exp(-d/decay)


def render(kind, variant):
    seconds = {'nest': [.74,.91], 'leaf': [.86,1.15],
               'seed': [.58,.73], 'stem': [.78,.94]}[kind][variant]
    rng = random.Random(1731 + 101*variant + {'nest':0,'leaf':300,'seed':600,'stem':900}[kind])
    body = Band({'nest':360,'leaf':1050,'seed':195,'stem':480}[kind], 1.3)
    fibre = Band({'nest':1050,'leaf':2400,'seed':860,'stem':920}[kind], .85)
    edge = Band({'nest':1900,'leaf':3600,'seed':1540,'stem':1700}[kind], .8)
    out = []
    for i in range(int(seconds*RATE)):
        t = i/RATE
        u = t/seconds
        noise = rng.uniform(-1,1)
        b = body.sample(noise)
        f = fibre.sample(rng.uniform(-1,1))
        e = edge.sample(rng.uniform(-1,1))
        if kind == 'nest':
            # The strand drags, catches in two places, then settles into the moss.
            centres = ([.20,.45,.60] if variant == 0 else [.22,.40,.66,.75])
            contact = sum(bump(t,c,.045 if j else .075) for j,c in enumerate(centres))
            drag = math.sin(math.pi*u)**1.5
            value = (.72*b + .38*f + .09*e) * (contact + .22*drag)
        elif kind == 'leaf':
            # Uneven sheets of papery rustling, with brief, separated flicks.
            centres = ([.17,.30,.52,.69] if variant == 0 else [.18,.38,.48,.72,.91])
            shiver = sum(bump(t,c,.055 + .015*(j%2)) *
                         (.72 if variant == 1 and j == 0 else 1.0)
                         for j,c in enumerate(centres))
            fleck = sum(bump(t,c,.012) for c in centres[1::2])
            value = (.32*b + .68*f + .27*e) * shiver + .12*e*fleck
        elif kind == 'seed':
            # A padded impact followed by seeds moving inside the husk.
            thud = burst(t,.045,.004 if variant == 0 else .003,
                         .036 if variant == 0 else .050)
            taps = ([.18,.245,.30,.39] if variant == 0 else [.21,.28,.34,.45,.52])
            rattle = sum(burst(t,c,.0025,.018 + .003*(j%2)) for j,c in enumerate(taps))
            thud_body = (1.05*b + .24*f) if variant == 0 else (1.9*b + .20*f)
            value = thud_body*thud + (.50*f + .19*e)*rattle
        else:
            # Pressure builds in a hollow stem. Small cracks release the bend.
            taps = ([.34,.43,.48,.57] if variant == 0 else [.41,.49,.58,.64])
            strain = bump(t,seconds*.49,seconds*.23)
            crack = sum(burst(t,c,.0018,.012 + .003*(j%2)) for j,c in enumerate(taps))
            swoosh = .27 if variant == 0 else .44
            value = (.72*b + .30*f)*strain*swoosh + (.90*b + .48*f + .14*e)*crack
        out.append(value * smooth(u/.025) * (1-smooth((u-.91)/.09)))
    return out


def pcm(values, gain=.44):
    weights = [smooth(i/100)*smooth((len(values)-1-i)/100) for i in range(len(values))]
    dc = sum(values)/sum(weights)
    values = [v-dc*w for v,w in zip(values,weights)]
    peak = max(abs(v) for v in values)
    data = array('h', (round(v/peak * gain * 32767) for v in values))
    if sys.byteorder != 'little':
        data.byteswap()
    return data.tobytes()


def main():
    for kind in ('nest','leaf','seed','stem'):
        for variant in range(2):
            path = Path(__file__).with_name('%s_%d.wav' % (kind,variant))
            with wave.open(str(path),'wb') as out:
                out.setnchannels(1)
                out.setsampwidth(2)
                out.setframerate(RATE)
                gain = {('nest',0): .37, ('seed',0): .40}.get((kind,variant), .44)
                out.writeframes(pcm(render(kind,variant), gain))


if __name__ == '__main__':
    main()
