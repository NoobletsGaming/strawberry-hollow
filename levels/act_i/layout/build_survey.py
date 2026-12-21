from pathlib import Path
import math, random
import sys
root=Path(__file__).resolve().parent.parent
rng=random.Random(276)
mats={
"GrassField":"72985c","GrassStripe":"81a468","Road":"777a70","RoadEdge":"b2a48b",
"Path":"d4b483","Trail":"b38c5d","Water":"64a7b0","Shore":"aa9b76",
"Wall":"e8bd83","Roof":"955849","Glass":"68949b","Door":"925f42",
"Rose":"d6879e","RoseLight":"edabb8","Bark":"725440","Leaf":"537c48",
"LeafLight":"729452","LeafDark":"446b44","White":"eee4c9","Fence":"6c775d",
"Blue":"709da5","Clay":"c88d70","Lilac":"a795ad","Cream":"dfc797",
"City":"a49b89","Gold":"d6ab65","Bank":"9c774e",
"Orange":"f18a2b","WingEdge":"82451f"}
lines=[]
def put(s): lines.append(s)
put('[gd_scene load_steps=%d format=3]' % (1+len(mats)+5+1))
put('\n[ext_resource type="PackedScene" path="res://levels/act_i/layout/house_blockout.tscn" id="HouseScene"]')
for k,v in mats.items():
    rgb=[int(v[i:i+2],16)/255 for i in (0,2,4)]
    put(f'\n[sub_resource type="StandardMaterial3D" id="M{k}"]\nalbedo_color = Color({rgb[0]:.4f}, {rgb[1]:.4f}, {rgb[2]:.4f}, 1)\nroughness = 0.85')
for typ,props in {
"BoxMesh":"size = Vector3(1, 1, 1)",
"SphereMesh":"radius = 0.5\nheight = 1.0\nradial_segments = 10\nrings = 5",
"CylinderMesh":"top_radius = 0.5\nbottom_radius = 0.5\nheight = 1.0\nradial_segments = 32",
"PrismMesh":"size = Vector3(1, 1, 1)"}.items():
    put(f'\n[sub_resource type="{typ}" id="{typ}"]\n{props}')
put('\n[sub_resource type="CylinderShape3D" id="LogShape"]\nradius = 0.6\nheight = 5.0')
# Mesh material is overridden per instance.
put('\n[node name="Survey" type="Node3D"]')
offset={}
def fmt(v): return 'Vector3('+', '.join(f'{x:.5f}' for x in v)+')'
def group(name, anchor=(0,0,0), parent='.'):
    put(f'\n[node name="{name}" type="Node3D" parent="{parent}"]\nposition = {fmt(anchor)}')
    path=name if parent=='.' else parent+'/'+name
    offset[path]=anchor
    return path
count={}
def mesh(parent, pos, scale, mat, typ="BoxMesh", rot=(0,0,0), name=None):
    count[parent]=count.get(parent,0)+1
    name=name or f'Part{count[parent]:03d}'
    a=offset.get(parent,(0,0,0))
    loc=tuple(pos[i]-a[i] for i in range(3))
    put(f'\n[node name="{name}" type="MeshInstance3D" parent="{parent}"]\nposition = {fmt(loc)}\nrotation = {fmt(rot)}\nscale = {fmt(scale)}\nmesh = SubResource("{typ}")\nmaterial_override = SubResource("M{mat}")')
# survey positions (east, north, height) to engine positions
def P(x,n,h): return (x,h,-n)
def box(p,x,n,h,w,d,t,m,rot=(0,0,0),name=None):
    mesh(p,P(x,n,h),(w,t,d),m,rot=rot,name=name)
def oval(p,x,n,h,w,d,t,m):
    mesh(p,P(x,n,h),(w,t,d),m,"CylinderMesh")
def seg(p,a,b,width,thick,mat):
    x,n,h=a; X,N,H=b
    dx=X-x; dz=-(N-n); dy=H-h
    dist=math.hypot(dx,dz)
    # local x points along segment, local z stays horizontal
    yaw=math.atan2(-dz,dx)
    pitch=math.atan2(dy,dist)
    # Euler YXZ (Godot default) local x elevation via roll around z
    mesh(p,P((x+X)/2,(n+N)/2,(h+H)/2),(math.hypot(dist,dy)+0.06,thick,width),mat,rot=(0,yaw,pitch))
def line(p,pts,w,t,m):
    for a,b in zip(pts,pts[1:]): seg(p,a,b,w,t,m)
    for x,n,h in pts[1:-1]: oval(p,x,n,h,w,w,t,m)
