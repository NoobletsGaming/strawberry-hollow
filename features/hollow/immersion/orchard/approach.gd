extends RefCounted
## Flight in local metres. Travel, brake, hang, and settle. The wing and
## leg poses follow the same vertical speed and the flower's live contact.
const FLY := preload("res://features/hollow/immersion/orchard/hoverfly.gd")
const REST := 3.66
const LIFT := 6.82
const HOME := 10.22
const PASS := 6.76
# In the drinking pose, the mouth is just ahead of the toes on the crown.
const SOLE := Vector3(.0,FLY.STAND,.09065)*FLY.SIZE
var target := Vector3.INF
var over := Vector3.INF
var heading := 0.
var mirror := 1.
var time := .0
var can_land := false
var _rim := 0
var age := .0
var air := 1.
var sip := .0


func begin(crown: Vector3, bank: Vector3, clockwise: bool, phase: float) -> void:
	can_land = crown.is_finite()
	_rim = 1 if bank.x>109.4 else (-1 if bank.x<108.15 else 0)
	over = crown if can_land else bank
	target = crown
	time = phase
	mirror = 1. if clockwise else -1.
	heading = mirror*.49
	age = .0
	air = 1.
	sip = .0


func length() -> float:
	return HOME if can_land else PASS


func near(point: Vector3) -> bool:
	return can_land and point.is_finite() and point.distance_squared_to(target) < .095*.095


func follow(open: Array[Vector3]) -> bool:
	if not can_land:
		return true
	# Keep the same live sprig throughout. A closed flower is never
	# replaced by the other bank, even if the array changes order.
	for tip in open:
		if near(tip):
			target = tip
			over = tip
			return true
	return false


# Positions are offsets from the live crown. Abrupt changes in the speed
# of a hoverfly are separated by still beats, never a loop round the child.
func _path(t: float) -> Vector3:
	var p := Vector3(.29,.47,.12)
	if t<1.74:
		var f := smoothstep(.0,1.74,t)
		return Vector3(1.24,4.32,-1.97).bezier_interpolate(
				Vector3(1.04,1.53,-.58),Vector3(-.28,.52,-.27),p,f)
	if can_land:
		if t<REST:
			var near_tip := Vector3(-.097,.265,-.06)
			p = p.lerp(near_tip,smoothstep(2.16,2.67,t))
			return p*(1.-smoothstep(2.89,REST,t))
		if t<=LIFT:
			return Vector3.ZERO
		p = Vector3(-.165,.405,.087)*smoothstep(LIFT,7.42,t)
		t -= 7.84
	else:
		p = p.lerp(Vector3(-.38,.33,-.11),smoothstep(2.13,2.98,t))
		t -= 4.38
	if t<=.0:
		return p
	return p.bezier_interpolate(Vector3(-.29,.71,.32),Vector3(.54,.75,-.86),
			Vector3(-.77,4.61,-2.2),smoothstep(.0,2.38,t))


func apply(actor: FLY, elapsed: float) -> void:
	age = clampf(elapsed,.0,length())
	var t := age
	var phi := time + t*6.91
	var lift := smoothstep(LIFT-.19,LIFT+.19,t)
	var fold := smoothstep(REST-.14,REST+.34,t)
	air = 1.-fold*(1.-lift) if can_land else 1.
	sip = .0
	if can_land:
		sip = smoothstep(4.14,4.66,t)*(1.-smoothstep(4.92,5.38,t)) \
				+ smoothstep(5.62,5.94,t)*(1.-smoothstep(6.12,6.51,t))
	var off := _path(t)
	off.x *= mirror
	# Clear the child's side of the pool. The sunny cup at the eastern
	# turn is very close to a walkable edge. Approach it from the water
	# and rise straight off the petals before turning under the arch.
	if can_land:
		off.x *= smoothstep(.13,.31,off.y)
	if _rim==1:
		off.x = .48*off.x - .36*smoothstep(.16,.42,off.y)
		off.z += .55*smoothstep(.29,1.36,off.y)
	elif can_land and _rim==-1:
		# Here the low stone at the left shoulder nearly touches one wing.
		off.x += .048*smoothstep(.0,.09,off.y)*(1.-smoothstep(.15,.29,off.y))
	if not can_land:
		# No nectar today. Pass above the middle of the water and then
		# rise over the rim, clear of a child leaning into either bank.
		var loop := smoothstep(.16,1.72,t)*(1.-smoothstep(4.55,PASS-.19,t))
		off.z += (.84+.14*sin(t*1.24))*loop
		off.y += (.56+.07*cos(t*1.46))*loop
		if _rim==1:
			off.x -= .46*loop
	var hover := smoothstep(.0,.12,off.y)
	off += Vector3(sin(.62*phi),cos(phi),sin(.88*phi))*(hover*.018)
	var side := .085*sin(.69*phi) + .11*cos(.284*phi)
	var turn := 2.12*(1.-smoothstep(.36,1.62,t))+.34*smoothstep(2.,2.59,t)*(1.-smoothstep(2.91,3.5,t))
	turn -= .81*lift*(1.-smoothstep(length()-1.67,length()-.83,t))
	var basis := Basis(Vector3.UP,heading+mirror*hover*(turn+side))
	basis = basis*Basis(Vector3.RIGHT,-.108*hover*sin(t*2.64)) \
			*Basis(Vector3.FORWARD,mirror*.094*hover*cos(t*4.26))
	var point := over+off+basis*SOLE
	actor.transform = Transform3D(basis.scaled(Vector3.ONE*FLY.SIZE),point)
	actor.pose(time+t*77.21,air,sip,.58*cos(phi*.42))
