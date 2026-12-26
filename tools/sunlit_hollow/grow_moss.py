"""Build the Hollow's split boulder and moss beds. Requires NumPy.

Run from anywhere. Inputs are the seven original heartwood oak meshes.
Geometry is in Godot metres, clockwise. Field.gd reads the layered buffers.
"""

from pathlib import Path
import struct

import numpy as np

ART = Path(__file__).resolve().parents[2] / "levels/act_i/sunlit_hollow"
OUT = ART / "moss"
UP = np.array([0., 1., 0.])
FORWARD = np.array([2., 0., -1.]) / np.sqrt(5.)
ACROSS = np.array([1., 0., 2.]) / np.sqrt(5.)


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1.e-10)


def ramp(t):
    t = t.clip(0., 1.)
    return t*t*(3.-2.*t)


def faces(nx, nz):
    a = np.arange(nx * nz).reshape(nz, nx)[:-1, :-1].ravel()
    return np.vstack([np.c_[a, a+1, a+nx], np.c_[a+nx, a+1, a+nx+1]])


def normals(v, tri):
    a, b, c = v[tri].transpose(1, 0, 2)
    area = np.cross(c-a, b-a)
    n = np.zeros_like(v)
    for indices in tri.T:
        np.add.at(n, indices, area)
    return unit(n)


def hill(v, freq):
    x, y, z = (v*freq).T
    return (.41*np.sin(x+.63*z-.48*y) + .32*np.cos(1.27*z-.44*x+.8*y+1.1)
            + .27*np.sin(1.33*y+.37*x+z*.56-1.9))


def pack(name, v, tri, cover, density, light=None):
    """Continuous cushion plus two distance bands of tapered growth.

    Each blade carries its root and a phase, so distance fades shrink an
    entire shoot into its root. Ground contacts also carry compression data.
    """
    rng = np.random.default_rng(2568 + sum(map(ord, name)))
    ids, remap = np.unique(tri, return_inverse=True)
    tri = remap.reshape(-1, 3)
    v, cover = v[ids], cover[ids]
    n = normals(v, tri)
    uv = np.c_[cover*.73, cover]
    if light is not None:
        light = light[ids]
    rows = [(0, v, uv, n, None, light, tri)]
    a, b, c = v[tri].transpose(1, 0, 2)
    area = np.linalg.norm(np.cross(b-a, c-a), axis=1)*.5
    area *= ramp(cover[tri].mean(1)*3.8)
    count = int(area.sum()*density)
    if count:
        hit = tri[rng.choice(len(tri), count, p=area/area.sum())]
        weights = rng.dirichlet([1., 1., 1.], count)

        def sample(array):
            return np.einsum("ij,ijk->ik", weights, array[hit])

        base = sample(v)
        axis = unit(sample(n) + .21*UP)
        growth = sample(uv)[:, 1]
        side = unit(np.cross(axis, rng.normal(size=axis.shape)))
        curl = np.cross(side, axis)
        length = rng.uniform(.004, .016, count)*(.64+.65*growth)
        width = side*(length*rng.uniform(.10, .22, count))[:, None]
        bottom = base-axis*.0009
        tip = bottom+(axis+curl*.62)*length[:, None]
        points = np.stack([bottom-width, bottom+width, tip], axis=1)
        anchors = np.c_[base, rng.random(count)]
        tint = sample(light) if light is not None else None
        far = rng.random(count) < .23
        for tier, chosen in [(1, ~far), (2, far)]:
            size = int(chosen.sum())
            if not size:
                continue
            layer_uv = np.c_[np.tile([2., 2., 3.], size), np.repeat(growth[chosen], 3)]
            rows.append((tier, points[chosen].reshape(-1, 3), layer_uv,
                         axis[chosen].repeat(3, 0), anchors[chosen].repeat(3, 0),
                         None if tint is None else tint[chosen].repeat(3, 0),
                         np.arange(3*size).reshape(-1, 3)))
    with (OUT / (name+".bin")).open("wb") as out:
        out.write(struct.pack("<I", len(rows)))
        for tier, pos, tex, normal, anchor, color, indices in rows:
            out.write(struct.pack("<III", tier, len(pos), len(indices)))
            for array in (pos, tex, normal, anchor, color):
                if array is not None:
                    assert len(array) == len(pos) and np.isfinite(array).all()
                    np.asarray(array, "<f4").tofile(out)
            assert indices.min() >= 0 and indices.max() < len(pos)
            np.asarray(indices, "<i4").tofile(out)


