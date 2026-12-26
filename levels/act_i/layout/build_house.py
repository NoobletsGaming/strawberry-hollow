"""Generate the Act I house placement and collision. Survey axes are east/north/height."""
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
    "Curtain":"f0dbaa", "Glass":"89b2ad", "Ceiling":"efdbb4",
    "Dado":"78855e", "DadoEdge":"919c70", "Casing":"dfc697"
}
resources=[]
externals=[]
for key,path in {"Exterior":"res://features/houses/family_house/exterior.glb", "SouthLinen":"res://features/houses/family_house/south_curtain.glb", **{name:"res://features/act_opening/porch_details/"+file+".glb" for name,file in (("Swing","porch_swing"),("Fern","hanging_fern"),("Pot","potted_hydrangea"),("Lantern","porch_lantern"))}}.items():
    externals.append(f'[ext_resource type="PackedScene" path="{path}" id="{key}"]')
# Interior assets are authored in source-art/resources/act_i/rooms.
for asset in ("floor_ground", "floor_upper", "floor_west", "floor_east",
              "door_narrow", "door_wide", "stair_flight", "landing_guard",
              "sofa", "coffee_table", "dining_table", "dining_chair",
              "tv_console", "kitchen_range", "kitchen_sink", "fridge",
              "shoe_rack", "trim", "dining_pendant", "flush_light", "entry_arch"):
    externals.append(f'[ext_resource type="PackedScene" path="res://features/houses/family_house/rooms/{asset}.glb" id="{asset}"]')
for asset, path in (("BedModel","bedroom/bed"), ("CartonLarge","bedroom/carton_large"),
                    ("CartonSmall","bedroom/carton_small"), ("Television","details/television")):
    externals.append(f'[ext_resource type="PackedScene" path="res://features/houses/family_house/{path}.glb" id="{asset}"]')
for name, color in colors.items():
    rgb=[int(color[i:i+2],16)/255 for i in (0,2,4)]
    resources.append(f'[sub_resource type="StandardMaterial3D" id="M{name}"]\nalbedo_color = Color({rgb[0]:.5f}, {rgb[1]:.5f}, {rgb[2]:.5f}, {0.2 if name == 'Glass' else 1})\nroughness = 0.85' + ('\ntransparency = 1\ncull_mode = 2' if name == 'Glass' else ''))
resources.append('[sub_resource type="BoxMesh" id="Box"]\nsize = Vector3(1, 1, 1)')
resources.append('[sub_resource type="SphereMesh" id="Ball"]\nradius = 0.5\nheight = 1.0\nradial_segments = 12\nrings = 6')
resources.append('[sub_resource type="CylinderMesh" id="Branch"]\ntop_radius = 0.28\nbottom_radius = 0.5\nheight = 1.0\nradial_segments = 8')
resources.append('[sub_resource type="PrismMesh" id="Prism"]\nsize = Vector3(1, 1, 1)')
shapes={}
nodes=['[node name="House" type="Node3D"]']
for key,xyz in (("Exterior",(0,0,0)),("Swing",(-2.4,0,1)),("Fern",(0,2.15,1.05)),("Pot",(1.95,0,1.35)),("Lantern",(2.05,1.65,.12))):
    nodes.append(f'[node name="{key}" parent="." instance=ExtResource("{key}")]\nposition = Vector3({xyz[0]}, {xyz[1]}, {xyz[2]})')

counts={}
def v(a): return 'Vector3('+', '.join(f'{x:.6f}' for x in a)+')'
def p(x,n,h): return (x,h,-n)
def group(name):
    nodes.append(f'[node name="{name}" type="Node3D" parent="."]')
    return name
def part(parent, x,n,h, w,d,t, mat, rot=(0,0,0), mesh="Box", name=None):
    if parent == "Porch": return
    counts[parent]=counts.get(parent,0)+1
    name=name or f'Part{counts[parent]:03}'
    nodes.append(f'[node name="{name}" type="MeshInstance3D" parent="{parent}"]\nposition = {v(p(x,n,h))}\nrotation = {v(rot)}\nscale = {v((w,t,d))}\nmesh = SubResource("{mesh}")\nmaterial_override = SubResource("M{mat}")')