lake=group("Lake",P(-112,0,-1.2))
oval(lake,-112,0,-1.42,94,90,.24,"Shore")
oval(lake,-112,0,-1.19,92,88,.15,"Water")
# pier extends toward the lake
pier=group("Pier",P(-72,-21,0))
box(pier,-77,-21,-.42,15,2.5,.25,"Bark")
for i in range(12): box(pier,-84+i*1.25,-21,-.25,1.16,2.6,.14,"Path")
for x in (-83,-76,-69):
    for n in (-22,-20): box(pier,x,n,-.8,.24,.24,1.6,"Bark")
creek=group("Creek",P(0,0,0))
cp=[(-92,-31,-1.18),(23,-30,-.2),(79,-35,.15),(109,-22,.4),(133,-4,.65),(155,8,.8)]
line(creek,[(x,n,h-.10) for x,n,h in cp],4,.22,"Shore")
line(creek,cp,2.7,.13,"Water")
bridge=group("Footbridge",P(-25,-30,0))
box(bridge,-25,-30,.20,1.7,7,.18,"Bark")
for n in range(7):
    box(bridge,-25,-33+n,.32,1.8,.91,.10,"Path")
for x in (-25.8,-24.2):
    box(bridge,x,-30,1.1,.1,7,.12,"Bark")
    for n in (-33,-30,-27):
        box(bridge,x,n,.73,.1,.1,.85,"Bark")
road=group("Street")
drive=[(-145,123),(-110,80),(-85,50),(-67,37),(-60,20),(-60,0),(-55,-11),(-45,-14),(-15,-14),(-8,-12),(-8,-5)]
line(road,[(x,n,.035) for x,n in drive],6,.10,"RoadEdge")
line(road,[(x,n,.095) for x,n in drive],5,.08,"Road")
for (x,n),(X,N) in zip(drive,drive[1:]):
    length=math.hypot(X-x,N-n)
    for s in range(3,int(length)-2,8):
        u=s/length; v=min((s+2.6)/length,1)
        seg(road,(x+(X-x)*u,n+(N-n)*u,.145),(x+(X-x)*v,n+(N-n)*v,.145),.12,.025,"White")
# cul de sac and driveway
oval(road,-8,-6,.07,12,11,.12,"RoadEdge")
oval(road,-8,-6,.135,10.8,9.8,.08,"Road")
line(road,[(-8,-9,.10),(-1,-10,.10)],5,.10,"RoadEdge")
oval(road,-1,-10,.135,6.5,6.5,.08,"Road")
seg(road,(-8,-9,.16),(-1,-10,.16),4.4,.06,"Road")
box(road,-7,-2,.12,3.3,6,.08,"Path")

def house_at(p,x,n,w,d,h,wall,roof,detail=True):
    box(p,x,n,h/2,w,d,h,wall)
    # Prism ridge runs east west
    mesh(p,P(x,n,h+.75),(d+0.6,1.5,w+.6),roof,"PrismMesh",rot=(0,math.pi/2,0))
    if detail:
        box(p,x+w*.3,n-d/2-.045,1.1,1.15,.12,2.2,"Door")
        box(p,x-w*.23,n-d/2-.065,1.7,1.8,.14,1.25,"Glass")
        if h>4:
            box(p,x+w*.3,n-d/2-.07,4.45,1.5,.14,1.5,"Glass")
            box(p,x+w/2+.07,n-d/2+2,4.45,.14,1.3,1.5,"Glass")
put('\n[node name="House" parent="." instance=ExtResource("HouseScene")]')
# Path meets the porch steps.

# rectangular car proxy
box(road,-8,-5,.72,1.9,4.1,1.15,"Blue")
box(road,-8,-5,1.40,1.65,2.0,.65,"Glass")
# Private dirt spur terminates at the closed garden gate.
spur=group("GardenSpur")
line(spur,[(5.15,-1,.065),(6.6,-1,.065),(6.6,11,.065)],1.2,.10,"Trail")
neigh=group("Neighbourhood")
for i,(x,n) in enumerate([(-39,-7),(-29,-7),(-19,-7),(-45,1),(-32,4),(-20,6)]):
    house_at(neigh,x,n,6,6,3.5,["Cream","Clay","Wall","Lilac"][i%4],["Roof","City"][i%2])
city=group("City")
for i in range(4):
    for j in range(3):
        x=-161+i*11; n=137+j*8
        h=4+(i*3+j*2)%8
        box(city,x,n,h/2,7.5,5.5,h,["Blue","Clay","Lilac","Cream"][(i+j)%4])
