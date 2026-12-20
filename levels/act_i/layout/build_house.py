"""Generate the temporary, metre-scale Act I house study. Survey axes are east/north/height."""
from pathlib import Path
import math

OUT = Path(__file__).with_name("house_blockout.tscn")
colors = {
    "Siding":"e8bd67", "SidingShade":"d5a454", "Trim":"f3e2ae",
    "Roof":"805343", "RoofEdge":"624137", "Door":"628265", "Brass":"c89b49",
    "Wood":"a46d40", "Floor":"c89155", "FloorLight":"d5a466",
    "FloorDark":"ba8149", "Rail":"895631", "Plaster":"e5c99a",
    "Sofa":"76977a", "Fabric":"8faa8a", "Dark":"393c38", "Screen":"526468",
    "Counter":"a4ad86", "Cream":"f4e5c1", "Yellow":"e6b642",
    "Quilt":"efca5c", "Box":"bd8955", "Pink":"c56c73", "Leaf":"608052",
    "Curtain":"f0dbaa", "Glass":"89b2ad"
}
resources=[]
for name, color in colors.items():
    rgb=[int(color[i:i+2],16)/255 for i in (0,2,4)]
    resources.append(f'[sub_resource type="StandardMaterial3D" id="M{name}"]\nalbedo_color = Color({rgb[0]:.5f}, {rgb[1]:.5f}, {rgb[2]:.5f}, 1)\nroughness = 0.85')
resources.append('[sub_resource type="BoxMesh" id="Box"]\nsize = Vector3(1, 1, 1)')
resources.append('[sub_resource type="SphereMesh" id="Ball"]\nradius = 0.5\nheight = 1.0\nradial_segments = 12\nrings = 6')
resources.append('[sub_resource type="CylinderMesh" id="Branch"]\ntop_radius = 0.28\nbottom_radius = 0.5\nheight = 1.0\nradial_segments = 8')
resources.append('[sub_resource type="PrismMesh" id="Prism"]\nsize = Vector3(1, 1, 1)')
shapes={}
nodes=['[node name="House" type="Node3D"]']
counts={}
def v(a): return 'Vector3('+', '.join(f'{x:.6f}' for x in a)+')'
def p(x,n,h): return (x,h,-n)
def group(name):
    nodes.append(f'[node name="{name}" type="Node3D" parent="."]')
    return name
def part(parent, x,n,h, w,d,t, mat, rot=(0,0,0), mesh="Box", name=None):
    counts[parent]=counts.get(parent,0)+1
    name=name or f'Part{counts[parent]:03}'
    nodes.append(f'[node name="{name}" type="MeshInstance3D" parent="{parent}"]\nposition = {v(p(x,n,h))}\nrotation = {v(rot)}\nscale = {v((w,t,d))}\nmesh = SubResource("{mesh}")\nmaterial_override = SubResource("M{mat}")')
def solid(parent,x,n,h,w,d,t,mat,rot=(0,0,0),name=None):
    counts[parent]=counts.get(parent,0)+1
    name=name or f'Solid{counts[parent]:03}'
    key=tuple(round(a,6) for a in (w,t,d))
    if key not in shapes: shapes[key]=f'Shape{len(shapes)}'
    nodes.append(f'[node name="{name}" type="StaticBody3D" parent="{parent}"]\nposition = {v(p(x,n,h))}\nrotation = {v(rot)}')
    if name not in ("StairRamp", "PorchWalkRamp") and not name.startswith("GuardCollision"): nodes.append(f'[node name="Mesh" type="MeshInstance3D" parent="{parent}/{name}"]\nscale = {v((w,t,d))}\nmesh = SubResource("Box")\nmaterial_override = SubResource("M{mat}")')
    nodes.append(f'[node name="Collision" type="CollisionShape3D" parent="{parent}/{name}"]\nshape = SubResource("{shapes[key]}")')