def solid(parent,x,n,h,w,d,t,mat,rot=(0,0,0),name=None,visible=True):
    counts[parent]=counts.get(parent,0)+1
    name=name or f'Solid{counts[parent]:03}'
    key=tuple(round(a,6) for a in (w,t,d))
    if key not in shapes: shapes[key]=f'Shape{len(shapes)}'
    nodes.append(f'[node name="{name}" type="StaticBody3D" parent="{parent}"]\nposition = {v(p(x,n,h))}\nrotation = {v(rot)}')
    if visible and parent != "Porch" and mat != "Siding" and name not in ("StairRamp", "PorchWalkRamp") and not name.startswith("GuardCollision"): nodes.append(f'[node name="Mesh" type="MeshInstance3D" parent="{parent}/{name}"]\nscale = {v((w,t,d))}\nmesh = SubResource("Box")\nmaterial_override = SubResource("M{mat}")')
    nodes.append(f'[node name="Collision" type="CollisionShape3D" parent="{parent}/{name}"]\nshape = SubResource("{shapes[key]}")')
def bar(g,x,n,h,X,N,H,width,depth,mat):
    dx=X-x; dn=N-n; dh=H-h
    yaw=math.atan2(dn,dx)
    pitch=math.atan2(dh,math.hypot(dx,dn))
    part(g,(x+X)/2,(n+N)/2,(h+H)/2,math.sqrt(dx*dx+dn*dn+dh*dh)+width,depth,width,mat,(0,yaw,pitch))
def instance(g, asset, x, n, h, yaw=0, scale=(1,1,1), name=None):
    name=name or asset
    nodes.append(f'[node name="{name}" parent="{g}" instance=ExtResource("{asset}")]\nposition = {v(p(x,n,h))}\nrotation = {v((0,yaw,0))}\nscale = {v(scale)}')

def floor(g,x,n,w,d,top,base_start=None):
    start=x-w/2 if base_start is None else base_start
    end=x+w/2
    solid(g,(start+end)/2,n,top-.13,end-start,d,.24,"Wood",visible=False)
    asset = "floor_ground" if top == 0 else ("floor_upper" if d > 2 else ("floor_west" if end-start < 2 else "floor_east"))
    scale=( (end-start)/4.54,1,1) if asset == "floor_east" else (1,1,1)
    instance(g,asset,(start+end)/2,n,top,scale=scale)

# Interior finishes are thin visual surfaces over the collision-only shell.
# UV scales preserve the physical size of the printed sprigs on every wall.
for key in ("botanical_paper", "upstairs_paper", "painted_beadboard"):
    externals.append(f'[ext_resource type="Texture2D" path="res://features/houses/family_house/rooms/{key}.png" id="{key}"]')
resources.append('[sub_resource type="QuadMesh" id="WallQuad"]\nsize = Vector2(1, 1)')
wall_materials={}
def wall_material(kind,w,h,offset_x,offset_y):
    tile=.72
    key=(kind,round(w/tile,3),round(h/tile,3),round(offset_x%1,3),round(offset_y%1,3))
    if key not in wall_materials:
        tag=f"WallPrint{len(wall_materials)}"
        wall_materials[key]=tag
        resources.append(f'[sub_resource type="StandardMaterial3D" id="{tag}"]\nalbedo_texture = ExtResource("{kind}")\nroughness = 0.94\ntexture_filter = 3\nuv1_scale = Vector3({key[1]}, {key[2]}, 1)\nuv1_offset = Vector3({key[3]}, {key[4]}, 0)')
    return wall_materials[key]

