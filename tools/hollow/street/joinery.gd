extends "res://features/hollow/art/forms.gd"
## Scenery workshop. Model once in metres and save one surface per finish
## and neighbourhood. UVs are in metres for limewash and the fir grain.
var space := Transform3D.IDENTITY
const UP := Vector3.UP
const RIGHT := Vector3.RIGHT
const SOUTH := Vector3.BACK

func at(p: Vector3, angle := 0.) -> void:
	space = Transform3D(Basis(UP,angle),p)

func index(a: int,b: int,c: int) -> void:
	triangles.append(a)
	triangles.append(b)
	triangles.append(c)

func face(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tone: Color, dim := .0) -> void:
	var start := vertices.size()
	var n := space.basis * (b-a).cross(d-a).normalized()
	var ink := tone.srgb_to_linear()
	put(space*a,n,ink.darkened(dim),Vector2.ZERO)
	put(space*b,n,ink.darkened(dim),Vector2(b.distance_to(a),0.))
	put(space*c,n,ink,Vector2(b.distance_to(a),a.distance_to(d)))
	put(space*d,n,ink,Vector2(0.,a.distance_to(d)))
	index(start,start+2,start+1)
	index(start,start+3,start+2)

func rect(p: Vector3, width: float, height: float, tone: Color, angle := 0., dim := .0) -> void:
	var x := Basis(UP,angle).x*width*.5
	var y := UP*height*.5
	face(p-x-y,p+x-y,p+x+y,p-x+y,tone,dim)

func timber(p: Vector3, size: Vector3, tone: Color, basis := Basis.IDENTITY, radius := .0) -> void:
	var half := size*.5
	var r := minf(radius,minf(half.x,minf(half.z,half.y))*.905)
	var ink := tone.srgb_to_linear()
	var sides := 3 if r>0. else 1
	var inner := half-Vector3.ONE*r
	var tint: Color
	var frame := space*Transform3D(basis,p)
	for i in 3:
		var h := (i+1)%3
		var v := (i+2)%3
		for s in [-1.,1.]:
			var base := vertices.size()
			for j in sides+1:
				var y := (j*2.-1.)*half[v] if sides==1 else [-half[v],-inner[v],inner[v],half[v]][j] as float
				for k in sides+1:
					var x := (k*2.-1.)*half[h] if sides==1 else [-half[h],-inner[h],inner[h],half[h]][k] as float
					var point := Vector3.ZERO
					point[i] = half[i]*s
					point[h] = x*s
					point[v] = y
					var normal := Vector3.ZERO
					if r>.0:
						var center := point.clamp(-inner,inner)
						normal = (point-center).normalized()
						point = center + normal*r
					else:
						normal[i] = s
					tint = ink.darkened(.105*(.5-.5*point.y/half.y)+.11*maxf(0.,-normal.y))
					put(frame*point,frame.basis*normal,tint,Vector2(x,y))
					if j>0 and k>0:
						var n := base + j*(sides+1)+k
						index(n-sides-2,n-1,n)
						index(n-sides-2,n,n-sides-1)

func bead(p: Vector3,r: Vector3,col: Color,rot := Basis.IDENTITY,steps := 8) -> void:
	oval(space*p,r,col,space.basis*rot,steps,maxi(4,steps/2),0.,.17)

func post(a: Vector3,b: Vector3,r: float,col: Color, factor := 1., sides := 8) -> void:
	twig(PackedVector3Array([space*a,space*b]),PackedFloat32Array([r,r*factor]),col,sides,.035,.08)


func beat_cap(anchor: Vector3,radius: float) -> void:
	post(anchor-UP*.046,anchor+UP*.029,radius,Color("#55423b"),.26,8)
	bead(anchor+UP*.042,Vector3(.036,.045,.036),Color("#63382c"))