pitch=group("Pitch",P(42,17,0))
box(pitch,42,17,.09,52,30,.08,"GrassField")
for i in range(0,8,2): box(pitch,16+(i+.5)*6.5,17,.14,6.5,29.8,.025,"GrassStripe")
def mark(a,b): seg(pitch,(*a,.17),(*b,.17),.13,.035,"White")
for a,b in [((16,2),(68,2)),((68,2),(68,32)),((68,32),(16,32)),((16,32),(16,2)),((42,2),(42,32))]: mark(a,b)
circle=[(42+4*math.cos(i*2*math.pi/32),17+4*math.sin(i*2*math.pi/32)) for i in range(33)]
for a,b in zip(circle,circle[1:]): mark(a,b)
for x,sign in [(16,1),(68,-1)]:
    for a,b in [((x,10),(x+sign*5,10)),((x+sign*5,10),(x+sign*5,24)),((x+sign*5,24),(x,24))]: mark(a,b)
    for n in (14,20): box(pitch,x,n,1.2,.18,.18,2.2,"White")
    box(pitch,x,17,2.28,.18,6.2,.18,"White")
# A loose ball remains beyond the near rail.
ball=group("Ball",P(42,-.5,0))
mesh(ball,P(42,-.5,.25),(.44,.44,.44),"White","SphereMesh")
loop=group("PitchLoop")
loop_corners=[(9,-5),(9,36),(78,36),(78,-5)]
line(loop,[(x,n,.19) for x,n in loop_corners],1.8,.10,"Path")
walk=group("Walk")
seg(walk,(3,0,-.46),(3,-2.6,-.46),1.8,.10,"Path")
seg(walk,(3,-2.6,-.41),(3,-5,-.45),1.8,.10,"Path")
seg(walk,(3,-5,-.45),(10,-5,.10),1.8,.10,"Path")
line(walk,[(10,-5,.10),(78,-5,.10),(84,-5,.10)],1.8,.10,"Path")
# One fence surrounds the pitch, inside the walking loop.
fence_corners=[(11,-3),(73,-3),(73,34),(11,34),(11,-3)]
for (x,n),(X,N) in zip(fence_corners,fence_corners[1:]):
    seg(walk,(x,n,.85),(X,N,.85),.16,.16,"Bark")
    steps=math.ceil(math.hypot(X-x,N-n)/3)
    for i in range(steps):
        u=i/steps
        box(walk,x+(X-x)*u,n+(N-n)*u,.44,.12,.12,.88,"Bark")
gate=group("ResidentialGate",P(-60,0,0))
for x in (-63,-57):
    box(gate,x,0,.9,.4,.4,1.8,"Bark")
# Leaves swung clear of the road.
for x in (-63,-57):
    box(gate,x,1.6,.85,.13,3.2,.13,"Bark")
    box(gate,x,1.6,1.45,.13,3.2,.13,"Bark")
tree=group("FloweringTree",P(69,-7.8,0))
box(tree,69,-7.8,1.6,.65,.65,3.2,"Bark")
# Uneven sprays keep the blossom silhouette distinct at the window.
for x,n,h,w,d,t,m in [(69,-7.8,4.4,3.4,3.2,2.3,"Rose"),(67.4,-7.8,4.1,2.5,2.8,1.7,"RoseLight"),
                       (70.3,-7.5,4.9,2.8,3,2.2,"RoseLight"),(69.1,-8.0,5.55,1.8,2.0,1.5,"Rose")]:
    mesh(tree,P(x,n,h),(w,t,d),m,"SphereMesh")
for x,n,h in ((67.1,-8.4,4.4),(67.9,-8.8,4.8),(68.6,-8.9,4.2),
              (69.4,-9.0,4.8),(70.2,-8.8,5.4),(71.1,-7.9,4.8),(69.0,-8.7,5.9)):
    mesh(tree,P(x,n,h),(.65,.48,.62),"RoseLight","SphereMesh")
    for k in range(3):
        a=k*math.tau/3
        mesh(tree,P(x+.22*math.cos(a),n-.22,h+.20*math.sin(a)),(.23,.18,.22),"Rose","SphereMesh")
trail=group("Trail")
pts=[(84,-5),(101,-5),(115,2),(122,15),(132,22),(145,23),(151,38),(161,49),(176,53),(184,66),(198,77),(211,79)]
line(trail,[(x,n,.09) for x,n in pts],1.8,.12,"Trail")
log=group("Log",P(115,2,0))
# CylinderMesh and CylinderShape3D both use the local Y axis.
# Rotate the body so the trunk lies across the incoming trail.
put(f'\n[node name="Trunk" type="StaticBody3D" parent="{log}"]\nposition = Vector3(0, 0.1, 0)\nrotation = Vector3(0, {math.atan2(7,14):.5f}, 0)')
put(f'\n[node name="Bark" type="MeshInstance3D" parent="{log}/Trunk"]\nrotation = Vector3({math.pi/2:.5f}, 0, 0)\nscale = Vector3(1.2, 5, 1.2)\nmesh = SubResource("CylinderMesh")\nmaterial_override = SubResource("MBark")')
put(f'\n[node name="Collision" type="CollisionShape3D" parent="{log}/Trunk"]\nrotation = Vector3({math.pi/2:.5f}, 0, 0)\nshape = SubResource("LogShape")')
# A stationary orange stand-in marks the invitation in the survey.
butterfly=group("InvitationButterfly",P(65,-5,1.35))
mesh(butterfly,P(65,-5,1.35),(.055,.07,.26),"WingEdge","SphereMesh")
for side in (-1,1):
    mesh(butterfly,P(65+side*.15,-5,1.39),(.28,.045,.31),"WingEdge","SphereMesh",rot=(0,0,side*.36))
    mesh(butterfly,P(65+side*.15,-5,1.41),(.23,.045,.26),"Orange","SphereMesh",rot=(0,0,side*.36))