finish_walls=group("WallFinishes")
def decorate(x,n,bottom,w,height,yaw):
    # x and n lie on the inside face. The quad faces the room.
    nx,nn=math.sin(yaw),-math.cos(yaw)
    along=x*math.cos(yaw)+n*math.sin(yaw)
    def panel(lo,hi,kind):
        if hi-lo < .01: return
        mat=wall_material(kind,w,hi-lo,(along-w/2)/.72,-hi/.72)
        nodes.append(f'[node name="Paper{len(nodes)}" type="MeshInstance3D" parent="{finish_walls}"]\nposition = {v(p(x+nx*.005,n+nn*.005,(lo+hi)/2))}\nrotation = {v((0,yaw,0))}\nscale = {v((w,hi-lo,1))}\nmesh = SubResource("WallQuad")\nmaterial_override = SubResource("{mat}")\ncast_shadow = 0')
    def rail(z,t,depth,mat):
        rx,rw=x,w
        # End the entry rails inside the casing, clear of the door opening.
        if abs(yaw-math.pi)<.001 and n<.2 and bottom<=.01 and z<1:
            if abs(x+w/2-2.4)<.001:
                rx-=.055
                rw-=.11
            elif abs(x-w/2-3.6)<.001:
                rx+=.055
                rw-=.11
        part(finish_walls,rx+nx*(depth/2+.007),n+nn*(depth/2+.007),z,rw,depth,t,mat,(0,yaw,0))
    top=bottom+height
    panel(max(bottom,0),min(top,.91),"painted_beadboard")
    panel(max(bottom,.91),min(top,3),"botanical_paper")
    panel(max(bottom,3),top,"upstairs_paper")
    if bottom <= .01:
        rail(.065,.13,.045,"Dado")
    if bottom < .91 < top:
        rail(.895,.085,.065,"Dado")
        rail(.945,.027,.080,"DadoEdge")
    if bottom <= 3.01 < top:
        rail(3.065,.13,.045,"Casing")
    for z in (2.72,5.90):
        if bottom < z < top:
            rail(z,.095,.052,"Casing")

shell_walls=[]
shell=group("Shell")
floor(shell,0,4,10,8,0)
# Exterior walls, split around the south door and windows.
def wall(x,n,h,w,d,t):
    solid(shell,x,n,h,w,d,t,"Siding")
    shell_walls.append((x,n,h,w,d,t))
def south(x1,x2,z1,z2):
    if x2>x1 and z2>z1: wall((x1+x2)/2,0,(z1+z2)/2,x2-x1,.18,z2-z1)
south(-5,-3.2,0,6); south(-1.4,2.4,0,3); south(3.6,5,0,3)
south(-3.2,-1.4,0,1.1); south(-3.2,-1.4,2.35,3.7)
south(-3.2,-1.4,5.2,6)
south(2.4,3.6,2.2,3); south(-1.4,2.3,3,6)
south(3.7,5,3,6); south(2.3,3.7,3,3.7); south(2.3,3.7,5.2,6)
# Door centre is exactly x=3. South opening above ground floor.
wall(-4.91,4,3,.18,8,6)
wall(0,7.91,3,10,.18,6)
def east(n1,n2,h1,h2):
    wall(4.91,(n1+n2)/2,(h1+h2)/2,.18,n2-n1,h2-h1)
east(0,5.9,0,3); east(6.9,8,0,3)
east(5.9,6.9,0,1.1); east(5.9,6.9,2.25,3)
east(0,1.4,3,6); east(2.6,8,3,6)
east(1.4,2.6,3,3.7); east(1.4,2.6,5.2,6)
for x,n,h,w,d,t in shell_walls:
    if w > d:
        if n < 1:
            decorate(x,n+d/2+.055,h-t/2,w,t,math.pi)
        else:
            decorate(x,n-d/2,h-t/2,w,t,0)
    elif x < 0:
        decorate(x+w/2,n,h-t/2,d,t,math.pi/2)
    else:
        decorate(x-w/2,n,h-t/2,d,t,-math.pi/2)
# Exterior finishes, roof and porch architecture are in the shared mesh.

