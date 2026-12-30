extends Node3D
## Presentation only. The route owns visits, friendship, paint and focus. All
## positions passed to advance and returned by point are in route-local space.

const BEE := preload("res://features/hollow/meadow/bee_body.gd")
const BUTTERFLY := preload("res://features/hollow/glen/visitors/butterfly.gd")
const SNAIL := preload("res://features/hollow/glen/visitors/post_snail.gd")
const SHAPES := preload("res://features/hollow/glen/visitors/shapes.gd")
const COAT := preload("res://features/hollow/glen/visitors/bee_coat.gd")
const TEA_VISIT := preload("res://features/hollow/glen/visitors/tea_visit.gd")
const ACTORS := ["bee", "butterfly", "snail", "moth"]
const HOMES := {
	"bee": Vector3(42.0, 2.20, -40.8),
	"butterfly": Vector3(42.0, 3.05, -30.0),
	"snail": Vector3(34.94, 2.20, -31.19),
	"moth": Vector3(45.3, 3.25, -36.10),
}
const BRUSH := [Vector3(-0.033, 0.054, -0.045), Vector3(0, 0.062, -0.045),
	Vector3(0.033, 0.054, -0.045), Vector3(-0.040, 0.054, 0.007), Vector3(0.040, 0.054, 0.007)]

var _roots: Dictionary = {}
var _moves: Dictionary = {}
var _reactions: Dictionary = {}
var _bee: BEE
var _bee_chest: Node3D
var _pollen: Node3D
var _butterfly: BUTTERFLY
var _moth: BUTTERFLY
var _snail: SNAIL
var _cups: Dictionary = {}
var _pollen_scale := 1.0
var _clock := 0.0
var _lift := {}
var _tea_visit: TEA_VISIT

func bind_tea(visit: TEA_VISIT) -> void:
	_tea_visit = visit

func tea_frame(actor: String) -> Transform3D:
	if actor not in ["bee", "snail"] or not _roots.has(actor):
		return Transform3D.IDENTITY
	return (_roots[actor] as Node3D).transform.orthonormalized()

func tea_target(actor: String, visit: int, blooms: Array) -> Transform3D:
	if actor not in ["bee", "snail"]:
		return Transform3D.IDENTITY
	var point_at := _destination(actor, visit, blooms)
	var yaw := -0.18 if actor == "snail" else atan2(31.5 - point_at.x, -35.4 - point_at.z)
	if actor == "bee" and visit in [7, 8]:
		yaw = atan2(0.75, 0.53)
	return Transform3D(Basis(Vector3.UP, yaw), point_at)

func tea_mouth(actor: String) -> Transform3D:
	if actor == "bee" and _bee and _roots.has(actor):
		var head: Node3D = _bee.get("_head")
		if head and _bee_chest:
			var root: Node3D = _roots[actor]
			return (root.transform * _bee.transform * _bee_chest.transform * head.transform * Transform3D(Basis.IDENTITY, Vector3(0, -0.009, 0.048))).orthonormalized()
	if actor == "snail" and _snail and _roots.has(actor):
		var root: Node3D = _roots[actor]
		return (root.transform * _snail.transform * Transform3D(Basis.IDENTITY, Vector3(0.29, 0.248, 0.341))).orthonormalized()
	return Transform3D.IDENTITY

func setup() -> void:
	if not _roots.is_empty():
		return
	for actor: String in ACTORS:
		var root := Node3D.new()
		root.name = actor.capitalize()
		add_child(root)
		root.position = HOMES[actor]
		root.visible = false
		_roots[actor] = root
	_bee = BEE.new()
	(_roots["bee"] as Node3D).add_child(_bee)
	_bee.scale = Vector3.ONE * 3.25
	_bee.build()
	_bee_chest = _bee.get("_breast") as Node3D
	if _bee_chest:
		_pollen = _bee_chest.get_node_or_null("CaughtPollen") as Node3D
		COAT.new().dress(_bee_chest, _bee.get("_head") as Node3D, _bee.get("_eyes") as Array)
	_make_pouch()
	_butterfly = BUTTERFLY.new()
	(_roots["butterfly"] as Node3D).add_child(_butterfly)
	_butterfly.scale = Vector3.ONE * 0.85
	_butterfly.build()
	_snail = SNAIL.new()
	(_roots["snail"] as Node3D).add_child(_snail)
	_snail.build()
	_moth = BUTTERFLY.new()
	(_roots["moth"] as Node3D).add_child(_moth)
	_moth.scale = Vector3.ONE * 0.78
	_moth.build(true)
	_cups["bee"] = _make_cup(_roots["bee"] as Node3D, Vector3(0, 0.004, 0.60))
	_cups["snail"] = _make_cup(_roots["snail"] as Node3D, Vector3(0.33, 0.004, 0.46))

