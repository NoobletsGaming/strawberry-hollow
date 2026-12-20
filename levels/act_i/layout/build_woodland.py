"""Build the Act I woodland study from the relief generator's float32 height grid.

Survey coordinates are east/north in metres. Godot coordinates are east/up/-north.
Run with --height-grid /tmp/act1-276-height-grid.f32 after generating relief.
"""
import argparse
from array import array
import math
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parent
parser = argparse.ArgumentParser()
parser.add_argument("--height-grid", required=True, type=Path)
args = parser.parse_args()
heights = array("f")
with args.height_grid.open("rb") as f:
    heights.fromfile(f, 448 * 320)
if sys.byteorder != "little":
    heights.byteswap()
if len(heights) != 448 * 320:
    raise ValueError("Expected a 448 by 320 little-endian float32 grid")

def ground(x, n):
    u, v = x + 192, 192 - n
    if not (0 <= u < 447 and 0 <= v < 319):
        raise ValueError((x, n))
    i, j = int(u), int(v)
    a, b = u - i, v - j
    return sum(heights[(j + dy) * 448 + i + dx] * wx * wy
               for dx, wx in ((0, 1-a), (1, a))
               for dy, wy in ((0, 1-b), (1, b)))

def distance(x, n, points):
    best = float("inf")
    for (a,b),(c,d) in zip(points, points[1:]):
        t = max(0, min(1, ((x-a)*(c-a)+(n-b)*(d-b))/((c-a)**2+(d-b)**2)))
        best = min(best, math.hypot(x-a-t*(c-a), n-b-t*(d-b)))
    return best

drive = [(-145,123),(-110,80),(-85,50),(-67,37),(-60,20),(-60,0),
         (-55,-11),(-45,-14),(-15,-14),(-8,-12),(-8,-5)]
trail = [(3,0),(3,-5),(84,-5),(101,-5),(115,2),(122,15),(132,22),
         (145,23),(151,38),(161,49),(176,53),(184,66),(198,77),(211,79),(217,79)]
loop = [(9,-5),(9,36),(78,36),(78,-5)]
creek = [(-92,-31),(23,-30),(79,-35),(109,-22),(133,-4),(155,8)]
rng = random.Random(27603)
out = ['[gd_scene format=3]']
def put(s):
    out.append(s)
def vec(x,y,z):
    return f"Vector3({x:.4f}, {y:.4f}, {z:.4f})"
def color(rgb):
    return "Color(" + ", ".join(f"{int(rgb[i:i+2],16)/255:.4f}" for i in (0,2,4)) + ", 1)"
for name, rgb in {
    "Deep":"426c57", "Middle":"577e60", "Light":"75946a", "Distant":"648674",
    "Stem":"705543", "ShrubDark":"496e50", "ShrubLight":"789562",
    "Wood":"806348"}.items():
    put(f'\n[sub_resource type="StandardMaterial3D" id="Mat{name}"]\nalbedo_color = {color(rgb)}\nroughness = 0.92')
for name in ("Deep","Middle","Light","Distant","ShrubDark","ShrubLight"):
    put(f'\n[sub_resource type="SphereMesh" id="Mesh{name}"]\nmaterial = SubResource("Mat{name}")\nradius = 0.5\nheight = 1.0\nradial_segments = 8\nrings = 4')
for name in ("Stem","Branch"):
    put(f'\n[sub_resource type="CylinderMesh" id="Mesh{name}"]\nmaterial = SubResource("MatStem")\ntop_radius = 0.32\nbottom_radius = 0.5\nheight = 1.0\nradial_segments = 7\nrings = 1')
put('\n[sub_resource type="BoxMesh" id="BoxMesh"]\nmaterial = SubResource("MatWood")\nsize = Vector3(1, 1, 1)')

buffers = {k: [] for k in ("Deep","Middle","Light","Distant","Stem","Branch","ShrubDark","ShrubLight")}
collisions = []
trees = []
# MultiMesh buffers use row-major 3x4 transforms.
def instance(name, pos, scale, yaw=0):
    c,s = math.cos(yaw), math.sin(yaw)
    x,y,z = scale
    buffers[name].extend((c*x,0,s*z,pos[0], 0,y,0,pos[1], -s*x,0,c*z,pos[2]))