def bar(g,x,n,h,X,N,H,width,depth,mat):
    dx=X-x; dn=N-n; dh=H-h
    yaw=math.atan2(dn,dx)
    pitch=math.atan2(dh,math.hypot(dx,dn))
    part(g,(x+X)/2,(n+N)/2,(h+H)/2,math.sqrt(dx*dx+dn*dn+dh*dh)+width,depth,width,mat,(0,yaw,pitch))
def floor(g,x,n,w,d,top,base_start=None):
    start=x-w/2 if base_start is None else base_start
    end=x+w/2
    solid(g,(start+end)/2,n,top-.13,end-start,d,.24,"Wood")
    rows=math.ceil(d/.24)
    for j in range(rows):
        dn=d/rows
        nn=n-d/2+(j+.5)*dn
        part(g,x,nn,top-.005,w,dn-.004,.01,["Floor","FloorLight","Floor","FloorDark"][j%4])
        # Staggered end joints, kept flush with the walking surface.
        for xx in range(1,math.ceil(w/2.4)):
            q=x-w/2+xx*2.4-(j%3)*.7
            if x-w/2+.1 < q < x+w/2-.1:
                part(g,q,nn,top+.0005,.009,dn-.01,.001,"FloorDark")

shell=group("Shell")
floor(shell,0,4,10,8,0)
# Exterior walls, split around the south door and windows.
def wall(x,n,h,w,d,t):
    solid(shell,x,n,h,w,d,t,"Siding")
def south(x1,x2,z1,z2):
    if x2>x1 and z2>z1: wall((x1+x2)/2,0,(z1+z2)/2,x2-x1,.18,z2-z1)
south(-5,-3.2,0,6); south(-1.4,2.4,0,3); south(3.6,5,0,3)
south(-3.2,-1.4,0,1.1); south(-3.2,-1.4,2.35,6)
south(2.4,3.6,2.2,3); south(-1.4,2.3,3,6)
south(3.7,5,3,6); south(2.3,3.7,3,3.7); south(2.3,3.7,5.2,6)
# Door centre is exactly x=3. South opening above ground floor.
# Restore the ground-floor panel left of the entrance.
south(-1.4,2.4,0,3)
solid(shell,-4.91,4,3,.18,8,6,"Siding")
solid(shell,0,7.91,3,10,.18,6,"Siding")
def east(n1,n2,h1,h2):
    solid(shell,4.91,(n1+n2)/2,(h1+h2)/2,.18,n2-n1,h2-h1,"Siding")
east(0,8,0,3); east(0,1.4,3,6); east(2.6,8,3,6)
east(1.4,2.6,3,3.7); east(1.4,2.6,5.2,6)
# Thin siding courses stop at openings.
for i in range(1,25):
    h=i*.24
    spans=[(-5,2.4),(3.6,5)] if h<2.2 else [(-5,5)]
    if 1.1<h<2.35: spans=[(a,b) for lo,hi in spans for a,b in [(lo,min(hi,-3.2)),(max(lo,-1.4),hi)] if b>a]
    if 3.7<h<5.2: spans=[(a,b) for lo,hi in spans for a,b in [(lo,min(hi,2.4)),(max(lo,3.6),hi)] if b>a]
    for a,b in spans: part(shell,(a+b)/2,-.098,h,b-a,.018,.018,"SidingShade")
    spans=[(0,1.4),(2.6,8)] if 3.7<h<5.2 else [(0,8)]
    for a,b in spans: part(shell,5.005,(a+b)/2,h,.018,b-a,.018,"SidingShade")
# Roof ridge east-west, with visible end gables.
part(shell,0,4,6.72,8.4,10.5,1.5,"Roof",(0,math.pi/2,0),"Prism")
for n in (-.18,8.18):
    part(shell,0,n,6.02,10.6,.13,.18,"RoofEdge")
for x in (-4.98,4.98):
    part(shell,x,4,6.0,.13,8.3,.17,"Trim")

porch=group("Porch")
solid(porch,0,-1,-.15,10,2,.28,"Wood")
for i in range(42):
    part(porch,-5+(i+.5)*10/42,-1,-.007,10/42-.008,2,.014,["Floor","FloorLight","Floor"][i%3])