func _make_cup(parent: Node3D, at: Vector3) -> Node3D:
	var forms := SHAPES.new()
	var cup := forms.pivot(parent, at)
	forms.oval(cup, Vector3(0, 0.014, 0), Vector3(0.135, 0.017, 0.135), Color("879b47"))
	forms.oval(cup, Vector3(0, 0.068, 0), Vector3(0.097, 0.066, 0.097), Color("a7ad53"))
	forms.oval(cup, Vector3(0, 0.117, 0), Vector3(0.090, 0.014, 0.090), Color("d4973f"), 0.27)
	var rim: Array[Vector3] = []
	var handle: Array[Vector3] = []
	for i in 25:
		var a := TAU * float(i) / 24.0
		rim.append(Vector3(0.095 * cos(a), 0.119, 0.095 * sin(a)))
		handle.append(Vector3(0.106 + 0.038 * cos(a), 0.068 + 0.040 * sin(a), 0))
	forms.tube(cup, rim, 0.008, Color("c4bd62"))
	forms.tube(cup, handle, 0.009, Color("899b44"))
	cup.visible = false
	return cup

func _tea(actor: String, state: Dictionary) -> float:
	if not _cups.has(actor):
		return 0.0
	var amount := -1.0
	if state.has("snack"):
		var snack: Dictionary = state.get("snack", {})
		if str(snack.get("actor", "")) == actor:
			amount = clampf(float(snack.get("amount", 0.0)), 0.0, 1.0)
			# The state-driven animation has taken over this response.
			if _reactions.has(actor) and str((_reactions[actor] as Dictionary).get("action", "")) == "tea":
				_reactions.erase(actor)
	if amount < 0.0 and _reactions.has(actor):
		var reaction: Dictionary = _reactions[actor]
		if str(reaction["action"]) == "tea":
			amount = clampf(float(reaction["time"]) / 1.65, 0.0, 1.0)
	var serving := 0.0
	if amount >= 0.0:
		serving = smoothstep(0.0, 0.12, amount) * (1.0 - smoothstep(0.86, 1.0, amount))
	var cup: Node3D = _cups[actor]
	cup.visible = serving > 0.001
	cup.scale = Vector3.ONE * maxf(0.001, serving)
	return serving * (0.75 + 0.25 * sin(maxf(0.0, amount) * TAU * 2.0))

func _make_pouch() -> void:
	if not _bee_chest:
		return
	var forms := SHAPES.new()
	var pouch := forms.pivot(_bee_chest, Vector3(0.072, 0.002, -0.030))
	forms.oval(pouch, Vector3.ZERO, Vector3(0.013, 0.033, 0.038), Color("788c3e"))
	forms.oval(pouch, Vector3(0.010, 0.014, 0), Vector3(0.009, 0.020, 0.033), Color("a0a94d"))
	var stitch: Array = [
		[Vector3(0.019, 0.006, -0.011), Vector3(0.019, 0.022, 0.011)],
		[Vector3(0.019, 0.006, 0.011), Vector3(0.019, 0.022, -0.011)]]
	forms.threads(pouch, stitch, 0.0027, Color("e8c36b"))
	forms.tube(_bee_chest, forms.bezier(Vector3(0.053, 0.040, -0.059),
		Vector3(0.068, 0.034, -0.067), Vector3(0.073, 0.017, -0.066),
		Vector3(0.073, 0.002, -0.060)), 0.0034, Color("879849"))