def branch(a,b,width):
    d = [b[i]-a[i] for i in range(3)]
    length = math.sqrt(sum(q*q for q in d))
    y = [q/length for q in d]
    # Orthogonal basis with local Y along the branch.
    x = [y[1],-y[0],0]
    norm = math.sqrt(sum(q*q for q in x))
    if norm < .001:
        x = [1,0,0]
    else:
        x = [q/norm for q in x]
    z = [x[1]*y[2]-x[2]*y[1], x[2]*y[0]-x[0]*y[2], x[0]*y[1]-x[1]*y[0]]
    for i in range(3):
        buffers["Branch"].extend((x[i]*width,y[i]*length,z[i]*width,(a[i]+b[i])/2))

# Keep the roadside opening wide enough to frame the pier from the approach.
pier_view = [(-85,50),(-77,-21)]
def excluded(x,n):
    # Maintain the field, rail, dwelling and the open views through the window.
    if -52 < x < 10 and -21 < n < 16: return True
    if 5 < x < 83 and -11 < n < 41: return True
    if -174 < x < -115 and 130 < n < 161: return True  # city blocks
    if ((x+112)/49)**2 + (n/47)**2 < 1: return True
    if distance(x,n,drive) < 7: return True
    if distance(x,n,pier_view) < 5: return True
    if distance(x,n,trail) < 4.4: return True
    if distance(x,n,loop) < 3: return True
    if distance(x,n,creek) < 3.8: return True
    if math.hypot(x-217,n-79) < 5: return True
    return False

# Staggered jittered stands, with varying crowns and asymmetric lower branches.
for row, n0 in enumerate(range(-118,185,8)):
    for x0 in range(-182,249,8):
        x = x0 + (4 if row%2 else 0) + rng.uniform(-2.5,2.5)
        n = n0 + rng.uniform(-2.5,2.5)
        if x > 249 or excluded(x,n): continue
        # Natural clearings in the peripheral woodland.
        if rng.random() < (.52 if x < -55 and n > -38 else .09): continue
        trees.append((x,n))
        h = ground(x,n) - .18
        tall = rng.uniform(7,11) if x < -55 and n > -38 else rng.uniform(9,16)
        width = rng.uniform(5.2,8.0)
        z = -n
        yaw = rng.uniform(0,math.tau)
        trunk = rng.uniform(.6,1.0)
        instance("Stem",(x,h+tall*.27,z),(trunk,tall*.54,trunk),yaw)
        if distance(x,n,trail) < 28 or distance(x,n,loop) < 15 or distance(x,n,drive) < 15:
            collisions.append((x,h+tall*.27,z,trunk,tall*.54))
        # Broad high crown and smaller uneven sprays below it.
        tone = rng.choice(("Middle","Light","Light")) if x < -55 and n > -38 else rng.choice(("Deep","Middle","Middle","Light"))
        instance(tone,(x,h+tall*.77,z),(width*.91,tall*.42,width),yaw)
        for k in range(3):
            angle = yaw + k*math.tau/3 + rng.uniform(-.3,.3)
            dx, dz = math.cos(angle)*width*.28, math.sin(angle)*width*.28
            cy = h+tall*rng.uniform(.63,.78)
            end = (x+dx,cy,z+dz)
            branch((x,h+tall*.38,z),end,trunk*.42)
            instance(rng.choice((tone,"Middle","Deep")),end,
                     (width*rng.uniform(.56,.78),tall*rng.uniform(.24,.34),width*.67),angle)
        # Bushes in the lower gaps. Keep the walkable trail clear.
        for k in range(rng.randint(1,3)):
            sx = x+rng.uniform(-2.8,2.8)
            sn = n+rng.uniform(-2.8,2.8)
            if distance(sx,sn,trail)<2.1 or distance(sx,sn,loop)<1.8 or distance(sx,sn,drive)<3.8 or distance(sx,sn,creek)<2 or distance(sx,sn,pier_view)<4: continue
            sh = ground(sx,sn)
            instance(rng.choice(("ShrubDark","ShrubLight")),(sx,sh+.38,-sn),
                     (rng.uniform(1.1,2.5),rng.uniform(.9,1.8),rng.uniform(1.1,2.1)),rng.uniform(0,math.tau))

