extends "res://tests/sandboxed_test.gd"
## Check the turnover and gaps at the actual scale used by the meadow.
const LEAF := preload("res://features/hollow/immersion/lantern/leafbed.gd")
const TUFTS := preload("res://features/hollow/immersion/tufts.gd")
const FORM := preload("res://features/hollow/art/forms.gd")
var failures := 0


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", message)


# Infer the angle from the chord and its measured drop from the landing
# plane. An overhead silhouette shortens as a lobe curls underneath, so
# check the full reach along the cut sheet, and its local signed area.
func _bend(leaf: LEAF, point: Vector3) -> Vector2:
	var spec: Array = leaf.LEAVES[0]
	var start := float(spec[1])*LEAF.TURN+LEAF.TOE_ROOM
	var dx := (point-leaf.HUB).dot(leaf._axis(0))-start
	if dx<=.0:
		return Vector2(.0,dx+start)
	var landing := leaf.LANDING_POINT
	var on_rim := absf((point-leaf.HUB).dot(leaf._side(0)))/float(spec[2])
	var on_plane := landing.y + leaf.LANDING_SLOPE.dot(Vector2(point.x-landing.x,point.z-landing.z))
	var dy := maxf(0.,on_plane+.013*smoothstep(.79,1.02,on_rim)-point.y)
	var angle := 2.*atan2(dy,dx)
	var arc := dx if angle<.001 else Vector2(dx,dy).length()*angle/(2.*sin(angle*.5))
	return Vector2(angle, start+arc)


func _heart(leaf: LEAF, i: int) -> void:
	var center := leaf._top(i,1.,0.)
	var axis := leaf._axis(i)
	var min_jacobian := 1.0
	var max_gap := 0.
	var least := INF
	var lateral := leaf._side(i)
	for sign_: float in [-1.,1.]:
		var lobe := leaf._top(i,1.,sign_*.61)
		var extent := (lobe-center).dot(axis)
		if i==0:
			extent = _bend(leaf,lobe).y-_bend(leaf,center).y
		_expect(extent > .033, "Two rounded lobes reach past the notch on the unfolded blade")
		var seam := leaf._top(i,1.,sign_)
		var a := leaf._top(i,.998,sign_).direction_to(seam)
		var b := seam.direction_to(leaf._top(i,1.,sign_*.998))
		_expect(a.dot(b) > .96, "The rim bends smoothly around each tip")
	for step in range(1,50):
		var t := float(step)/50.
		for col in range(-20,21):
			var u := float(col)*.05
			var p := leaf._top(i,t,u)
			var along := leaf._top(i,t+.0004,u)-p
			var across := leaf._top(i,t,u+.0004)-p
			var j := across.normalized().cross(along.normalized())
			var up := Vector3.UP
			if i==0:
				var angle := _bend(leaf,p).x
				up = Vector3.UP*cos(angle)+axis*sin(angle)
			min_jacobian = minf(min_jacobian,j.dot(up))
			var thickness := p.distance_to(leaf._under(i,t,u))
			least = minf(least,thickness)
			max_gap = maxf(max_gap,thickness)
			if t>.17 and absf(u)>.97 and i>0:
				_expect(absf((p-leaf.HUB).dot(lateral))>.038, "The rear leaf opens beyond its join")
	_expect(min_jacobian > 0., "No reversals along the face")
	_expect(least > .015 and max_gap < .046 and max_gap > 2.*least, "The belly tapers towards the rim")
	print("CLOVER ",i," thickness ",[least,max_gap]," least signed area ",min_jacobian)


# Every interior edge belongs to one face on either side. A local winding
# fix alone could mask a pleat folding over itself near a concave notch.
func _seam(leaf: LEAF, which: int) -> void:
	var form := LEAF.CloverBlades.new()
	leaf._leaf(form,which)
	var ids := {}
	var faces := {}
	var reverse := 0
	var v := PackedInt32Array()
	for point in form.points:
		var key := Vector3i((point * 100000.0).round())
		if not ids.has(key):
			ids[key] = ids.size()
		v.append(ids[key])
	for i in range(0, form.indices.size(), 3):
		for j in 3:
			var a := v[form.indices[i+j]]
			var b := v[form.indices[i+((j+1)%3)]]
			var edge := Vector2i(a,b)
			if faces.has(edge):
				reverse += 1
			faces[edge] = true
	var open := 0
	for edge: Vector2i in faces:
		if not faces.has(Vector2i(edge.y,edge.x)):
			open += 1
	print("CLOVER edge ",which," reversed ",reverse," unpaired ",open)
	_expect(reverse==0 and open==0, "The clover skin makes a closed, continuous turn")


func _run() -> void:
	var leaf := LEAF.new()
	var tuft := TUFTS.new()
	root.add_child(leaf)
	root.add_child(tuft)
	leaf.setup()
	tuft.setup()
	for i in 3:
		_heart(leaf,i)
		_seam(leaf,i)
	for i in 2:
		var mesh := FORM.new()
		tuft._petal(mesh,Vector3.ZERO,Vector3.RIGHT,Vector3.UP,.13,.030,i==1)
		var broad := .0
		var tip := .0
		var upright := true
		for k in mesh.vertices.size():
			var v: Vector3 = mesh.vertices[k]
			var n: Vector3 = mesh.normals[k]
			upright = upright and n.is_finite() and is_equal_approx(n.length(),1.)
			broad = maxf(broad,absf(v.z))
			if v.x>.123 and v.x<.1299:
				tip = maxf(tip,absf(v.z))
		_expect(upright and .026<broad and broad<.036 and tip>.009 and tip<broad, "A cupped flower with a soft, narrowing end")
	var count := floori(float(tuft.mesh.surface_get_array_index_len(0))/3.)
	print("MEADOW folded flowers and sprigs ", count, " triangles")
	_expect(count<25000 and tuft.mesh.get_surface_count()==1, "The whole bank of flowers shares a single surface")
	leaf.free()
	tuft.free()
	print("FOLDED FLOWERS failures ",failures)
	quit(int(failures>0))


func _initialize() -> void:
	call_deferred("_run")
