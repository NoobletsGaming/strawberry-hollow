extends Node3D
## The leaf sits beside a trail of husks. Only a completed transfer changes
## the adventure. A camera interruption restores whatever was there before.
const G := preload("res://features/hollow/glen/garden.gd")
const N := G.NEST
const O := preload("res://features/hollow/glen/offers.gd")
const MOUSE := preload("res://features/hollow/glen/visitors/mouse/mouse.gd")
const LEAF := preload("res://features/hollow/glen/blooms/mouse_gift.gd")
const BADGE := preload("res://features/hollow/glen/blooms/mouse_keepsake.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const PLACE := Vector3(42.4,2.2,-40.94)
const BACK := Vector3(.245,.0,-.58)
const PAWS := Vector3(.053,0,-.194)
const TRAY := Vector3(0,.081,0)
const NONE := 0
const TAKING := 1
const OPENING := 2
const SHARING := 3
const GIVING := 4
const FINISHED := 5
var mouse := MOUSE.new()
var home := preload("res://features/hollow/glen/visitors/mouse/homeward.gd").new()
var leaf := LEAF.new()
var glen: Node3D
var _loaded := false
var _observing := false
var _phase := NONE
var _time := 0.0
var _since := 0.0
var _show := ""
var _close := false
var _offered := ""
var _shadow: MeshInstance3D
var _keepsake: Node3D

func setup(host: Node3D) -> void:
	glen = host
	name = "HedgeMouse"
	position = PLACE
	# Attach even the as-yet empty nodes to the scene lifetime. The expensive
	# geometry is still created only when the mouse first arrives.
	add_child(mouse)
	add_child(leaf)
	hide()

func _build() -> void:
	_loaded = true
	mouse.name = "Cinnamon"
	mouse.position = BACK
	mouse.setup()
	leaf.position = TRAY
	leaf.setup()
	# A small tilt of moss keeps the open leaf within reach of the paws.
	var turf := SCULPT.new()
	turf.cushion(Vector3(0,-.04,0),Vector2(.455,.401),.121,2.52)
	var tint := Color("91a041").srgb_to_linear()
	for i in 11:
		var angle := TAU*float(i)/11.0
		var v := Vector3(cos(angle),0,sin(angle))
		turf.tuft(v*.31+Vector3.UP*.022,.074+.061*sin(angle*3.0),angle,tint)
	for i in 9:
		var p := Vector3(.41+.38*sin(1.2*i),0,-.89-.23*cos(1.5*i))
		turf.cushion(p-Vector3.UP*.035,Vector2(.27,.20),.155+.05*cos(i),float(i))
		turf.clover(p+Vector3.UP*.054,.35+.08*sin(i),float(i),tint)
	for i in 5:
		turf.pebble(Vector3(-.39-i*.085,.012,.13+sin(i*1.7)*.062),Vector3(.026,.014,.018),float(i))
	var moss := ShaderMaterial.new()
	moss.shader = preload("res://features/hollow/glen/land/moss.gdshader")
	moss.set_shader_parameter("cushions",true)
	_piece(turf.moss.finish(moss),"CrookedPillow")
	var ink := StandardMaterial3D.new()
	ink.vertex_color_use_as_albedo = true
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	_piece(turf.herbs.finish(ink),"WhiskerGrass")
	_piece(turf.stone.finish(ink),"SpilledSeeds")
	var green := ShaderMaterial.new()
	green.shader = preload("res://features/hollow/glen/land/leaf.gdshader")
	_piece(turf.foliage.finish(green),"DryPlace")
	var clover := preload("res://features/hollow/glen/land/clover_bower.gd").new()
	add_child(clover)
	clover.build()
	_shadow = _contact(Vector2(.72,.56),.81)
	_contact(Vector2(.97,.82),.68).position.y = .013
	_contact(Vector2(.44,.38),.72).position = TRAY+Vector3.UP*.009

func _contact(size: Vector2, amount: float) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = size
	var material := ShaderMaterial.new()
	material.shader = preload("res://features/hollow/glen/contact.gdshader")
	material.set_shader_parameter("resin",Color(.11,.045,.013,amount))
	item.mesh = mesh
	item.material_override = material
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)
	return item