solid(porch,3,-2.15,-.23,1.8,.3,.16,"Floor")
solid(porch,3,-2.45,-.38,1.8,.3,.15,"Floor")
# Shed roof sits above the entrance and below the upper window.
part(porch,0,-1,2.85,10.6,2.3,.16,"Roof",(-.12,0,0))
for x in (-4.75,-1.6,1.6,4.75):
    solid(porch,x,-1.88,1.36,.15,.15,2.72,"Trim")
    part(porch,x,-1.88,.16,.24,.24,.32,"Wood")
for x1,x2 in [(-4.75,-1.6),(-1.6,1.6),(4,4.75)]:
    bar(porch,x1,-1.88,.9,x2,-1.88,.9,.09,.09,"Trim")
    for j in range(1,math.ceil((x2-x1)/.32)):
        xx=x1+(x2-x1)*j/math.ceil((x2-x1)/.32)
        part(porch,xx,-1.88,.45,.045,.045,.9,"Trim")
# Hinged inward on the east jamb, open 90 degrees.
door=group("FrontDoor")
solid(door,3.56,.57,1.1,.10,1.14,2.2,"Door")
part(door,3.49,1.04,1.03,.13,.12,.12,"Brass",mesh="Ball")
for h in (.5,1.25): part(door,3.497,.57,h,.025,.82,.48,"SidingShade")
for x in (2.37,3.63): part(door,x,-.105,1.1,.12,.15,2.25,"Trim")
part(door,3,-.105,2.23,1.38,.15,.12,"Trim")
# South window frame, with soft curtain leaves and a clear centre.
front=group("SouthWindow")
def south_frame(g,x,n,h,w,t):
    for xx in (x-w/2,x+w/2,x): part(g,xx,n,h,.065,.12,t,"Trim")
    for hh in (h-t/2,h+t/2): part(g,x,n,hh,w+.07,.12,.07,"Trim")
south_frame(front,3,-.10,4.45,1.4,1.5)
south_frame(front,-2.3,-.10,1.725,1.8,1.25)
for x in (2.4,3.6):
    part(front,x,.12,4.44,.22,.055,1.43,"Curtain")
# Upper floor is split around the north stair well.
upper=group("UpperFloor")
floor(upper,0,3.22,10,6.44,3)
floor(upper,-4.46,7.22,1.08,1.56,3)
floor(upper,2.73,7.22,4.54,1.56,3,base_start=1.5)
stairs=group("Stairs")
for i in range(17):
    x=-3.7+(i+.5)*.25
    top=(i+1)*3/18
    part(stairs,x,7.15,top/2,.25,1.08,top,"Wood")
    part(stairs,x,7.15,top-.025,.27,1.08,.05,"FloorLight")
# A single continuous sloped collider follows the full flight.
theta=math.atan2(3,3.88)
# The walk surface reaches the landing before the floor collider begins.
# This leaves room for the character capsule at the top of the flight.
solid(".",-1.76+math.sin(theta)*.10,7.15,1.5-math.cos(theta)*.10,
      math.hypot(3.88,3),1.0,.2,"Wood",(0,0,theta),name="StairRamp")
solid(".",.85,7.20,2.90,1.34,1.60,.20,"Wood",name="GuardCollisionLanding")
for n in (6.60,7.70):
    solid(".", -1.575, n, 1.5+.92, math.hypot(4.25,3), .09, .09,
          "Rail", (0,0,theta), name="GuardCollisionRail"+str(int(n*100)))
    bar(stairs,-3.7,n,.92,.55,n,3.92,.09,.09,"Rail")
    for i in range(7):
        u=i/6
        part(stairs,-3.7+4.25*u,n,3*u+.46,.065,.065,.92,"Rail")
bar(stairs,-3.9,6.40,3.95,.55,6.40,3.95,.09,.09,"Rail")
solid(".", -1.675, 6.40, 3.49, 4.45, .075, .98, "Rail", name="GuardCollision")
for i in range(15):
    part(stairs,-3.9+i*4.45/14,6.40,3.47,.055,.055,.94,"Rail")