porch=group("Porch")
solid(porch,0,-1,-.15,10,2,.28,"Wood")
solid(porch,3,-2.15,-.23,1.8,.3,.16,"Floor")
solid(porch,3,-2.45,-.38,1.8,.3,.15,"Floor")
for x in (-4.75,-1.6,1.6,4.75):
    solid(porch,x,-1.88,1.36,.15,.15,2.72,"Trim")
# Invisible collision preserves the original solid wall at decorative windows.
solid("Shell",-2.3,0,4.45,1.8,.18,1.5,"Siding",name="GuardCollisionSouthWindow")
solid("Shell",4.91,6.4,1.675,.18,1,1.15,"Siding",name="GuardCollisionEastWindow")
# Hinged inward on the east jamb, open 90 degrees.
door=group("FrontDoor")
solid(door,3.56,.57,1.1,.10,1.14,2.2,"Door")
# The painted inside casing follows the fixed exterior arch.
instance(door,"entry_arch",3,.17,0)
part(door,3.49,1.04,1.03,.13,.12,.12,"Brass",mesh="Ball")
for h in (.5,1.25): part(door,3.497,.57,h,.025,.82,.48,"SidingShade")
# Fixed arch and window casings are part of the exterior mesh.
group("SouthWindow")
# Upper floor is split around the north stair well.
upper=group("UpperFloor")
floor(upper,0,3.22,10,6.44,3)
floor(upper,-4.46,7.22,1.08,1.56,3)
floor(upper,2.73,7.22,4.54,1.56,3,base_start=1.5)
# Thin plaster soffits close the floor undersides while keeping the stair
# opening clear. They do not cast shadows on the window lighting.
finish=group("InteriorFinish")
def ceiling(x,n,h,w,d,name):
    nodes.append(f'[node name="{name}" type="MeshInstance3D" parent="{finish}"]\nposition = {v(p(x,n,h))}\nscale = {v((w,.018,d))}\nmesh = SubResource("Box")\nmaterial_override = SubResource("MCeiling")\ncast_shadow = 0')
ceiling(0,3.22,2.741,9.78,6.44,"GroundCeiling")
ceiling(-4.46,7.22,2.741,1.08,1.56,"WestSoffit")
ceiling(3.25,7.22,2.741,3.5,1.56,"EastSoffit")
ceiling(0,4,5.98,9.78,7.82,"UpperCeiling")
# Light from each opening travels into the room; no shadow map or exterior
# illumination is required. Keep the cones inside the envelope.
def window_light(name, source, target, energy, reach):
    x,y,z=source
    dx,dy,dz=(target[i]-source[i] for i in range(3))
    pitch=math.atan2(dy,math.hypot(dx,dz))
    yaw=math.atan2(-dx,-dz)
    nodes.append(f'[node name="{name}" type="SpotLight3D" parent="{finish}"]\nposition = {v(source)}\nrotation = {v((pitch,yaw,0))}\nlight_color = Color(0.78, 0.88, 1, 1)\nlight_energy = {energy}\nspot_range = {reach}\nspot_angle = 58.0\nspot_angle_attenuation = 1.4\nshadow_enabled = false')
window_light("LoungeWindow",(-2.3,2.15,-.24),(-2.8,.55,-3.5),1.15,4.7)
window_light("KitchenWindow",(4.72,2.15,-6.4),(2.1,.65,-5.1),1.0,3.8)
window_light("BedroomWindow",(4.72,5.05,-2),(3.1,3.62,-2.75),1.1,3.2)
# Warm practicals light the room from their shades, contrasting with daylight.
instance(finish,"dining_pendant",2.55,4.95,2.73)
instance(finish,"flush_light",-3.5,3.4,2.73)
instance(finish,"flush_light",.0,5.4,5.96,name="LandingFixture")
def practical(name,x,n,y,energy,reach,angle):
    nodes.append(f'[node name="{name}" type="SpotLight3D" parent="{finish}"]\nposition = {v(p(x,n,y))}\nrotation = {v((-math.pi/2,0,0))}\nlight_color = Color(1, 0.74, 0.43, 1)\nlight_energy = {energy}\nspot_range = {reach}\nspot_angle = {angle}\nspot_angle_attenuation = 1.3\nshadow_enabled = true')