def stone():
    # A squat, slanted block. Unequal split planes break up the silhouette.
    # Start at the lower pole and leave a vertical seam for the mineral UVs.
    cols, rows = 145, 85
    a, b = np.meshgrid(np.linspace(0, 2*np.pi, cols), np.linspace(-1.57, 1.57, rows))
    a, b = a.ravel(), b.ravel()
    sphere = np.c_[np.cos(a)*np.cos(b), np.sin(b), np.sin(a)*np.cos(b)]
    p = np.sign(sphere)*np.abs(sphere)**.72
    for plane in [[1., .57, .64], [-.88, .74, -.29], [.32, .88, -.81], [-.3, .44, .97]]:
        d = unit(np.asarray(plane))
        p -= np.maximum(0., (p@d)-.951)[:, None]*d*.90
    x, y, z = p.T
    crack = np.exp(-np.square((x+.21*z-.18*y-.27+.035*np.sin(6*z))/.038))
    size = 1.+.066*hill(p, 3.8)+.025*hill(p, 9.3)+.011*hill(p, 24.)-.039*crack
    v = p*size[:, None]*[.43, .283, .326]
    v[:, 1] += .03*x-.039*z+.012*np.cos(5*x+z)
    v[:, 0] += .049*y
    v -= .5*(v.max(0)+v.min(0))
    tri = faces(cols, rows)
    normals_ = normals(v, tri)
    if (v*normals_).sum() < 0:
        tri = tri[:, ::-1]
        normals_ *= -1
    seam = normals_.reshape(rows, cols, 3)
    seam[:, 0] = seam[:, -1] = unit(seam[:, 0]+seam[:, -1])
    # UV seam at zero yaw. Compress the texture towards the poles.
    uv = np.c_[a/(2*np.pi), .5-b/np.pi]
    with (OUT/"ledge.meshbin").open("wb") as out:
        out.write(struct.pack("<II", len(v), len(tri)))
        for field in (v, normals_, uv):
            field.astype("<f4").tofile(out)
        tri.astype("<i4").tofile(out)

    # Keep the cushion and stone in the same frame, including the tilted lip.
    d = hill(v, 12.)*.27+hill(v, 30.)*.17+hill(v, 72.)*.08
    richness = v[:, 1]*1.89+normals_[:, 1]*.26 + d*1.37 + .51*v[:, 2] - .45*v[:, 0]
    cover = ramp((richness-.44)/.35)
    lift = (.022+.013*hill(v, 44.)+.007*hill(v, 128.))*cover-.006
    pack("Rock", v+normals_*lift[:, None], tri[cover[tri].max(1)>.035], cover, 35900)


def oak(i):
    with (ART / "heartwood" / f"oak{i}.meshbin").open("rb") as file:
        count, size = struct.unpack("<II", file.read(8))
        v = np.fromfile(file, "<f4", count*3).reshape(-1, 3).astype(float)
        tri = np.fromfile(file, "<i4", size*3).reshape(-1, 3)
    n = normals(v, tri)
    y = v[:, 1]
    shade = .5*hill(v, 7.)+.31*hill(v, 16.)+.18*hill(v, 35.)+.08*hill(v, 65.)
    cover = ramp((.15+.41*n[:, 1]+shade-1.65*y)/.39)*ramp((y+.046)/.087)
    lift = (.034+.012*hill(v, 29.)+.009*hill(v, 60.))*cover-.008
    bed = v+n*lift[:, None]
    pack(f"Root{i}", bed, tri[cover[tri].max(1)>.08], cover, 2600 if i<2 else 0)


def patch(centre, width, depth, yaw, index, trail=False):
    # Bake height above soil. In the game each point follows the actual
    # terrain under it, including the banks on either side of the log.
    count = 67 if trail else 35
    q = np.linspace(-1.1, 1.1, count)
    u, w = np.meshgrid(q, q)
    u, w = u.ravel(), w.ravel()
    side = np.array([np.cos(yaw), 0., -np.sin(yaw)])
    v = centre+np.outer(u*width, side)+np.outer(w*depth, np.cross(side, UP))
    swell = hill(v+index, 13.)
    grain = hill(v, 40.)
    rim = np.hypot(u, w)-.18*swell-.067*grain-.026*hill(v, 98.)
    cover = ramp((1.02-rim)/.51)
    thickness = .045+.023*swell+.013*grain+.005*hill(v, 81.)
    if not trail:
        thickness += .039*hill(v, 21.)+.021
    v[:, 1] = cover*thickness-.012
    tri = faces(count, count)
    tri = tri[cover[tri].max(1)>.011]
    return v, tri, cover


def underfoot():
    specs = [(1.56,.5), (1.34,.22), (1.65,1.03), (1.92,1.19), (1.14,.85),
             (.92,-1.18), (-.72,-.38), (-1.16,1.36), (1.07,2.34), (-.83,3.25), (1.14,4.52)]
    parts, faces_, covers = [], [], []
    side = unit(np.array([.908, 0., .419]))
    for i, (x, z) in enumerate(specs):
        centre = side*x+np.cross(UP, side)*z-ACROSS*.62
        v, tri, cover = patch(centre, .39+.06*np.sin(i), .32+.07*np.cos(i), i*2.4, i)
        faces_.append(tri+sum(map(len, parts)))
        parts.append(v)
        covers.append(cover)
    pack("Soil", np.vstack(parts), np.vstack(faces_), np.hstack(covers), 5500)
    for i, (x, z, w, d, yaw) in enumerate([(-1.39,-.79,.41,.72,.45), (1.30,-1.84,.51,.61,1.05)]):
        v, tri, cover = patch(FORWARD*x+ACROSS*z, w, d, yaw, 11+i, True)
        v[:, 1] *= .72
        color = np.c_[.48+.22*hill(v, 26.), np.clip(v[:, 1]/.08, 0., 1.),
                      np.zeros(len(v)), np.ones(len(v))]
        pack(f"Trail{i}", v, tri, cover, 8300, color)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    stone()
    underfoot()
    for tree in range(7):
        oak(tree)
