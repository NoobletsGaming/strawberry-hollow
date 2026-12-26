"""Generate the original Sunlit Hollow surface maps. No image inputs.

All fields are periodic in both directions. Requires Python, NumPy and Pillow.
Usage: python generate_surfaces.py [--output DIRECTORY] [--size 2048]
"""
from __future__ import annotations

import argparse
from pathlib import Path
import math
import numpy as np
from PIL import Image


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def unit(x):
    return np.clip(x, 0, 1)


class Surface:
    def __init__(self, size, seed):
        self.n = size
        self.rng = np.random.default_rng(seed)
        self.x = np.arange(size, dtype=np.float32)[None, :] / size
        self.y = np.arange(size, dtype=np.float32)[:, None] / size

    def noise(self, nx, ny=None):
        """Periodic bicubic-eased value noise, evaluated on the image grid."""
        ny = nx if ny is None else ny
        g = self.rng.random((ny, nx), dtype=np.float32)
        x = self.x * nx
        y = self.y * ny
        ix, iy = x.astype(np.int32), y.astype(np.int32)
        fx, fy = x - ix, y - iy
        fx = (fx * fx * (3 - 2 * fx)).astype(np.float32)
        fy = (fy * fy * (3 - 2 * fy)).astype(np.float32)
        lo = g[iy % ny, ix % nx] * (1-fx) + g[iy % ny, (ix+1) % nx] * fx
        hi = g[(iy+1) % ny, ix % nx] * (1-fx) + g[(iy+1) % ny, (ix+1) % nx] * fx
        return lo * (1-fy) + hi * fy

    def cells(self, x, y, nx, ny):
        """Distances to two periodic, jittered cells and nearest-cell tint."""
        x, y = np.broadcast_arrays(x * nx, y * ny)
        ix, iy = np.floor(x).astype(np.int32), np.floor(y).astype(np.int32)
        fx, fy = x - ix, y - iy
        jx = self.rng.uniform(.12, .88, (ny, nx)).astype(np.float32)
        jy = self.rng.uniform(.12, .88, (ny, nx)).astype(np.float32)
        tint = self.rng.random((ny, nx), dtype=np.float32)
        d1 = np.full(x.shape, 20, dtype=np.float32)
        d2 = d1.copy()
        color = np.zeros_like(d1)
        for oy in (-1, 0, 1):
            for ox in (-1, 0, 1):
                gx, gy = (ix+ox) % nx, (iy+oy) % ny
                dist = (ox+jx[gy, gx]-fx)**2 + (oy+jy[gy, gx]-fy)**2
                closer = dist < d1
                d2 = np.where(closer, d1, np.minimum(d2, dist))
                color = np.where(closer, tint[gy, gx], color)
                d1 = np.minimum(d1, dist)
        return np.sqrt(d1), np.sqrt(d2), color

    def patch(self, cx, cy, radius):
        """A small local grid whose image indices wrap at the tile edge."""
        r = int(math.ceil(radius))
        xx = np.arange(int(cx)-r, int(cx)+r+1)
        yy = np.arange(int(cy)-r, int(cy)+r+1)
        return np.ix_(yy % self.n, xx % self.n), (xx-cx)[None, :], (yy-cy)[:, None]

    def grain(self):
        return self.rng.random((self.n, self.n), dtype=np.float32)


def palette(value, low, high):
    value = unit(value)[..., None]
    return (np.asarray(low, np.float32) * (1-value) + np.asarray(high, np.float32) * value)


def save_maps(path, name, color, height, rough, ao, strength, orm=True):
    path.mkdir(parents=True, exist_ok=True)
    def save(key, data):
        arr = np.clip(data, 0, 255).astype(np.uint8)
        Image.fromarray(arr, 'RGB').save(path / f'{name}_{key}.png', compress_level=6)
    save('B', color)
    # Godot uses OpenGL tangent space. Central differences wrap on both axes.
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    length = np.sqrt(dx*dx + dy*dy + 1)
    normal = np.stack((-dx/length, dy/length, 1/length), axis=-1)
    save('N', (normal*.5+.5)*255)
    if orm:
        shape = height.shape
        save('ORM', np.stack((np.broadcast_to(unit(ao), shape)*255,
                              np.broadcast_to(unit(rough), shape)*255,
                              np.zeros(shape, np.float32)), axis=-1))
    print('Wrote', name, flush=True)