# Dense low planting at both rail returns, outside the playing surface and walk.
for x0 in (12.8,71.2):
    for i in range(23):
        x = x0+rng.uniform(-.25,.25)
        n = -1+i*1.5+rng.uniform(-.3,.3)
        h = ground(x,n)
        instance(rng.choice(("ShrubDark","ShrubLight")),(x,h+.48,-n),
                 (1.6,rng.uniform(1.2,1.7),1.8),rng.uniform(0,math.tau))
# Low garden edge follows the residential road. Leave driveway and gate open.
for x in range(-54,-13):
    n = -19 + rng.uniform(-.25,.25)
    h = ground(x,n)
    instance(rng.choice(("ShrubDark","ShrubLight")),(x,h+.28,-n),
             (1.4,rng.uniform(.7,1.0),1.3),rng.uniform(0,math.tau))
# Screening at the shore leaves the pier and selected road reveal open.
for i in range(135):
    a = rng.uniform(0,math.tau)
    x = -112+math.cos(a)*rng.uniform(47,51)
    n = math.sin(a)*rng.uniform(45,49)
    if distance(x,n,drive)<7 or distance(x,n,pier_view)<4 or math.hypot(x+77,n+21)<13: continue
    h=ground(x,n)
    instance(rng.choice(("ShrubDark","ShrubLight")),(x,h+.48,-n),
             (2.1,1.5,2.0),rng.uniform(0,math.tau))

# Fill the skyline beyond the landing with offset stands on the distant rise.
# Keep the lower basin open and retain irregular spaces between the crowns.
added = 0
for row, x0 in enumerate((235,244,252)):
    for n0 in range(57,103,7):
        x = min(253.6, x0+rng.uniform(-1.6,1.6))
        n = n0 + (3.5 if row%2 else 0) + rng.uniform(-1.4,1.4)
        if any(math.hypot(x-tx,n-tn)<4.6 for tx,tn in trees): continue
        trees.append((x,n))
        added += 1
        h = ground(x,n)-.18
        z = -n
        tall = rng.uniform(9,14)
        width = rng.uniform(5.5,7.8)
        trunk = rng.uniform(.65,.95)
        yaw = rng.uniform(0,math.tau)
        instance("Stem",(x,h+tall*.27,z),(trunk,tall*.54,trunk),yaw)
        collisions.append((x,h+tall*.27,z,trunk,tall*.54))
        instance("Distant",(x,h+tall*.77,z),(width*.91,tall*.42,width),yaw)
        for k in range(3):
            angle = yaw+k*math.tau/3+rng.uniform(-.3,.3)
            end = (x+math.cos(angle)*width*.28,h+tall*rng.uniform(.63,.78),
                   z+math.sin(angle)*width*.28)
            branch((x,h+tall*.38,z),end,trunk*.42)
            instance(rng.choice(("Distant","Middle")),end,
                     (width*rng.uniform(.56,.78),tall*rng.uniform(.24,.34),width*.67),angle)

# Small groups of low growth interrupt the horizon between the far trunks.
for x0, n0 in ((247,62),(251,71),(247,80),(252,87),(247,96)):
    for j in range(3):
        x = min(253.8, x0+rng.uniform(-1.5,1.5))
        n = n0 + (j-1)*2.0+rng.uniform(-.7,.7)
        h = ground(x,n)
        instance("Distant",(x,h+1.15,-n),
                 (rng.uniform(2.4,3.6),rng.uniform(2.6,3.8),rng.uniform(2.6,3.8)),
                 rng.uniform(0,math.tau))
        instance("ShrubDark",(x-.5,h+.5,-n+.7),(1.8,1.4,2.0),rng.uniform(0,math.tau))

for name, data in buffers.items():
    count = len(data)//12
    buf = ", ".join(f"{v:.4f}" for v in data)
    put(f'\n[sub_resource type="MultiMesh" id="MM{name}"]\ntransform_format = 1\nmesh = SubResource("Mesh{name}")\ninstance_count = {count}\nbuffer = PackedFloat32Array({buf})')