# Put the ramp at House/StairRamp for convenient inspection.
rooms=group("Rooms")
def partition(x,n,h,w,d,t):
    solid(rooms,x,n,h,w,d,t,"Plaster")
def across(n,a,b,h=4.48):
    partition((a+b)/2,n,h,b-a,.12,2.96)
def along(x,a,b,h=4.48):
    partition(x,(a+b)/2,h,.12,b-a,2.96)
# Bedroom faces east. Its north doorway opens from the landing.
along(.52,0,3.55)
across(3.55,.52,1.05); across(3.55,2.25,5)
partition(1.65,3.55,5.59,1.20,.12,.74)
# Parent room, bath and shared study have closed leaves.
along(-1.25,0,2.8)
across(2.8,-5,-3.2); across(2.8,-2.25,-1.25)
partition(-2.725,2.8,5.59,.95,.12,.74)
across(3.8,-5,-1.25)
along(-1.25,2.8,6.4)
across(4.85,2.4,3.1); across(4.85,4.05,5)
partition(3.575,4.85,5.59,.95,.12,.74)
along(2.4,4.85,7.8)
def closed_door(x,n,w):
    solid(rooms,x,n,4.10,w,.085,2.18,"Wood")
    part(rooms,x+w*.36,n-.07,4.04,.10,.10,.10,"Brass",mesh="Ball")
    for xx in (x-w/2,x+w/2): part(rooms,xx,n-.04,4.12,.07,.13,2.24,"Trim")
    part(rooms,x,n-.04,5.24,w+.08,.13,.08,"Trim")
closed_door(-2.725,2.8,.95)
closed_door(-3.2,3.8,.95)
closed_door(3.575,4.85,.95)
bedroomdoor=group("BedroomDoor")
# Hinged on the west jamb, ajar into the room.
angle=math.radians(90)
solid(bedroomdoor,1.05+math.cos(angle)*.60,3.55-math.sin(angle)*.60,4.1,1.20,.085,2.2,"Wood",(0,-angle,0))
part(bedroomdoor,1.05+math.cos(angle)*1.08,3.55-math.sin(angle)*1.08,4.03,.11,.11,.11,"Brass",mesh="Ball")
for x in (1.05,2.25): part(bedroomdoor,x,3.55,4.12,.07,.15,2.24,"Trim")
part(bedroomdoor,1.65,3.55,5.23,1.27,.15,.09,"Trim")

f=group("CommonRooms")
# Lounge faces west across the low table.
solid(f,-2.6,3.25,.34,.85,2.3,.57,"Sofa")
part(f,-2.24,3.25,.69,.18,2.3,.63,"Fabric")
for n in (2.5,3.25,4):
    part(f,-2.65,n,.65,.66,.70,.16,"Fabric")
solid(f,-3.7,3.25,.31,.68,1.5,.48,"Wood")
part(f,-4.78,3.25,1.25,.19,1.35,.84,"Dark")
part(f,-4.67,3.25,1.25,.025,1.20,.68,"Screen")
part(f,-2.6,3.55,.78,.12,.28,.04,"Dark")
part(f,-4.76,2.4,.32,.045,.14,.13,"Dark")
# Kitchen along north and east, dining towards the northeast.
solid(f,4.58,5.2,.46,.72,4.65,.9,"Counter")
solid(f,2.35,7.55,.46,4.9,.68,.9,"Counter")
part(f,4.58,5.2,.94,.78,4.7,.08,"Cream")
part(f,2.35,7.55,.94,4.9,.72,.08,"Cream")
solid(f,2.55,4.95,.65,1.7,1.0,.18,"Wood")
for x in (1.95,3.15):
    for n in (4.62,5.28): part(f,x,n,.32,.10,.10,.64,"Rail")
for x in (2.05,3.05):
    for n in (4.12,5.78):
        part(f,x,n,.42,.43,.43,.12,"Wood")
        part(f,x,n+(-.19 if n<5 else .19),.68,.43,.075,.48,"Wood")