def bark(path, size):
    s = Surface(size, 41837)
    broad = s.noise(5, 5)
    warp = s.x + .031*(s.noise(5, 7)-.5) + .012*(s.noise(16, 19)-.5) + .0038*(s.noise(64, 40)-.5)
    wy = s.y + .045*(s.noise(8, 4)-.5) + .012*(s.noise(27, 18)-.5)
    d1, d2, plate = s.cells(warp, wy, 26, 7)
    gap = d2-d1
    chip = s.noise(105, 32)
    fibre = s.noise(430, 45)
    thread = s.noise(900, 160)
    grain = s.grain()
    broken = .16+.84*smooth(.25, .72, .65*s.noise(28, 16)+.35*chip)
    crack = (1-smooth(.012, .105, gap)) * broken
    lip = np.exp(-((gap-.145)/.086)**2) * broken
    phase = warp*39 + 1.05*(s.noise(9, 12)-.5) + .38*(s.noise(48, 33)-.5)
    line = np.abs((phase % 1)-.5)
    channel = (1-smooth(.014, .084, line)) * smooth(.19, .70, chip)
    fine = (1-smooth(.018, .075, np.abs(((phase*3 + .33*fibre) % 1)-.5))) * smooth(.35, .74, fibre)
    value = unit(.17 + .23*broad + .12*plate + .20*fibre + .14*thread + .09*chip
                 + .075*grain + .075*lip - .30*crack - .21*channel - .105*fine)
    color = palette(value, (42, 27, 19), (169, 104, 62))
    color += (smooth(.73, .95, thread)*smooth(.35, .76, chip))[..., None] * np.array((18, 13, 8), np.float32)
    height = .22*broad + .17*plate + .11*chip + .095*fibre + .046*thread + .018*grain + .11*lip - .38*crack - .22*channel - .09*fine
    save_maps(path, 'bark', color, height, .78+.17*crack+.07*grain,
              1-.57*crack-.24*channel-.10*fine, 5.2)


def stone(path, size):
    s = Surface(size, 9138)
    cloud = .52*s.noise(4)+.30*s.noise(9)+.18*s.noise(22)
    warp = s.x+.025*(s.noise(8)-.5)+.007*(s.noise(37)-.5)
    wy = s.y+.027*(s.noise(7)-.5)+.006*(s.noise(34)-.5)
    d1, d2, block = s.cells(warp, wy, 13, 11)
    seam = (1-smooth(.007, .055, d2-d1)) * smooth(.51, .80, s.noise(19, 24))
    _, _, crystal = s.cells(warp+.002*(s.noise(91)-.5), wy, 155, 146)
    grit = s.noise(510)
    mica = smooth(.72, .96, crystal) * smooth(.50, .79, grit)
    feldspar = smooth(.63, .86, 1-crystal) * (.42+.58*grit)
    band = .57*s.noise(5, 3)+.29*s.noise(12, 9)+.14*s.noise(36, 25)
    quartz = (1-smooth(.002, .013, np.abs(band-.56))) * smooth(.35, .68, cloud)
    dust = s.grain()
    val = unit(.15+.36*cloud+.17*block+.17*crystal+.11*grit+.08*dust+.26*feldspar+.28*quartz-.28*seam-.27*mica)
    color = palette(val, (48, 42, 40), (163, 145, 126))
    color += feldspar[..., None]*np.array((14, 7, 2), np.float32)
    color += quartz[..., None]*np.array((18, 17, 14), np.float32)
    height = .22*cloud+.10*block+.065*crystal+.065*grit+.024*dust+.10*quartz-.26*seam-.055*mica
    save_maps(path, 'stone', color, height, None, None, 5.0, False)