practical("DiningLight",2.55,4.95,1.92,1.0,4.1,74)
practical("LoungeLight",-3.5,3.4,2.49,1.35,3.7,76)
practical("LandingLight",0,5.4,5.72,1.1,3.5,76)
stairs=group("Stairs")
instance(stairs,"stair_flight",-3.7,7.15,0)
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
solid(".", -1.675, 6.40, 3.49, 4.45, .075, .98, "Rail", name="GuardCollision")
# Painted stair stringers cap the exposed sides of the flight.
stair_pitch=math.atan2(3,4.25)
for n in (6.565,7.735):
    part(stairs,-1.575,n,1.53,math.hypot(4.25,3),.045,.16,"Rail",(0,0,stair_pitch))
    part(stairs,-1.575,n-.005,1.60,math.hypot(4.25,3),.05,.028,"FloorLight",(0,0,stair_pitch))
instance(stairs,"landing_guard",-1.675,6.40,3)
# Put the ramp at House/StairRamp for convenient inspection.
rooms=group("Rooms")
def partition(x,n,h,w,d,t):
    solid(rooms,x,n,h,w,d,t,"Plaster")
    yaw=math.pi/2 if d>w else 0
    length=max(w,d)
    for side in (-1,1):
        xx=x+side*w/2 if d>w else x
        nn=n if d>w else n+side*d/2
        face_yaw=(math.pi/2 if side>0 else -math.pi/2) if d>w else (math.pi if side>0 else 0)
        decorate(xx,nn,h-t/2,length,t,face_yaw)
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
    solid(rooms,x,n,4.10,w,.085,2.18,"Wood",visible=False)
    instance(rooms,"door_narrow",x,n,3,scale=(w/.95,1,1),name=f"Door{int((x+10)*100)}")
    for xx in (x-w/2,x+w/2):
        part(rooms,xx,n-.04,4.12,.07,.13,2.24,"Trim")
    part(rooms,x,n-.04,5.24,w+.08,.13,.08,"Trim")
closed_door(-2.725,2.8,.95)
closed_door(-3.2,3.8,.95)
closed_door(3.575,4.85,.95)
bedroomdoor=group("BedroomDoor")
# Hinged on the west jamb, ajar into the room.
angle=math.radians(90)
solid(bedroomdoor,1.05+math.cos(angle)*.60,3.55-math.sin(angle)*.60,4.1,1.20,.085,2.2,"Wood",(0,-angle,0),visible=False)
instance(bedroomdoor,"door_wide",1.05+math.cos(angle)*.60,3.55-math.sin(angle)*.60,3,-angle)
for x in (1.05,2.25): part(bedroomdoor,x,3.55,4.12,.07,.15,2.24,"Trim")
part(bedroomdoor,1.65,3.55,5.23,1.27,.15,.09,"Trim")

f=group("CommonRooms")
# Original collision volumes remain in place; visible furniture uses the shared kit.
solid(f,-2.6,3.25,.34,.85,2.3,.57,"Sofa",visible=False)
instance(f,"sofa",-2.6,3.25,0,-math.pi/2)
solid(f,-3.7,3.25,.31,.68,1.5,.48,"Wood",visible=False)
instance(f,"coffee_table",-3.7,3.25,0,math.pi/2)
instance(f,"tv_console",-4.55,3.25,0,math.pi/2)
instance(f,"Television",-4.55,3.25,.65)
# The kitchen is arranged in an L. Fridge at the far end leaves the camera
# at (4.55,1.18,-3.12) clear of tall geometry.
solid(f,4.58,5.2,.46,.72,4.65,.9,"Counter",visible=False)
solid(f,2.35,7.55,.46,4.9,.68,.9,"Counter",visible=False)
instance(f,"kitchen_range",2.0,7.55,0)
instance(f,"kitchen_sink",4.58,5.43,0,-math.pi/2)
instance(f,"fridge",4.55,7.52,0)
solid(f,2.55,4.95,.65,1.7,1.0,.18,"Wood",visible=False)
instance(f,"dining_table",2.55,4.95,0)
for i,x in enumerate((2.05,3.05)):
    for j,n in enumerate((4.12,5.78)):
        instance(f,"dining_chair",x,n,0,0 if j else math.pi,name=f"Chair{i}{j}")