func _destination(actor: String, visit: int, blooms: Array) -> Vector3:
	if visit < 0 or visit >= blooms.size() or not blooms[visit] is Vector3:
		return HOMES[actor]
	var crown: Vector3 = blooms[visit]
	if not crown.is_finite():
		return HOMES[actor]
	match actor:
		"bee":
			return crown + Vector3(0, 0.025, -0.10)
		"butterfly", "moth":
			return crown + Vector3(0, 0.30, 0.07)
		"snail":
			return Vector3(crown.x, 2.20, crown.z)
	return HOMES[actor]

func _travel(actor: String, root: Node3D, target: Vector3, focused: bool, dt: float) -> float:
	if not _moves.has(actor):
		root.position = target
		_moves[actor] = {"from": target, "to": target, "time": 0.0, "duration": 0.0}
	var move: Dictionary = _moves[actor]
	var old_target: Vector3 = move["to"]
	if focused:
		root.position = target
		move["from"] = target
		move["to"] = target
		move["time"] = 0.0
		move["duration"] = 0.0
	elif old_target.distance_squared_to(target) > 0.001:
		move["from"] = root.position
		move["to"] = target
		move["time"] = 0.0
		var distance := root.position.distance_to(target)
		move["duration"] = clampf(0.75 + distance * (0.90 if actor == "snail" else 0.48), 0.75, 8.0 if actor == "snail" else 4.5)
	var duration: float = move["duration"]
	if duration <= 0.0:
		root.position = move["to"]
		return 0.0
	var elapsed := minf(float(move["time"]) + dt, duration)
	move["time"] = elapsed
	var t := clampf(elapsed / duration, 0.0, 1.0)
	var s := smoothstep(0.0, 1.0, t)
	var start: Vector3 = move["from"]
	var finish: Vector3 = move["to"]
	var at := start.lerp(finish, s)
	if actor != "snail":
		var direction := (finish - start).normalized()
		var side := direction.cross(Vector3.UP).normalized()
		var arc := sin(PI * s)
		at += Vector3.UP * arc * clampf(start.distance_to(finish) * 0.15, 0.24, 1.2)
		at += side * arc * 0.32
		if direction.length_squared() > 0.001:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(direction.x, direction.z), minf(dt * 3.5, 1.0))
	root.position = at
	return sin(PI * t)

