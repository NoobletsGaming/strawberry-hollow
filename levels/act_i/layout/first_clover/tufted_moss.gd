extends RefCounted
## Low, irregular colonies where the mossy bank rolls into First Clover.
## Points are in the same centimetres as the neighbouring sorrel. Project
## each root onto the actual two surfaces before raising the cushion.
const SITES := 165
const SIDES := 13
const RINGS := [1.04, .91, .69, .40, .12]
const BASE := Color("65572d")
const OLIVE := Color("909938")
const TIPS := Color("cfc86f")
const PAD := 8.27
const FROND := 8.43

static func floor_y(x: float) -> float:
	return maxf(.10, -x/3.0 - 1.2)


static func _site(center: Vector3, radius: float, angle: float, size: float,
			spread: Vector2, phase: float, raised: float) -> Vector3:
	var ribs := .096*sin(3.*angle+phase) + .071*sin(5.*angle-phase) + .052*cos(7.*angle+phase)
	var grazed := radius * size * (1.+ribs)
	var x := center.x + cos(angle)*spread.x*grazed
	var z := center.z + sin(angle)*spread.y*grazed
	var y := raised*pow(maxf(0.,1.0-radius*radius),.74) * (1.+ribs*.72) - .108
	return Vector3(x, floor_y(x) + y*size, z)


static func grow(wood) -> void:
	var details := RandomNumberGenerator.new()
	details.seed = 90535
	wood._start(PAD,0.)
	for i in SITES:
		var x: float = wood.rng.randf_range(-8.8,-2.0)
		var n: float = wood.rng.randf_range(-46,51)
		var p := Vector3(x,floor_y(x),-n)
		var size: float = wood.rng.randf_range(.37,1.73)*(.42+.58*smoothstep(0.,9.,absf(n)))
		# Keep the scenery stream stable. These are the same seven draws
		# as the first grass planting, now used for the outermost sprays.
		var spread := Vector2(wood.rng.randf_range(.92,1.41),wood.rng.randf_range(1.26,1.92))
		var phase: float = wood.rng.randf_range(-PI,PI)
		var raised: float = wood.rng.randf_range(.36,.68)
		var leaf := OLIVE.lerp(TIPS,wood.rng.randf_range(.07,.56))
		var start: float = wood.rng.randf_range(0.,TAU)
		var lean: float = wood.rng.randf_range(.72,1.22)
		# Let the margins run together like a patch of moss instead of a
		# row of round stones. Leave the centre of the landing flat.
		var apron := smoothstep(2.6, 9., absf(n))
		spread *= Vector2(1.11+.37*apron,1.05+.22*apron)
		raised *= .80+.11*sin(phase)
		wood.kind = PAD
		for row in RINGS.size():
			var radius: float = RINGS[row]
			for j in SIDES:
				var a := start+TAU*j/SIDES
				var v := _site(p,radius,a,size,spread,phase,raised)
				var nap := .15 + .71 * (1.-radius*radius)
				var tone := clampf(nap+details.randf_range(-.1,.17),.01,1.)
				wood._v(v,BASE.lerp(leaf,tone),Vector2(radius,nap))
			if row:
				wood._row(SIDES,true,true)
		# Close the crown with one central vertex per triangle.
		var hub := _site(p,0.,0.,size,spread,phase,raised)
		for j in SIDES:
			var v := _site(p,RINGS[-1],start+TAU*j/SIDES,size,spread,phase,raised)
			var w := _site(p,RINGS[-1],start+TAU*(j+1)/SIDES,size,spread,phase,raised)
			wood._tri(hub,v,w,leaf,leaf,leaf)
		wood.kind = FROND
		var shade := BASE.lerp(OLIVE,.58)
		for j in 41:
			var a := start + j * 2.39996
			var radius := sqrt(details.randf_range(.003,.92))
			var stem := _site(p,radius,a,size,spread,phase,raised)
			# Start within the surface, so wisps stay rooted on the ridge.
			stem.y = maxf(floor_y(stem.x)-.01,stem.y-.054*size)
			var height := details.randf_range(.117,.258)*size*lean
			var d := Vector3(cos(a),0.,sin(a))
			var width := d.cross(Vector3.UP)*height*.145
			var tip := stem + (Vector3.UP+d*radius*.89)*height
			var sunny := leaf.lerp(TIPS,details.randf_range(.15,.89))
			wood._tri(stem-width,stem+width,tip,shade,shade,sunny)
			wood._tri(stem-width*.3,stem+d*height*.23,stem+(Vector3.UP*.92+width.normalized()*.57)*height,
				shade,shade,leaf.lerp(sunny,.46))
	wood._plant("BankToe")