for i in range(3):
    part(f,2.05+i*.48,4.95,.77,.27,.22,.08,"Cream")
for x,n in ((-4.5,4.8),(-4.5,5.45),(-3.9,4.9)):
    solid(f,x,n,.32,.55,.55,.64,"Box")
    part(f,x,n,.645,.09,.55,.015,"FloorLight")
# Shoe rack stays beside the entry, clear of the hall.
part(f,4.35,1.0,.22,.62,1.2,.12,"Wood")
for n in (.65,1.05,1.4):
    part(f,4.33,n,.34,.32,.14,.14,"Sofa",mesh="Ball")

bed=group("Bed")
# Head west, foot drawn forward from the north wall.
ang=math.radians(-10)
cx,cn=3.1,2.75
def bedpart(dx,dn,h,w,d,t,mat):
    x=cx+dx*math.cos(ang)-dn*math.sin(ang)
    n=cn+dx*math.sin(ang)+dn*math.cos(ang)
    part(bed,x,n,h,w,d,t,mat,(0,ang,0))
solid(bed,cx,cn,3.30,2.05,1.03,.25,"Wood",(0,ang,0))
bedpart(0,0,3.49,1.98,1.0,.20,"Cream")
bedpart(.23,0,3.61,1.5,1.0,.12,"Quilt")
bedpart(-.76,0,3.63,.36,.83,.16,"Cream")
bedpart(-1.03,0,3.58,.10,1.08,.9,"Wood")
box=group("StrawberryBox")
solid(box,.81,1.68,3.21,.43,.65,.42,"Box")
part(box,.81,1.68,3.44,.46,.67,.07,"FloorLight")
part(box,1.035,1.68,3.24,.014,.17,.18,"Pink",mesh="Ball")
part(box,1.045,1.68,3.34,.015,.13,.05,"Leaf")

window=group("EastCasement")
# Outward-opening, paired casement leaves, with a central meeting stile.
for n in (1.4,2.6):
    part(window,5.01,n,4.45,.14,.075,1.58,"Trim")
for h in (3.7,5.2):
    part(window,5.01,2,h,.18,1.34,.085,"Trim")
part(window,4.97,2,3.68,.33,1.44,.10,"Trim")
# 110 degrees clears the goal and blossom from the approved eye mark.
# A 72 degree trial placed the outward stiles over the goal.
angle=math.radians(110)
for hinge,sign in ((1.4,1),(2.6,-1)):
    # Each leaf pivots about its outer jamb.
    endx=5+.6*math.sin(angle)
    endn=hinge+sign*.6*math.cos(angle)
    yaw=math.atan2(endn-hinge,endx-5)
    for x,n in ((5,hinge),(endx,endn)):
        part(window,x,n,4.45,.055,.065,1.43,"Trim",(0,yaw,0))
    for h in (3.75,4.82,5.15):
        bar(window,5,hinge,h,endx,endn,h,.06,.055,"Trim")
    # Shutters remain clear of the opening.
    sn=hinge-sign*.32
    part(window,5.12,sn,4.45,.09,.57,1.53,"Door")
    for i in range(11):
        part(window,5.18,sn,3.81+i*.125,.05,.48,.035,"SidingShade")
# A light pleated curtain, mounted separately from the opening leaves.
curtain=group("EastCurtain")
part(curtain,4.83,2,5.29,.055,1.54,.055,"Brass")
for side in (-1,1):
    for j in range(6):
        n=2+side*(.45+j*.042)
        part(curtain,4.86-.025*math.cos(j*math.pi),n,4.44,.045,.055,1.48,"Curtain")
    part(curtain,4.83,2+side*.55,4.17,.08,.22,.06,"Brass")
# Porch furniture and small details stay outside the walking lane.
detail=group("PorchDetails")
part(detail,-2.3,-1.03,.54,1.65,.55,.12,"Wood")
part(detail,-2.3,-.80,.83,1.65,.08,.55,"Wood")
for x in (-3.03,-1.57):
    part(detail,x,-1.02,1.54,.022,.022,2.0,"Brass")