func _piece(mesh: Mesh,label: String) -> void:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.name = label
	add_child(item)

func entries(d: Dictionary) -> Array:
	var items := []
	if not N.eligible(d):
		return items
	if d.house.resident >= 0 and not home.beside_leaf():
		O.add(items,"mouse","Call softly","I can hear little feet in the grass.")
	elif N.ready(d):
		O.add(items,"mouse","A folded leaf","Wasn’t that open when I left?")
	elif d.nest.met < 0:
		O.add(items,"mouse","Stay very still","Two ears. And the end of a nose.")
	elif N.shareable(d):
		O.add(items,"mouse","Offer a seed","I could spare a seed from my %s packet." % G.title(d,d.selected))
	else:
		O.add(items,"mouse","Sit with her","Did you keep the little husk?")
	return items

func _reset(d: Dictionary) -> void:
	_phase = NONE
	_since = 0.0
	_offered = ""
	_show = appearance(d)
	var ready := N.ready(d)
	var code: String = d.nest.gift if ready else d.selected
	leaf.preview_lines([d.nest.line,code,d.nest.partner])
	leaf.present(code,false,ready,true)
	leaf.set_open(not ready)
	mouse.carry(d.nest.gift if ready else d.nest.line if N.pending(d) else "")
	mouse.take_transfer()

func appearance(d: Dictionary) -> String:
	return ("parcel"+d.nest.gift) if N.ready(d) else ("kept"+d.nest.line) if N.pending(d) else ("free"+d.selected)

func begin(d: Dictionary) -> void:
	if not _loaded:
		_build()
	_observing = true
	_time = 0.0
	_reset(d)
	mouse.respond("greet" if d.nest.visits > 0 else "inspect")

func leave(d: Dictionary) -> void:
	if not _observing:
		return
	_observing = false
	_reset(d)

func _seed() -> Vector3:
	return mouse.transform.affine_inverse() * (leaf.transform*leaf.seed_anchor().origin)

func advance(delta: float, d: Dictionary, feet: Vector3) -> void:
	if d.memories.has("mouse") and _keepsake == null:
		_keepsake = BADGE.new()
		_keepsake.name = "ASeedSheBrought"
		glen.cabinet._hinge.add_child(_keepsake)
		_keepsake.position = Vector3(-.136,-.013,.286)
		_keepsake.rotation.x = PI
		_keepsake.setup(d.memories.mouse.line)
	if _keepsake != null:
		_keepsake.visible = glen.cabinet._open > .08
	visible = N.eligible(d) and feet.x >= 30.0 and feet.x < 54.5
	if not visible:
		return
	if not _loaded:
		_build()
	_time += delta
	_since += delta
	if not _observing or _phase == NONE:
		if _show != appearance(d):
			_reset(d)
	var trust := 1.0 if d.nest.visits else .62 if d.nest.met >= 0 else .11
	var distance := feet.distance_to(PLACE)
	if not _close and distance < 1.64:
		_close = true
		mouse.respond("greet" if d.nest.visits > 0 else "startle" if d.nest.met < 0 else "inspect")
	elif distance > 2.35:
		_close = false
	var target := PAWS
	if not _observing:
		if _close and d.nest.met < 0 or distance < .5:
			target = BACK
		elif N.pending(d) and not N.ready(d):
			target = BACK+Vector3(.27,0,-.06)
		else:
			target += Vector3(sin(_time*.71)*.084,0,-.082-.065*cos(_time*.81))
	var previous := mouse.position
	if d.house.resident >= 0:
		var at_house: bool = glen.mode in ["visit_home","welcome"]
		var world := home.advance(delta,d.house,PLACE+PAWS,distance,_observing,at_house)
		mouse.position = world-PLACE
		mouse.rotation.y = home.yaw
		mouse.curl_up(home.curl)
		# Keep the original resident and the original shelter together.
		# While previewing changes there is no bed at the old position.
		var inside := home.length-home.distance < 1.10
		mouse.visible = not (inside and glen.cottage._edit)
		_shadow.visible = mouse.visible
	else:
		mouse.position = previous.move_toward(target,delta*.85)
	_shadow.position = mouse.position + Vector3(.043,.012,-.043)
	var stride := clampf(mouse.position.distance_to(previous)/maxf(.0001,delta*.85),0,1)
	var watch := mouse.transform.affine_inverse()*(feet-PLACE+Vector3.UP*.72)
	if _observing:
		if _phase in [SHARING,GIVING,TAKING,OPENING]:
			watch = _seed()
		else:
			watch = Vector3(.12,.52,1.08)
	mouse.watch(watch if _observing or distance < 2.2 else Vector3.INF)
	mouse.advance(delta,G.hour(d),trust,stride)
	leaf.advance(delta,G.hour(d))