bank=group("Bank",P(211,79,0))
# Terrain supplies the bank surface. A slab obscured the miniature lens.
# The separate miniature study owns the root and ribbon at the surveyed mark.
(root/"layout/survey.tscn").write_text('\n'.join(lines)+'\n')
# Level composition and camera positions. Camera local -Z points toward target.
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def norm(a):
    l=math.sqrt(sum(v*v for v in a)); return tuple(v/l for v in a)
def camera_rotation(pos, target):
    z = norm(tuple(pos[i] - target[i] for i in range(3)))
    return fmt((-math.asin(z[1]), math.atan2(z[0], z[2]), 0))
s=['[gd_scene load_steps=7 format=3]',
'[ext_resource type="PackedScene" path="res://levels/act_i/terrain.tscn" id="1_terrain"]',
'[ext_resource type="PackedScene" path="res://levels/act_i/layout/survey.tscn" id="2_survey"]',
'[ext_resource type="PackedScene" path="res://levels/act_i/layout/woodland.tscn" id="3_woodland"]',
'[ext_resource type="PackedScene" path="res://levels/act_i/layout/miniature_study.tscn" id="4_miniature"]',
'[sub_resource type="Environment" id="Env"]\nbackground_mode = 1\nbackground_color = Color(0.72, 0.80, 0.73, 1)\nambient_light_source = 2\nambient_light_color = Color(0.88, 0.92, 0.82, 1)\nambient_light_energy = 0.85\nfog_enabled = true\nfog_light_color = Color(0.66, 0.77, 0.76, 1)\nfog_density = 0.0035',
'[sub_resource type="Environment" id="ReviewEnv"]\nbackground_mode = 1\nbackground_color = Color(0.72, 0.80, 0.73, 1)\nambient_light_source = 2\nambient_light_color = Color(0.88, 0.92, 0.82, 1)\nambient_light_energy = 0.85',
'[node name="ActI" type="Node3D"]',
'[node name="Terrain" parent="." instance=ExtResource("1_terrain")]',
'[node name="Survey" parent="." instance=ExtResource("2_survey")]',
'[node name="NaturalBoundaries" parent="." instance=ExtResource("3_woodland")]',
'[node name="MiniatureStudy" parent="." instance=ExtResource("4_miniature")]',
'[node name="Environment" type="WorldEnvironment" parent="."]\nenvironment = SubResource("Env")',
'[node name="Sun" type="DirectionalLight3D" parent="."]\nrotation = Vector3(-0.88, -0.65, 0)\nlight_color = Color(1, 0.89, 0.73, 1)\nlight_energy = 1.15\nshadow_enabled = true\ndirectional_shadow_max_distance = 650.0']
for name,pos,target,size,current in [
("ReviewCamera",(105,360,365),(20,0,-15),315,True),
("StreetReview",(-26,48,57),(-10,0,0),45,False),
("FieldReview",(95,61,73),(40,0,-13),76,False),
("WoodlandReview",(248,88,12),(173,0,-48),100,False)]:
    s.append(f'[node name="{name}" type="Camera3D" parent="."]\nposition = {fmt(pos)}\nrotation = {camera_rotation(pos,target)}\nenvironment = SubResource("ReviewEnv")\nprojection = 1\nsize = {size}.0\ncurrent = {str(current).lower()}')
s.append('[node name="WindowReview" type="Camera3D" parent="."]\nposition = Vector3(4.2, 4.25, -2)\nrotation = Vector3(0, -1.62316, 0)\nkeep_aspect = 0\nfov = 56.0\ncurrent = false')
s.append('[node name="PhotoReview" type="Camera3D" parent="."]\nposition = Vector3(0, 0.65, 8.5)\nrotation = Vector3(0.261799, 0, 0)\nkeep_aspect = 0\nfov = 80.0\ncurrent = false')
if "--survey-only" not in sys.argv:
    (root/"act_i.tscn").write_text('\n\n'.join(s)+'\n')