func advance(dt: float, hour: float, season: int, state: Dictionary, blooms: Array) -> void:
	if _roots.is_empty() or dt < 0.0:
		return
	_clock += dt
	var visits: Dictionary = state.get("visits", {})
	var focus: String = str(state.get("focus", ""))
	var paint: Array = state.get("paint", [])
	var friends: Dictionary = state.get("friends", {})
	for actor: String in ACTORS:
		var root: Node3D = _roots[actor]
		# Steering never feeds back into the pollination curve.
		var before: float = _lift.get(actor,0.0)
		root.position.y -= before
		_lift[actor] = 0.0
		var visit := int(visits.get(actor, -1))
		root.visible = visit != -2
		if not root.visible:
			_moves.erase(actor)
			_reactions.erase(actor)
			continue
		var focused := focus == actor
		var tea_walk := _tea_visit != null and _tea_visit.active() and actor in ["bee", "snail"] and focus not in ["bee", "snail"]
		var travel := 0.0
		if tea_walk:
			root.transform = _tea_visit.actor_frame(actor)
			travel = _tea_visit.travel(actor)
			_moves[actor] = {"from": root.position, "to": root.position, "time": 0.0, "duration": 0.0}
		else:
			travel = _travel(actor, root, _destination(actor, visit, blooms), focused, dt)
		if not tea_walk and not focused and actor != "snail":
			var camera: Vector3 = state.get("eye",Vector3.INF)
			var child: Vector3 = state.get("between",Vector3.INF)
			var rise := _space_for(actor,root.position,camera,child)
			if visit >= 0 and visit == int(state.get("working",-1)):
				rise = 1.92
			# A passing bee arcs over the leaf instead of passing between
			# the mouse and the lens. Visits and nectar still follow the clock.
			var leaf: Vector3 = state.get("close_mouse",Vector3.INF)
			if leaf.is_finite():
				var gap := Vector2(root.position.x-leaf.x,root.position.z-leaf.z).length()
				rise = maxf(rise,1.77*(1.0-smoothstep(1.6,2.7,gap)))
			var height := lerpf(before,rise,1.0-exp(-dt*(13.0 if rise>before else 4.7)))
			_lift[actor] = height
			root.position.y += height
			travel = maxf(travel,minf(.85,height*1.42))
		var phase := _clock * 1.8 + float(ACTORS.find(actor)) * 1.7
		if tea_walk:
			pass
		elif focused:
			root.rotation = Vector3.ZERO
		elif travel < 0.01:
			if actor == "bee":
				# Face the approach from Sunrise while resting on a bloom.
				var approach := Vector3(31.5, 2.2, -35.4) - root.position
				if visit == 7 or visit == 8:
					approach = Vector3(.75,0,.53)
				var yaw := atan2(approach.x, approach.z) + 0.09 * sin(phase * 0.63)
				root.rotation.y = lerp_angle(root.rotation.y, yaw, minf(1.0, dt * 4.0))
			elif actor == "snail":
				root.rotation.y = -0.18 + 0.08 * sin(phase * 0.46)
			else:
				root.rotation.y = 0.20 * sin(phase * 0.63)
		var recognition := clampf(float(friends.get(actor, 0)) / 3.0, 0.0, 1.0)
		var action := str((_reactions.get(actor, {}) as Dictionary).get("action", ""))
		var reaction := _reaction(actor, dt)
		var tea := _tea(actor, state)
		var social_sip := _tea_visit.sip(actor) if tea_walk else 0.0
		var social_hello := _tea_visit.greeting() if tea_walk else 0.0
		if tea_walk:
			(_cups[actor] as Node3D).visible = false
			tea = 0.0
		match actor:
			"bee":
				var sip := maxf(social_sip*.41, maxf(tea, reaction if action == "pollinate" and not tea_walk else 0.0))
				var attentive := maxf(0.3 if focused or tea_walk else recognition * 0.26, maxf(reaction, social_hello))
				var glance := recognition * 0.24 * sin(_clock * 0.87) if not focused else 0.0
				if tea_walk:
					glance = 0.10 * social_hello
				_bee.rotation.x = 0.30 * tea
				_bee.rotation.z = 0.09 * social_hello + (0.08 * reaction if action == "greet" and not tea_walk else 0.0)
				# Restore the native hinge before the bee's ordinary pose runs.
				var foreleg := (_bee.get("_legs") as Array)[1] as Node3D
				foreleg.position = Vector3(0.033, 0.040, 0.032)
				foreleg.basis = Basis.IDENTITY
				_bee.pose(dt, travel, 0.0, sip, attentive, glance)
				_pollen_scale = lerpf(_pollen_scale, 1.22 if bool(state.get("carrying", false)) else 0.58 if bool(state.get("brushed", false)) else 1.0, 1.0 - exp(-5.0 * dt))
				if _pollen:
					_pollen.scale = Vector3.ONE * _pollen_scale
			"butterfly":
				_butterfly.rotation.z = 0.035 * reaction if action == "greet" else 0.0
				_butterfly.pose(dt, travel, focused, reaction, paint, recognition)
			"snail":
				_snail.pose(dt, maxf(reaction, social_hello), focused, recognition)
				_snail.rotation.x = 0.12 * maxf(tea, social_sip)
			"moth":
				var dusk := hour >= 17.0 or hour < 7.0
				_moth.pose(dt, maxf(travel, 0.24 if dusk else 0.02), focused, reaction, [], recognition)
		# Keep focused interaction surfaces still. Elsewhere the flying guests
		# hover just enough to show their weight and changing attention.
		if not tea_walk and not focused and travel < 0.01 and actor != "snail":
			root.position.y += (0.026 if actor == "bee" else 0.061) * sin(phase)
			root.position.x += 0.027 * sin(phase * 0.71)
	if _tea_visit:
		var manual := false
		for actor: String in ["bee", "snail"]:
			manual = manual or ((_roots[actor] as Node3D).visible and (_cups[actor] as Node3D).visible)
		var bee_frame := (_roots["bee"] as Node3D).transform * _bee.transform
		var shoulder := bee_frame * TEA_VISIT.BEE_GRIP_HINGE
		_tea_visit.settle(tea_mouth("bee"), tea_mouth("snail"), tea_frame("snail"), (_roots["snail"] as Node3D).visible, manual, shoulder)
		_hold_tea(bee_frame)

