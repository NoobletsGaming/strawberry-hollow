extends RefCounted
## A single reversible run between the folded leaf and the bed. Distances
## are measured along the ground, so a change of mind simply turns the mouse.
const S := preload("res://features/hollow/glen/sites.gd")
const HOME := preload("res://features/hollow/glen/visitors/mouse/house.gd")
const BEND := .137
const SCAMPER := 2.56
var path := PackedVector3Array()
var at := PackedFloat32Array()
var distance := .0
var length := .0
var curl := .0
var yaw := .0
var _heading := .0
var _key := -1
var _near := false
var _moving := false
var _rest := .0
var _invited := false
var _backtrack := false

func invited() -> void:
	_invited = true

func settled() -> bool:
	return length > .0 and is_equal_approx(distance,length)

func beside_leaf() -> bool:
	return distance <= .001 and absf(angle_difference(yaw,.0)) < .20 and curl < .05

func _append(point: Vector3) -> void:
	if not path.is_empty():
		length += path[-1].distance_to(point)
	path.append(point)
	at.append(length)

func plan(h: Dictionary, leaf: Vector3, key: int) -> void:
	_key = key
	_backtrack = false
	var bed := not _invited and (length == 0 or settled())
	_invited = false
	length = .0
	at.clear()
	path.clear()
	_append(leaf)
	_append(Vector3(42.65,2.2,-40.62))
	if h.site == 1:
		# Take the sunny side of the seed case, away from its feet.
		_append(Vector3(41.86,2.2,-39.72))
		_append(Vector3(40.20,2.2,-39.53))
		_append(Vector3(39.08,2.2,-39.66))
	else:
		# Slip between the berry leaves and the last row of beds.
		_append(Vector3(43.34,2.2,-39.77))
		_append(Vector3(44.66,2.2,-39.07))
		_append(Vector3(44.96,2.2,-37.95))
		_append(Vector3(44.67,2.2,-35.59))
		_append(Vector3(44.89,2.2,-33.16))
	var frame := S.design_frame(h.site,h.turn)
	_append(frame*Vector3(0,.0,1.12))
	_append(frame*HOME.ENTRY)
	_append(frame*Vector3(0,.082,.21))
	_append(frame*Vector3(0,.104+.016*h.moss,-.22))
	_heading = frame.basis.get_euler().y
	distance = length if bed else .0
	yaw = _heading if bed else .0
	_rest = 1.24 if bed else .0
	curl = 1.0 if bed else .0
	_moving = false

func sample(metre: float) -> Vector3:
	if metre <= .0:
		return path[0]
	if metre >= length:
		return path[-1]
	for i in range(1,path.size()):
		if metre <= at[i]:
			return path[i-1].lerp(path[i],inverse_lerp(at[i-1],at[i],metre))
	return path[-1]

func _round(metre: float) -> Vector3:
	var ease := minf(BEND,minf(metre,length-metre))
	return sample(metre)*.5+(sample(metre-ease)+sample(metre+ease))*.25

func advance(delta: float, h: Dictionary, leaf: Vector3, gap: float, called: bool, visiting: bool) -> Vector3:
	var key: int = h.site*32+(h.turn+2)*4+h.moss
	if key != _key:
		# If the cottage moved with her in it, the same bed has moved too.
		# Outside, finish the old run before turning onto the new one.
		if _key != -1 and distance > .0 and not settled():
			_backtrack = true
		else:
			plan(h,leaf,key)
	if gap < 2.04:
		_near = true
	elif gap > 2.84:
		_near = false
	var returning := _backtrack or called or (_near and not visiting)
	var goal := .0 if returning else length
	if returning:
		_rest = .0
		curl = move_toward(curl,.0,delta*3.86)
	if curl <= .05:
		var speed := lerpf(.95,SCAMPER,smoothstep(.30,1.52,length-distance))
		distance = move_toward(distance,goal,speed*delta)
	var point := _round(distance)
	_moving = not is_equal_approx(distance,goal)
	var facing := .0
	if _moving:
		var look := sample(clampf(distance+(-.19 if returning else .19),.0,length))-point
		facing = atan2(look.x,look.z)
	elif settled():
		facing = _heading
		_rest += delta
		curl = smoothstep(.25,1.14,_rest)
	yaw = rotate_toward(yaw,facing,delta*(10.0 if _moving or not settled() else 6.65))
	return point

func shot() -> Dictionary:
	var point := _round(distance)+Vector3.UP*.207
	return {"aim":point,"eye":point+Vector3(.24,1.42,1.31),"fov":40.0}