def scatter_grains(s, color, height, count, min_r, max_r, colors):
    """Layer irregular grains and their narrow contact shadows, with wrapping."""
    rng = s.rng
    scale = s.n / 2048
    for _ in range(count):
        cx, cy = rng.uniform(0, s.n, 2)
        r = (min_r+(max_r-min_r)*rng.random()**2) * scale
        ratio = rng.uniform(.46, 1.0)
        idx, x, y = s.patch(cx, cy, r*1.45+2)
        a = rng.uniform(0, math.tau)
        u, v = (x*math.cos(a)+y*math.sin(a))/r, (-x*math.sin(a)+y*math.cos(a))/(r*ratio)
        theta = np.arctan2(v, u)
        d = np.sqrt(u*u+v*v) * (1+.11*np.sin(3*theta+a)+.07*np.cos(5*theta-a))
        alpha = 1-smooth(.74, 1.07, d)
        rim = (1-smooth(.94, 1.32, d)) * (1-alpha)
        old = color[idx]
        old *= (1-.24*rim)[..., None]
        tint = np.asarray(colors[int(rng.integers(len(colors)))], np.float32) * rng.uniform(.86, 1.12)
        light = .90 + .13*(1-unit(d)) - .085*v
        color[idx] = old*(1-alpha[..., None]) + tint*light[..., None]*alpha[..., None]
        height[idx] += .13*np.maximum(0, 1-d*d)*alpha - .025*rim


def trail(path, size):
    s = Surface(size, 75219)
    cloud = .53*s.noise(5)+.29*s.noise(12)+.18*s.noise(29)
    clod = s.noise(74)
    grit = s.noise(320)
    dust = s.grain()
    pits = smooth(.73, .97, grit)*smooth(.44, .86, dust)
    val = unit(.14+.40*cloud+.19*clod+.16*grit+.13*dust-.22*pits)
    color = palette(val, (98, 58, 32), (178, 117, 67))
    height = .22*cloud+.16*clod+.086*grit+.026*dust-.09*pits
    scatter_grains(s, color, height, 2100, 2.6, 17,
                   [(130, 89, 55), (160, 112, 68), (172, 132, 88), (104, 72, 44), (147, 100, 60), (183, 137, 90)])
    scatter_grains(s, color, height, 13000, 1.2, 4.5,
                   [(181, 131, 77), (121, 80, 45), (153, 101, 56), (166, 112, 68)])
    # Mix dark slivers of last year's twigs with lighter, split straw.
    # Each blade is drawn in its own curved frame with a tapered end and a
    # narrow cavity in the clay beside it. Periodic indexing wraps the ends.
    rng = s.rng
    for _ in range(3600):
        cx, cy = rng.uniform(0, size, 2)
        length = rng.uniform(10, 57)*size/2048
        width = rng.uniform(.62, 3.4)*size/2048
        idx, x, y = s.patch(cx, cy, length+4)
        a = rng.uniform(0, math.tau)
        u = (x*math.cos(a)+y*math.sin(a))/length
        v = (-x*math.sin(a)+y*math.cos(a)+length*rng.uniform(-.17, .17)*u*u)/width
        envelope = (1-smooth(.7, 1., np.abs(u)))*(.77+.23*u)
        rim = (1-smooth(.36, 1.24, np.abs(v)))*envelope
        seam = (1-smooth(.51, 1.46, np.abs(v-.74)))*envelope
        delta = rng.uniform(-44, 46)
        light = rim*(delta+19*np.cos(v*3.3))-seam*26
        color[idx] += light[..., None]*np.array([1., .83, .58])
        height[idx] += .101*rim-.048*seam
    color *= (.91+.14*clod+.21*(dust-.5))[..., None]
    save_maps(path, 'trail', color, height, .77+.15*grit+.05*pits,
              unit(.78+.24*height-.10*pits), 5.5)


def moss(path, size):
    s = Surface(size, 62546)
    patch = .50*s.noise(5)+.28*s.noise(13)+.22*s.noise(35)
    tuft = s.noise(105)
    nap = s.noise(385)
    dust = s.grain()
    val = unit(.10+.43*patch+.22*tuft+.15*nap+.12*dust)
    color = palette(val, (49, 65, 21), (122, 142, 43))
    height = .22*patch+.19*tuft+.105*nap+.042*dust
    rng = s.rng
    scale = size/2048
    # Star moss shoots, gathered into colonies, with folded, ochre-tipped leaves.
    for _ in range(3000):
        cx, cy = rng.uniform(0, size, 2)
        cluster = patch[int(cy) % size, int(cx) % size]
        if rng.random() > .30+.80*cluster:
            continue
        radius = rng.uniform(5, 17)*scale
        idx, x, y = s.patch(cx, cy, radius*1.25+2)
        theta = rng.uniform(0, math.tau)
        leaves = int(rng.integers(5, 9))
        for j in range(leaves):
            a = theta+j*math.tau/leaves+rng.uniform(-.20, .20)
            rad = radius*rng.uniform(.70, 1.10)
            u = (x*math.cos(a)+y*math.sin(a))/rad
            v = (-x*math.sin(a)+y*math.cos(a))/rad
            t = np.clip(u, 0, 1)
            width = .23*np.sin(t*math.pi)**.75
            mask = (1-smooth(width*.60+.006, width+.035, np.abs(v))) * smooth(0, .14, u) * (1-smooth(.88, 1.02, u))
            shine = unit(.65+.27*t-.30*v)
            tint = palette(shine, (61, 82, 20), (151, 161, 54))
            old = color[idx]
            color[idx] = old*(1-mask[..., None]) + tint*mask[..., None]
            height[idx] += mask*.052*(1-t*.35)
    save_maps(path, 'moss', color, height, .89+.09*nap,
              unit(.75+.32*height), 5.0)