func _hold_tea(bee_frame: Transform3D) -> void:
	var weight := _tea_visit.grip_weight()
	if weight <= 0.0:
		return
	var leg := (_bee.get("_legs") as Array)[1] as Node3D
	var native := leg.basis.orthonormalized()
	var hinge := leg.position.lerp(TEA_VISIT.BEE_GRIP_HINGE, weight)
	var toe := Vector3(0.021, -0.030, 0.022)
	var direction := native * toe
	var goal := bee_frame.affine_inverse() * _tea_visit.grip_point("bee")
	var end := (hinge + direction).lerp(goal, weight)
	var reach := end - hinge
	if reach.length_squared() < 0.000001:
		return
	var axis := Basis(Quaternion(Vector3.UP, direction.normalized()))
	var stretch := axis * Basis.from_scale(Vector3(1.0, reach.length() / direction.length(), 1.0)) * axis.inverse()
	var turn := Basis(Quaternion(direction.normalized(), reach.normalized()))
	leg.position = hinge
	leg.basis = turn * stretch * native

func tea_contact_error() -> float:
	## Full-grip diagnostic in route units. Returns INF while the hand is free.
	if not _tea_visit or _tea_visit.grip_weight() < 0.999 or not _bee:
		return INF
	var leg := (_bee.get("_legs") as Array)[1] as Node3D
	var frame := (_roots["bee"] as Node3D).transform * _bee.transform * leg.transform
	return (frame * Vector3(0.021, -0.030, 0.022)).distance_to(_tea_visit.grip_point("bee"))

func _space_for(actor: String, foot: Vector3, eye: Vector3, child: Vector3) -> float:
	if not eye.is_finite() or not child.is_finite() or eye.distance_squared_to(child) < .1:
		return 0.0
	var centre := foot+Vector3.UP*(.37 if actor == "bee" else .10)
	var nearest := Geometry3D.get_closest_point_to_segment(centre,eye,child)
	var distance := nearest.distance_to(centre)
	var radius := .68 if actor == "bee" else 1.04
	return (1.0-smoothstep(radius*.67,radius*1.32,distance))*1.38

func respond(actor: String, action: String) -> void:
	if not _roots.has(actor):
		return
	if action == "release":
		_reactions.erase(actor)
	elif action in ["greet", "brush", "paint", "tea", "deliver", "pollinate", "tickle"]:
		_reactions[actor] = {"action": action, "time": 0.0}

func _reaction(actor: String, dt: float) -> float:
	if not _reactions.has(actor):
		return 0.0
	var r: Dictionary = _reactions[actor]
	var elapsed := float(r["time"]) + dt
	r["time"] = elapsed
	if elapsed >= 1.65:
		_reactions.erase(actor)
		return 0.0
	return sin(PI * smoothstep(0.0, 1.65, elapsed))

func point(actor: String) -> Vector3:
	if not _roots.has(actor):
		return Vector3.INF
	var root: Node3D = _roots[actor]
	return root.position if root.visible else Vector3.INF

func paint_sites() -> Array[Vector3]:
	if not _roots.has("butterfly") or not (_roots["butterfly"] as Node3D).visible:
		return []
	return _butterfly.paint_sites()

func brush_sites() -> Array[Vector3]:
	var sites: Array[Vector3] = []
	if not _roots.has("bee") or not (_roots["bee"] as Node3D).visible or not _bee_chest:
		return sites
	for p: Vector3 in BRUSH:
		sites.append(_bee_chest.to_global(p))
	return sites
