"""Rebuild the very short mono contact sounds used by the story character.

All components are generated locally. A leather tap drops in pitch, the
surface resonates briefly, and small individual fibres break free. Atomic
per file, deterministic across runs. No recording or network involved.
"""
import math
import random
import struct
import wave
from pathlib import Path

RATE = 32000
out = Path(__file__).resolve().parents[2] / "features/hollow/underfoot"
out.mkdir(exist_ok=True)

class Contact:
    def __init__(self, seed, duration):
        self.r = random.Random(seed)
        self.w = [0.] * round(RATE * duration)

    def bell(self, at, pitch, drop, decay, amount, attack=.0015):
        phase = 0.
        n = round(at*RATE)
        for i in range(min(len(self.w)-n, round(7*RATE*decay))):
            t=i/RATE
            phase += math.tau * (pitch + drop*math.exp(-t/(decay*.43))) / RATE
            self.w[n+i] += amount*(1-math.exp(-t/attack))*math.exp(-t/decay)*math.sin(phase)

    def sift(self, at, lo, hi, decay, amount, attack=.0025):
        a=1.-math.exp(-math.tau*lo/RATE)
        b=1.-math.exp(-math.tau*hi/RATE)
        n=round(at*RATE)
        x=y=0.
        for i in range(min(len(self.w)-n, round(6*RATE*decay))):
            sample = self.r.uniform(-1.,1.)
            x += a*(sample-x)
            y += b*(sample-y)
            t=i/RATE
            self.w[n+i]+=(y-x)*amount*(1.-math.exp(-t/attack))*math.exp(-t/decay)

    def grains(self, count, at, span, brightness, loud):
        r=self.r.uniform
        for _ in range(count):
            start=at+self.r.random()**1.64*span
            lo=r(350,3400)*brightness
            length=r(.00053,.0048)
            self.sift(start,lo,min(15000,lo*r(1.45,4.9)),length,
                      loud*r(.05,1.)*(1.-.75*(start-at)/span),.0003)

    def write(self, name):
        b=max(abs(x) for x in self.w)
        pcm=[]
        for i,x in enumerate(self.w):
            wrap=min(1.,(len(self.w)-i-1)/300.,i/17.)
            pcm.append(round(26400*wrap*math.tanh(1.38*x/b)/math.tanh(1.38)))
        dest=out/(name+'.wav')
        with wave.open(str(dest)+'.part','wb') as file:
            file.setparams((1,2,RATE,0,'NONE','not compressed'))
            file.writeframes(struct.pack('<%dh'%len(pcm),*pcm))
        prepared=Path(str(dest)+'.part')
        if dest.is_file() and prepared.read_bytes()==dest.read_bytes():
            prepared.unlink()
        else:
            prepared.replace(dest)

def step(floor,seed):
    hit=Contact(seed,.205)
    j=hit.r.uniform
    # Soft heel, broad weight transfer, then the last few fibres at the toe.
    time=j(.007,.013)
    tight=j(.86,1.13)
    # Blades bend before the shoe takes the weight. Keep the initial thump
    # quiet enough to distinguish a grassy pitch from a hard path.
    yield_factor=.53 if floor=='field' else 1.
    hit.bell(time,90*tight,35,.027,.28*yield_factor,.006)
    hit.bell(time+.02,65*tight,22,.029,.20*yield_factor,.008)
    hit.sift(time,54,302,.039,3.21*yield_factor,.011 if floor=='field' else .008)
    hit.sift(time+.011,180,820,.036,.44,.009)
    hit.sift(.069,138,750,.021,.63,.007)
    if floor=='timber':
        hit.bell(time,216*tight,11,.037,.34)
        hit.bell(time+.0008,437*tight,34,.026,.26)
        hit.bell(time+.0014,777*tight,20,.014,.21)
        hit.sift(time,1300,5560,.004,.72,.0004)
    if floor=='stone':
        hit.bell(time,323*tight,41,.015,.33)
        hit.sift(time,780,5490,.006,.93,.0005)
        hit.grains(9,.012,.038,.85,.24)
    if floor=='field':
        hit.sift(.004,1800,6000,.042,.32,.015)
        hit.grains(57,.013,.138,1.19,.46)
    if floor=='moss':
        hit.sift(.008,790,2060,.037,.24,.018)
        hit.grains(51,.018,.115,.61,.29)
        hit.sift(.045,240,675,.023,1.32)
    if floor=='clay':
        hit.sift(time,330,1380,.023,.54,.006)
        hit.grains(47,.018,.121,.74,.47)
    return hit

for f, surface in enumerate(('clay','field','stone','timber','moss')):
    for n in range(3):
        step(surface,5013+f*17+n).write(surface+str(n))
ball=Contact(810,.29)
ball.bell(.006,117,82,.046,.84)
ball.bell(.004,253,77,.026,.52)
ball.bell(.007,409,94,.017,.36)
ball.bell(.011,77,19,.053,.36)
ball.sift(.003,280,1460,.014,2.6,.001)
ball.sift(.008,1100,5170,.010,.88,.0005)
ball.grains(21,.009,.067,.68,.64)
ball.write('leather')
cord=Contact(937,.38)
for i in range(6):
    at=.013+i*.0086
    cord.bell(at,139+35*i,66,.041,.092)
    cord.sift(at,392,4410,.036,.51,.011)
    cord.grains(11,at,.149,.74,.43)
cord.sift(.108,1900,4320,.042,.22,.013)
cord.write('cord')
post=Contact(361,.45)
post.bell(.01,242,16,.041,.36)
post.bell(.008,648,4,.086,.108)
post.bell(.008,1221,13,.041,.08)
post.bell(.006,118,56,.040,.61)
post.sift(.005,400,2200,.013,2.9)
post.write('upright')