def litter(path, size):
    s = Surface(size, 72411)
    patch = .56*s.noise(6)+.28*s.noise(17)+.16*s.noise(45)
    grit = s.noise(205)
    dust = s.grain()
    color = palette(.20+.47*patch+.21*grit+.12*dust, (71, 44, 25), (138, 94, 49))
    height = .22*patch+.12*grit+.035*dust
    scatter_grains(s, color, height, 5500, 1.4, 7.0,
                   [(118, 74, 39), (151, 104, 55), (94, 58, 31), (132, 84, 41)])
    rng = s.rng
    scale = size/2048
    colors = [(157, 94, 42), (175, 116, 53), (132, 83, 40), (146, 94, 47),
              (186, 131, 68), (120, 70, 36), (153, 102, 50), (107, 67, 34)]
    # Curved, serrated fallen beech leaves, with a midrib and alternating veins.
    for _ in range(780):
        cx, cy = rng.uniform(0, size, 2)
        a = rng.uniform(0, math.tau)
        length = rng.uniform(12, 43)*scale
        width = length*rng.uniform(.25, .43)
        idx, x, y = s.patch(cx, cy, length*1.36+2)
        u = (x*math.cos(a)+y*math.sin(a))/length
        v = (-x*math.sin(a)+y*math.cos(a))/width
        v -= rng.uniform(-.23, .23)*u*u
        outline = np.maximum(0, 1-u*u)**.78 * (1+.10*np.cos(23*u+1.4)+.045*np.sin(43*u))
        d = np.abs(v) / (outline+1e-5)
        mask = (1-smooth(.90, 1.05, d)) * (1-smooth(.95, 1.02, np.abs(u)))
        shadow = (1-smooth(1.0, 1.23, d)) * (1-mask) * (1-smooth(.95, 1.12, np.abs(u)))
        midrib = (1-smooth(.025, .075, np.abs(v))) * mask
        vein_phase = np.abs((((u*3.8-np.abs(v)*1.55) % 1)-.5))
        vein = (1-smooth(.015, .055, vein_phase))*mask*smooth(.06, .26, np.abs(v))
        folds = .90+.10*np.cos(u*9+v*2) + .13*np.sign(v) + .09*(1-d.clip(0, 1))
        tint = np.asarray(colors[int(rng.integers(len(colors)))], np.float32)*rng.uniform(.89, 1.08)
        leaf = tint*folds[..., None] + (midrib*.28+vein*.15)[..., None]*np.array((65, 52, 27), np.float32)
        old = color[idx]*(1-.27*shadow[..., None])
        color[idx] = old*(1-mask[..., None])+leaf*mask[..., None]
        height[idx] += mask*(.09+.065*(1-d.clip(0, 1))) + .035*midrib+.015*vein-.018*shadow
    save_maps(path, 'litter', color, height, .82+.12*grit,
              unit(.77+.29*height), 5.8)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--output', type=Path, default=Path(__file__).resolve().parents[2] / 'levels/act_i/sunlit_hollow/surfaces')
    parser.add_argument('--size', type=int, default=2048)
    args = parser.parse_args()
    if args.size < 128 or args.size & (args.size-1):
        parser.error('size must be a power of two, at least 128')
    for fn in (bark, moss, trail, litter, stone):
        fn(args.output, args.size)


if __name__ == '__main__':
    main()
