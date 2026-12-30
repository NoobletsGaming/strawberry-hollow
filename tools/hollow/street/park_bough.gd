extends "res://tools/hollow/street/cherry.gd"
## The three reaching limbs of the pitch cherry share the palette of the lane.
## Anchors are local metres relative to the foot of the trunk at the bend.
const WEST := Vector3(-.97,-.27,-.03)

func _limb(points:PackedVector3Array, widths:PackedFloat32Array) -> void:
	branch.twig(points,widths,WOOD,16,.111,.46)

func _spur(foot:Vector3, elbow:Vector3, tip:Vector3, outward:Vector3, radius:float) -> void:
	var turn := foot.lerp(elbow,.43)+UP*.038
	var asym := elbow.lerp(tip,.61)+UP*.017
	var start := .041*radius/.18
	branch.twig(PackedVector3Array([foot,turn,elbow,asym,tip]),
		PackedFloat32Array([start,start*.75,start*.56,start*.325,start*.16]),WOOD,10,.08,.29)
	var f := outward.normalized()
	var n := (tip-foot).slide(f).normalized()
	if n.is_zero_approx(): n=Vector3.FORWARD
	var side := f.cross(n)
	for i in 3:
		var base := turn.lerp(elbow,.11) if i==0 else asym if i==1 else tip
		var d := (n*(.38 if i<2 else .88) + side*(.95 if i==1 else -.74) + f*rng.randf_range(-.26,.21)).normalized()
		var point := (f+side*rng.randf_range(-.6,.58)).normalized()
		var r := radius*rng.randf_range(.81,1.14)
		_bouquet(base,d,point,r)
		_leaf(base,d.rotated(f,-.67),point,r*2.06)
		_leaf(base,d.rotated(f,.89),point,r*1.77)

func on_path() -> Node3D:
	rng.seed=1501278
	var bow := PackedVector3Array([Vector3(.13,1.85,.04),Vector3(-.33,2.22,-.26),
		Vector3(-.83,2.49,-.67),Vector3(-1.52,2.66,-.96),Vector3(-2.17,2.73,-1.40),
		Vector3(-2.67,2.97,-1.94),Vector3(-3.24,3.08,-2.17),Vector3(-3.81,3.02,-2.48),
		Vector3(-4.56,2.88,-2.71),Vector3(-5.12,2.95,-2.77),Vector3(-5.52,2.85,-2.93)])
	_limb(bow,PackedFloat32Array([.265,.23,.202,.19,.157,.129,.101,.085,.064,.043,.018]))
	var lower := PackedVector3Array([bow[4],Vector3(-2.34,2.77,-2.17),Vector3(-2.58,2.71,-2.76),
		Vector3(-2.75,2.58,-3.47),Vector3(-3.15,2.72,-4.0),Vector3(-3.59,2.73,-4.67),
		Vector3(-3.94,2.63,-5.33),Vector3(-4.3,2.78,-5.58)])
	_limb(lower,PackedFloat32Array([.135,.112,.088,.072,.053,.041,.025,.014]))
	var near := PackedVector3Array([bow[3],Vector3(-2.18,2.8,-.77),Vector3(-3.12,3.07,-.92),
		Vector3(-3.61,2.97,-1.23),Vector3(-4.27,2.91,-1.09),Vector3(-5.24,2.66,-1.47),
		Vector3(-5.99,2.68,-1.83),Vector3(-6.35,2.79,-2.12)])
	_limb(near,PackedFloat32Array([.168,.142,.119,.091,.068,.055,.041,.012]))
	# Face the most open flowers into the approach. Some tips follow
	# the sky and some lean down over the path toward a passing child.
	fine=true
	for sprig in [
		[bow[2],-1.14,2.61,-1.35,-1.56,2.66,-1.77,.186],
		[bow[3],-1.88,2.93,-1.57,-2.05,3.48,-1.83,.207],
		[bow[5],-3.04,2.96,-2.95,-3.55,3.03,-3.27,.195],
		[bow[6],-3.53,3.37,-2.02,-3.81,3.46,-2.31,.206],
		[bow[7],-3.96,2.84,-2.84,-4.46,2.61,-3.57,.194],
		[bow[8],-4.83,2.85,-2.28,-5.57,2.82,-2.47,.176],
		[bow[9],-5.32,3.03,-3.38,-5.72,3.11,-3.89,.215],
		[bow[10],-5.8,2.84,-3.17,-6.24,2.73,-3.14,.165],
		[lower[1],-2.62,2.6,-2.33,-2.94,2.46,-2.27,.173],
		[lower[2],-2.66,2.81,-3.15,-2.42,3.14,-3.59,.186],
		[lower[3],-3.21,2.58,-3.65,-3.42,2.52,-3.94,.16],
		[lower[4],-3.37,2.58,-4.38,-3.77,2.52,-4.52,.174],
		[lower[5],-3.59,2.92,-5.03,-3.4,3.24,-5.64,.194],
		[lower[6],-4.44,2.67,-5.26,-4.82,2.58,-5.66,.158],
		[lower[7],-4.69,2.89,-5.95,-4.9,3.15,-6.27,.175],
		[near[1],-2.65,2.71,-1.2,-2.89,2.5,-1.37,.187],
		[near[2],-3.12,3.14,-1.49,-3.64,3.26,-1.93,.213],
		[near[3],-3.79,2.94,-1.77,-4.24,2.66,-1.88,.189],
		[near[4],-4.66,2.86,-.92,-4.82,3.11,-.43,.219],
		[near[5],-5.34,2.6,-1.88,-5.71,2.54,-2.12,.155],
		[near[6],-6.28,2.67,-1.51,-6.45,2.52,-1.44,.172],
		[near[7],-6.44,2.99,-2.57,-6.8,3.08,-2.89,.169]]:
		var elbow := Vector3(sprig[1],sprig[2],sprig[3])
		var end := Vector3(sprig[4],sprig[5],sprig[6])
		var face := WEST.rotated(UP,clampf(.5*(absf(end.z)-2.94),-.66,.72))
		_spur(sprig[0],elbow,end,face,sprig[7])
	# High branches are set against smaller clouds of pink blossom.
	fine=false
	for i in 15:
		var b := bow[rng.randi_range(3,8)]
		var d := Vector3(rng.randf_range(-1.36,.89),rng.randf_range(.68,1.74),rng.randf_range(-1.65,1.28))
		var end := b+d
		branch.path(b,b.lerp(end,.42)-UP*.048,end,.064,.007,WOOD,5,8,.13)
		for j in 5:
			var over := Vector3(.54,0,0).rotated(UP,j*2.399)
			var size := rng.randf_range(.241,.394)
			var q := end+over*.618+UP*rng.randf_range(-.32,.19)
			var tint: Color = TINT[rng.randi_range(0,TINT.size()-1)]
			clusters.oval(q,Vector3(1.,.85,.95)*size,tint,Basis(UP,i*.31),9,6,.182,.3)
			_bloom(q+over*size*1.4,over.normalized(),.185,tint)
			_leaf(q+over*size*.79,over.rotated(UP,.82)+UP*.19,WEST,.41)
	fine=true
	return _mount("OverThePitch")