for i,(x,n,asset,h) in enumerate(((-4.5,4.8,"CartonLarge",0),(-4.5,5.45,"CartonLarge",0),(-3.9,4.9,"CartonSmall",0),(-4.5,4.8,"CartonSmall",.4))):
    solid(f,x,n,h+.20,.55,.42,.40,"Box",visible=False)
    instance(f,asset,x,n,h,name=f"MovingCarton{i}")
instance(f,"shoe_rack",4.35,1.0,0,-math.pi/2)

bed=group("Bed")
ang=math.radians(-10)
cx,cn=3.1,2.75
solid(bed,cx,cn,3.30,2.05,1.03,.25,"Wood",(0,ang,0),visible=False)
instance(bed,"BedModel",cx,cn,3,ang)
box=group("StrawberryBox")
solid(box,.81,1.68,3.21,.43,.65,.42,"Box")
part(box,.81,1.68,3.44,.46,.67,.07,"FloorLight")
part(box,1.035,1.68,3.24,.014,.17,.18,"Pink",mesh="Ball")
part(box,1.045,1.68,3.34,.015,.13,.05,"Leaf")

window=group("EastCasement")
# Leaves use house coordinates and rotate around their individual jambs.
angle=math.radians(110)
for hinge,sign,label in ((1.4,1,"LeafSouth"),(2.6,-1,"LeafNorth")):
    nodes.append(f'[node name="{label}" type="Node3D" parent="{window}"]')
    leaf=window+"/"+label
    endx=5+.6*math.sin(angle)
    endn=hinge+sign*.6*math.cos(angle)
    yaw=math.atan2(endn-hinge,endx-5)
    for x,n in ((5,hinge),(endx,endn)):
        part(leaf,x,n,4.45,.065,.065,1.46,"Trim",(0,yaw,0))
    for h in (3.75,4.82,5.15):
        bar(leaf,5,hinge,h,endx,endn,h,.065,.065,"Trim")
    part(leaf,(5+endx)/2,(hinge+endn)/2,4.985,.035,.065,.32,"Trim",(0,yaw,0))
    part(leaf,(5+endx)/2,(hinge+endn)/2,4.45,.55,.012,1.36,"Glass",(0,yaw,0))
curtain=group("EastCurtain")
part(curtain,4.83,2,5.29,.055,1.54,.055,"Brass")
for side in (-1,1):
    for j in range(6):
        n=2+side*(.45+j*.042)
        part(curtain,4.86-.025*math.cos(j*math.pi),n,4.44,.045,.055,1.48,"Curtain")
    part(curtain,4.83,2+side*.55,4.17,.08,.22,.06,"Brass")
curtain=group("SouthCurtain")
# Separate linen mesh swings around the rail.
nodes.append('[node name="Linen" parent="SouthCurtain" instance=ExtResource("SouthLinen")]')
part(curtain,3,0,5.24,1.48,.045,.045,"Brass")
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
# Visuals only. Keep the original shell, anchors and all collision in place.
externals.append('[ext_resource type="Script" path="res://features/houses/family_house/hearth/hearth.gd" id="HearthArt"]')
nodes.append('[node name="Hearth" type="Node3D" parent="."]\nscript = ExtResource("HearthArt")')
for key,name in shapes.items():
    resources.append(f'[sub_resource type="BoxShape3D" id="{name}"]\nsize = {v(key)}')
OUT.write_text(f'[gd_scene load_steps={len(resources)+len(externals)+1} format=3]\n\n'+'\n\n'.join(externals+resources+nodes)+'\n')
