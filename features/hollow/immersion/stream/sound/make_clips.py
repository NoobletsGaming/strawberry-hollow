"""Render original miniature stream foley with Python's standard library.

The two long beds are crossfaded over their wrap point. Import those with
forward looping enabled; the other four files are one-shots.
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
    """A damped bandpass with constant peak gain."""
    def __init__(self, hz, q):
        w = TAU*hz/RATE
        a = math.sin(w)/(2*q)
        self.b0 = a/(1+a)
        self.a1 = -2*math.cos(w)/(1+a)
        self.a2 = (1-a)/(1+a)
        self.x1 = self.x2 = self.y1 = self.y2 = 0.0

    def sample(self, x):
        y = self.b0*(x-self.x2) - self.a1*self.y1 - self.a2*self.y2
        self.x2, self.x1 = self.x1, x
        self.y2, self.y1 = self.y1, y
        return y


def swell(rng, seconds, spacing):
    """Irregular, smoothly interpolated gain changes, without a fixed rhythm."""
    points = [(0.0, rng.uniform(.55,1.25))]
    while points[-1][0] < seconds + spacing*2:
        points.append((points[-1][0] + rng.uniform(.65,1.35)*spacing,
                       rng.uniform(.55,1.25)))
    out = []
    j = 0
    for i in range(int(seconds*RATE)):
        t = i/RATE
        while t > points[j+1][0]:
            j += 1
        a, b = points[j], points[j+1]
        u = smooth((t-a[0])/(b[0]-a[0]))
        out.append(a[1] + (b[1]-a[1])*u)
    return out


def bubble(out, start, hz, amp, decay, rise, rng):
    """A brief liquid cavity made from two moving, damped noise bands.

    There is no oscillator or fixed pitch to ring out after the splash.
    """
    direction = rng.choice([-1,1])
    q = rng.uniform(2.0,3.7)
    low = Band(hz, q)
    high = Band(hz*rng.uniform(1.18,1.42), q*.78)
    pos = int(start*RATE)
    for k in range(min(int(decay*5*RATE), len(out)-pos)):
        t = k/RATE
        env = smooth(t/rise)*math.exp(-t/decay)
        n = rng.uniform(-1,1)
        a, b = low.sample(n), high.sample(n)
        u = smooth(t/(decay*1.8))
        if direction < 0:
            u = 1-u
        out[pos+k] += amp*env*(a*(1-u) + b*u)*2.4


def rivulet(out, start, length, amp, hz, rng):
    """A small, irregular run of water between the individual burbles."""
    low = Band(hz, .85)
    high = Band(hz*1.6, .80)
    pos = int(start*RATE)
    ripple = rng.uniform(0,TAU)
    for k in range(min(int(length*RATE),len(out)-pos)):
        u = k/(length*RATE)
        n = rng.uniform(-1,1)
        env = smooth(u/.18)*(1-smooth((u-.55)/.45))
        env *= .72 + .28*math.sin(3.4*math.pi*u + ripple)
        out[pos+k] += amp*env*(.8*low.sample(n) + .35*high.sample(n))


def crossfade(raw, frames, overlap):
    """Place the continuation under the head with an equal-power crossfade.

    The last output frame precedes raw[frames] in the same continuous signal.
    The first output frame is raw[frames], and the far end joins raw[overlap].
    """
    out = raw[:frames]
    for i in range(overlap):
        u = i/(overlap-1)
        a = .5*math.pi*smooth(u)
        out[i] = raw[frames+i]*math.cos(a) + raw[i]*math.sin(a)
    return out


def current(variant):
    seconds = [12,14][variant]
    overlap = int(.85*RATE)
    frames = seconds*RATE
    duration = (frames+overlap)/RATE
    rng = random.Random(9071 + variant*137)
    broad = swell(rng, duration, .55 if variant == 0 else .75)
    fine = swell(rng, duration, .12 if variant == 0 else .19)
    body = Band(330 if variant == 0 else 245, .70)
    mid = Band(800 if variant == 0 else 610, .85)
    edge = Band(1350 if variant == 0 else 1050, .80)
    out = []
    for i in range(frames+overlap):
        n = rng.uniform(-1,1)
        b, m, e = body.sample(n), mid.sample(n), edge.sample(n)
        # The broad flow stays nearly level. Movement comes from the little
        # overlapping water events below, without a wave-like volume swell.
        if variant == 0:
            value = .38*(.90*b + .60*m + .13*e) * (1 + .09*(broad[i]-.9))
        else:
            value = .38*(.84*b + .40*m + .08*e) * (1 + .09*(broad[i]-.9))
        value += .012*m*(fine[i]-.9)
        out.append(value)
    # Tiny cavities gather and break apart in irregular clusters.
    t = .015
    while t < duration-.18:
        count = rng.choice([2,3,4,5,7]) if variant == 0 else rng.choice([1,2,3,4,5])
        base = rng.uniform(280,720 if variant == 0 else 560)
        for _ in range(count):
            if t < duration-.08:
                bubble(out,t,base*rng.uniform(.75,1.32),
                       rng.uniform(.35,1.15 if variant == 0 else .88),
                       rng.uniform(.007,.021),rng.uniform(.0015,.005),rng)
            t += rng.uniform(.013,.045) if variant == 0 else rng.uniform(.020,.060)
        t += rng.uniform(.012,.095) if variant == 0 else rng.uniform(.04,.17)
    t = .08
    while t < duration-.15:
        rivulet(out,t,rng.uniform(.045,.13),rng.uniform(.10,.25),
                rng.uniform(430,850 if variant == 0 else 670),rng)
        t += rng.uniform(.12,.37) if variant == 0 else rng.uniform(.22,.55)
    return crossfade(out,frames,overlap)


def ring(variant):
    seconds = [.82,1.06][variant]
    rng = random.Random(493 + variant*87)
    out = [0.0]*int(seconds*RATE)
    # A short, splashy contact followed by increasingly faint water movement.
    contact = Band(610 if variant == 0 else 560, .85)
    edge = Band(1150, .80)
    band = Band(460 if variant == 0 else 520, 1.5)
    centres = [.105,.185,.30] if variant == 0 else [.12,.22,.34,.49]
    for i in range(len(out)):
        t = i/RATE
        n = rng.uniform(-1,1)
        a, b, c = contact.sample(n), edge.sample(n), band.sample(n)
        dt = max(0.0,t-.045)
        strike = smooth(dt/.0018)*math.exp(-dt/.010) if t > .045 else 0.0
        env = sum(math.exp(-((t-c)/(.022 + j*.009))**2)*(.48**j)
                  for j,c in enumerate(centres))
        # A short, differently sized cavity collapses on each side of the
        # first ring. A few cycles remain audible above the splash itself.
        lip = 0.0
        for delay, hz, strength in ((.046, 690-100*variant, .31),
                                    (.068, 1050+95*variant, .172),
                                    (.114, 440+157*variant, .12)):
            age = t - delay
            if 0 < age < .13:
                arg = TAU*hz*(age - .0011*(1-math.exp(-age*128)))
                lip += strength*smooth(age/.003)*math.exp(-age/.012)*math.sin(arg)
        out[i] = (.56*a + .19*b)*strike + (.37*c + .12*a)*env*.38 + lip
    return out


def rush(variant):
    seconds = [.67,.92][variant]
    rng = random.Random(1247 + variant*39)
    low = Band(340,.85)
    fibre = Band(820,.85)
    edge = Band(1580,.75)
    out = []
    centres = [.19,.36,.51] if variant == 0 else [.20,.39,.47,.68]
    for i in range(int(seconds*RATE)):
        t = i/RATE
        n = rng.uniform(-1,1)
        a,b,c = low.sample(n),fibre.sample(n),edge.sample(n)
        swish = sum(math.exp(-((t-v)/(.065 + (j%2)*.018))**2)
                    for j,v in enumerate(centres))
        u = t/seconds
        out.append((.44*a + .46*b + .12*c)*swish *
                   smooth(u/.035)*(1-smooth((u-.90)/.10)))
    return out


def pcm(values, loop, peak=.40):
    # Constant DC removal preserves the loop seam. One-shots retain silent ends.
    dc = sum(values)/len(values)
    if loop:
        values = [v-dc for v in values]
    else:
        values = [(v-dc) * smooth(i/100) * smooth((len(values)-1-i)/100)
                  for i,v in enumerate(values)]
    scale = peak/max(abs(v) for v in values)
    data = array('h',(round(v*scale*32767) for v in values))
    if sys.byteorder != 'little':
        data.byteswap()
    return data.tobytes()


def main():
    folder = Path(__file__).resolve().parent
    for kind, render in [('current',current),('ring',ring),('rush',rush)]:
        for variant in range(2):
            data = pcm(render(variant),kind == 'current',.40 if kind == 'current' else .38)
            with wave.open(str(folder / ('%s_%d.wav' % (kind,variant))),'wb') as out:
                out.setnchannels(1)
                out.setsampwidth(2)
                out.setframerate(RATE)
                out.writeframes(data)


if __name__ == '__main__':
    main()