for x in (-2.68,-1.98):
    part(detail,x,-1.04,.67,.56,.45,.16,"Cream")
for x in (-4.25,-.8):
    part(detail,x,-1.35,.24,.37,.37,.45,"Box")
    part(detail,x,-1.35,.59,.56,.53,.43,"Leaf",mesh="Ball")
part(detail,3.81,-.18,2.15,.18,.17,.31,"Brass")
part(detail,3.81,-.28,2.15,.12,.10,.21,"Cream")
# A chimney and aerial keep the roof silhouette legible in the photo.
roofdetail=group("RoofDetails")
solid(roofdetail,-3.1,4.2,7.9,.62,.67,2.6,"RoofEdge")
part(roofdetail,-3.1,4.2,9.26,.76,.80,.12,"Roof")
part(roofdetail,3.3,4.7,8.6,.038,.038,2.4,"Dark")
for i in range(4):
    part(roofdetail,3.3,4.7,8.95+i*.13,.65-i*.09,.025,.025,"Dark")
# West bough frames the photograph. The lighter east bough stays beyond the casement.
bough=group("GardenBoughs")
def limb(g,a,b,diam):
    x,n,h=a; X,N,H=b
    dx=X-x; dn=N-n; dh=H-h
    yaw=math.atan2(dn,dx)
    tilt=-math.atan2(math.hypot(dx,dn),dh)
    part(g,(x+X)/2,(n+N)/2,(h+H)/2,diam,diam,math.sqrt(dx*dx+dn*dn+dh*dh),
         "Wood",(0,yaw,tilt),"Branch")
limb(bough,(-6.2,-3.1,-.45),(-5.5,-3.0,3.7),.26)
limb(bough,(-5.5,-3.0,3.7),(-4.2,-2.9,5.75),.15)
limb(bough,(-5.7,-3.0,2.7),(-5.1,-2.9,4.95),.14)
limb(bough,(-4.9,-2.95,4.65),(-4.85,-3.0,5.55),.08)
limb(bough,(-4.35,-2.9,5.5),(-3.8,-2.9,5.95),.07)
for x,n,h in ((-5.1,-2.9,4.95),(-4.85,-3.0,5.55),(-4.2,-2.9,5.75),(-3.8,-2.9,5.95)):
    part(bough,x,n,h,.83,.65,.65,"Leaf",mesh="Ball")
    for j in range(4):
        a=j*math.tau/4
        part(bough,x+.3*math.cos(a),n-.28,h+.21*math.sin(a),.20,.17,.19,"Pink",mesh="Ball")
limb(bough,(6.8,4.2,-.45),(6.4,4.0,4.3),.14)
for x,n,h in ((6.4,4.0,4.3),(6.8,4.1,4.6)):
    part(bough,x,n,h,.75,.55,.60,"Leaf",mesh="Ball")
    part(bough,x,n-.25,h,.31,.20,.26,"Pink",mesh="Ball")
# Markers are non-rendering and can be used for matched photographs.
for name,x,n,h in (("PhotoCameraMark",0,-8.5,.65),("FamilyMark",0,-3.5,-.45),
                   ("WindowEyeMark",4.2,2,4.25),("StairFoot", -3.7,7.15,0),
                   ("StairLanding",.55,7.15,3)):
    nodes.append(f'[node name="{name}" type="Marker3D" parent="."]\nposition = {v(p(x,n,h))}')
# Follow the porch treads with a continuous collision surface for walking.
porch_angle = math.atan2(.45, 1.2)
solid(".", 3, -(2.55 - math.sin(porch_angle) * .05),
      -.225 - math.cos(porch_angle) * .05, 1.65, math.hypot(1.2, .45), .1,
      "Floor", (porch_angle, 0, 0), name="PorchWalkRamp")
for key,name in shapes.items():
    resources.append(f'[sub_resource type="BoxShape3D" id="{name}"]\nsize = {v(key)}')
OUT.write_text(f'[gd_scene load_steps={len(resources)+1} format=3]\n\n'+'\n\n'.join(resources+nodes)+'\n')