# Bake dimensions into shapes so physics never sees nonuniform scaling.
shape_resources = []
shape_ids = {}
def shape(kind, dimensions):
    key = (kind, tuple(round(v, 4) for v in dimensions))
    if key not in shape_ids:
        name = f"Shape{len(shape_ids)}"
        shape_ids[key] = name
        if kind == "cylinder":
            radius, height = key[1]
            data = f'\n[sub_resource type="CylinderShape3D" id="{name}"]\nradius = {radius}\nheight = {height}'
        else:
            x,y,z = key[1]
            data = f'\n[sub_resource type="BoxShape3D" id="{name}"]\nsize = {vec(x,y,z)}'
        shape_resources.append(data)
    return shape_ids[key]
put('\n[node name="Woodland" type="Node3D"]')
for group, names in (("Canopy",("Deep","Middle","Light","Distant")),("Trunks",("Stem","Branch")),
                     ("Understory",("ShrubDark","ShrubLight"))):
    put(f'\n[node name="{group}" type="Node3D" parent="."]')
    for name in names:
        put(f'\n[node name="{name}" type="MultiMeshInstance3D" parent="{group}"]\nmultimesh = SubResource("MM{name}")')
put('\n[node name="TreeCollision" type="StaticBody3D" parent="."]')
for i,(x,y,z,w,h) in enumerate(collisions):
    shape_id = shape("cylinder", (w/2,h))
    put(f'\n[node name="Trunk{i}" type="CollisionShape3D" parent="TreeCollision"]\nposition = {vec(x,y,z)}\nshape = SubResource("{shape_id}")')

# A closed gate across the private spur, with adjoining rails.
put('\n[node name="GardenEdge" type="StaticBody3D" parent="."]')
serial = 0
def timber(x,n,y,w,d,h):
    global serial
    serial += 1
    tag = f"Timber{serial}"
    put(f'\n[node name="{tag}" type="MeshInstance3D" parent="GardenEdge"]\nposition = {vec(x,y,-n)}\nscale = {vec(w,h,d)}\nmesh = SubResource("BoxMesh")')
    box_collision = shape("box", (w,h,d))
    put(f'\n[node name="{tag}Collision" type="CollisionShape3D" parent="GardenEdge"]\nposition = {vec(x,y,-n)}\nshape = SubResource("{box_collision}")')
def collision(x,n,y,w,d,h):
    global serial
    serial += 1
    box_collision = shape("box", (w,h,d))
    put(f'\n[node name="RailCollision{serial}" type="CollisionShape3D" parent="GardenEdge"]\nposition = {vec(x,y,-n)}\nshape = SubResource("{box_collision}")')

# Match the survey's pitch rail and posts. The gaps below the rail remain open.
corners = [(11,-3),(73,-3),(73,34),(11,34),(11,-3)]
for (x,n),(xx,nn) in zip(corners,corners[1:]):
    length = math.hypot(xx-x,nn-n)
    if n == nn:
        collision((x+xx)/2,n,.85,length+.06,.16,.16)
    else:
        collision(x,(n+nn)/2,.85,.16,length+.06,.16)
    steps = math.ceil(length/3)
    for i in range(steps):
        u = i/steps
        collision(x+(xx-x)*u,n+(nn-n)*u,.44,.12,.12,.88)
# A closed pedestrian gate protects the narrow side garden beside the house.
for x in (5.4,7.8):
    timber(x,6,ground(x,6)+.65,.20,.20,1.3)
for y in (.38,.83):
    timber(6.6,6,ground(6.6,6)+y,2.4,.14,.16)
for x in (5.7,6.0,6.3,6.6,6.9,7.2,7.5):
    timber(x,6,ground(x,6)+.65,.09,.12,.95)
for n in (0,2,4,8,10,11):
    timber(7.8,n,ground(7.8,n)+.55,.16,.16,1.1)
for a,b in ((0,6),(6,11)):
    for y in (.4,.85):
        timber(7.8,(a+b)/2,ground(7.8,(a+b)/2)+y,.12,b-a,.14)
first_node = next(i for i, entry in enumerate(out) if entry.startswith("\n[node"))
out[first_node:first_node] = shape_resources
(ROOT/"woodland.tscn").write_text("\n".join(out)+"\n")
print("Woodland instances", {k: len(v)//12 for k,v in buffers.items()}, "trunk collisions",len(collisions), "distant stands", added)