func _set_phase(value: int) -> void:
	_since = 0.0
	_phase = value

func _bounce(d: Dictionary) -> void:
	_reset(d)
	glen._brief = "A little nearer, perhaps."
	glen._until = 2.1

func tick(d: Dictionary) -> void:
	if _phase == NONE:
		if d.nest.met < 0 and _time >= 1.18:
			if glen._commit("met_mouse"):
				mouse.respond("happy")
			else:
				_time = 0
		return
	if _phase == FINISHED:
		return
	if _phase == SHARING and _since > .43:
		if mouse.offer_from(_offered,_seed()):
			leaf.present(_offered,false,false)
			_set_phase(TAKING)
		else:
			_bounce(d)
		return
	if _phase == OPENING and _since > .57:
		if mouse.present_to(_seed()):
			_set_phase(GIVING)
		else:
			_bounce(d)
		return
	if _phase in [TAKING,GIVING]:
		var event := mouse.take_transfer()
		if not event.is_empty():
			var kind: int = MOUSE.Transfer.RECEIVED if _phase == TAKING else MOUSE.Transfer.PRESENTED
			if event.get("kind") == kind and event.get("line") == _offered:
				var done: bool = glen._commit("share_seed" if _phase == TAKING else "take_seed",-1,_offered)
				if done:
					_set_phase(FINISHED)
					_show = appearance(glen.record.state)
					leaf.present(_offered,kind == MOUSE.Transfer.PRESENTED,false)
					leaf.respond("collect")
					mouse.respond("happy")
					glen.sound.cue("tickle","cup",6,PLACE+TRAY)
				else:
					_reset(glen.record.state)
			else:
				_bounce(d)
		elif _since > 2.0:
			_bounce(d)

func prompt(d: Dictionary) -> String:
	if not home.beside_leaf() or _time < .82 or _phase != NONE or d.nest.met < 0:
		return ""
	if N.ready(d):
		return "Uncurl the leaf"
	if N.shareable(d):
		return "Leave one seed"
	return "Wiggle a finger"

func tip(d: Dictionary) -> String:
	if not home.beside_leaf():
		return "That little rustle… here she comes."
	if _phase in [TAKING,SHARING]:
		return "I’ll leave it on the edge where she can reach."
	if _phase in [OPENING,GIVING]:
		return "Here she comes…"
	if d.nest.met < 0:
		return "If I stay still, she might come out."
	if N.ready(d):
		return "Someone’s tied it up with a blade of grass."
	if N.pending(d):
		return "I’ll look again in a little while."
	if N.shareable(d):
		return "A %s seed? I have plenty." % G.title(d,d.selected)
	return "She wrinkles her nose when I do this."

func press(d: Dictionary) -> void:
	if prompt(d).is_empty():
		return
	glen._until = 0.0
	if N.ready(d):
		_offered = d.nest.gift
		leaf.respond("open")
		leaf.set_open(true)
		_set_phase(OPENING)
	elif N.shareable(d):
		_offered = d.selected
		leaf.present(_offered,true,false)
		leaf.respond("touch")
		_set_phase(SHARING)
	else:
		leaf.respond("touch")
		mouse.respond("greet")

func shot() -> Dictionary:
	var look := PLACE + Vector3(.01,.258,-.14)
	var eye := look+Vector3(.33,.385,1.22)
	if home.distance > .03:
		var follow := home.shot()
		var mix := smoothstep(.03,1.34,home.distance)
		look = look.lerp(follow.aim,mix)
		eye = eye.lerp(follow.eye,mix)
	return {"aim":look,"eye":eye,"fov":40.0}
