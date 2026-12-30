extends RefCounted
## The wooded rim of Rainwater Hollow. The walk and camera clearances stay
## in reach_map. Everything here is decorative, route-local and built once.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const GROWTH := preload("res://features/hollow/glen/land/rain_wood_growth.gd")
const THICKET := preload("res://features/hollow/glen/land/rain_thicket.gd")
const MEADOW := preload("res://features/hollow/glen/land/rain_meadow.gd")
const BARK := preload("res://features/hollow/glen/land/greenhouse_bark.gdshader")
const NEAR_TREES := [Vector2(106.7, -49.6), Vector2(111.2, -49.4), Vector2(115.6, -45.7),
	Vector2(106.7, -24.1), Vector2(111.4, -24.7)]
const MID_TREES := [Vector2(118.7, -51.8), Vector2(121.6, -44.5), Vector2(119.1, -38.8),
	Vector2(121.5, -32.1), Vector2(118.6, -23.5), Vector2(112.7, -55.6),
	Vector2(105.7, -55.4), Vector2(101.3, -52.5), Vector2(112.3, -18.3),
	Vector2(105.0, -19.4), Vector2(99.8, -21.1)]
const FAR_TREES := [Vector2(129.0, -52.0), Vector2(127.0, -44.3), Vector2(129.0, -37.0),
	Vector2(127.4, -29.2), Vector2(129.8, -21.0), Vector2(121.0, -60.0),
	Vector2(112.4, -62.0), Vector2(102.8, -60.0), Vector2(119.6, -12.0),
	Vector2(110.0, -11.2), Vector2(100.8, -13.0), Vector2(138.0, -48.0),
	Vector2(136.8, -38.0), Vector2(139.5, -28.0)]
const RIM := [Vector2(99.0, -46.4), Vector2(101.2, -47.5), Vector2(104.2, -47.8),
	Vector2(107.1, -47.7), Vector2(109.5, -47.8), Vector2(112.9, -46.8),
	Vector2(114.6, -43.8), Vector2(115.1, -40.7), Vector2(115.2, -36.6),
	Vector2(114.8, -32.0), Vector2(114.3, -28.2), Vector2(111.9, -26.5),
	Vector2(108.8, -26.1), Vector2(105.4, -26.0), Vector2(101.8, -25.8), Vector2(98.7, -26.4)]
const ISLANDS := [Vector2(99.0, -35.4), Vector2(99.7, -38.5), Vector2(101.1, -35.2),
	Vector2(101.1, -39.2), Vector2(104.6, -36.1), Vector2(104.5, -38.8),
	Vector2(107.7, -28.7), Vector2(108.0, -45.6)]

## Keep even the outer edge of a plant away from the walk, work surface and
## authored camera positions. The distant tree ranks sit outside these areas.
static func _clear(p: Vector2, radius: float) -> bool:
	if p.x > 105.05-radius and p.x < 110.95+radius and p.y > -42.5-radius and p.y < -31.5+radius:
		return false
	if MAP.trail_distance(p) < 1.18+radius:
		return false
	for view: Vector2 in MAP.RAIN_VIEWS:
		if p.distance_to(view) < 0.85+radius:
			return false
	return p.distance_to(MAP.RAIN_TREE) > 1.55+radius

static func _flush(host: Node3D, s: SCULPT, label: String, near: bool, bark: Material) -> void:
	if s.wood.count:
		host._mesh(s.wood.finish(bark), label+"Bark", host, near)
	if s.foliage.count:
		host._mesh(s.foliage.finish(host._leaf), label+"Leaves", host, false)
	if s.moss.count:
		host._mesh(s.moss.finish(host._moss), label+"Moss", host, false)
	if s.herbs.count:
		host._mesh(s.herbs.finish(host._paint), label+"Understory", host, false)

static func _plant(s: SCULPT, p: Vector2, size: Vector2, height: float, phase: float, rng: RandomNumberGenerator) -> void:
	if not _clear(p, maxf(size.x, size.y)*1.23):
		return
	GROWTH.mound(s, p, size, height, phase)
	var dark := GROWTH.GREEN.srgb_to_linear()
	var gold := GROWTH.GOLD.srgb_to_linear()
	for j in 5:
		var a := phase+float(j)*2.39996
		var r := rng.randf_range(0.18, 0.82)
		var lobe := 1.0+0.14*sin(3.0*a+phase)+0.07*cos(5.0*a-phase*0.6)
		var q := p+Vector2(cos(a), sin(a))*size*r*lobe
		var h := -0.078+height*pow(1.0-r*r, 0.74)*(1.0+0.08*r*sin(3.0*a+phase))
		var at := GROWTH.floor_at(q, h)
		s.tuft(at, rng.randf_range(0.045, 0.085), a, dark.lerp(gold, rng.randf_range(0.30, 0.70)))
	if size.x > 0.53:
		for j in 2:
			var a := phase+2.39996*j
			var q := p+Vector2(cos(a), sin(a))*0.23
			GROWTH.clover(s, GROWTH.floor_at(q, height-0.083), rng.randf_range(0.48, 0.80), a, dark.lerp(gold, 0.30+0.17*j))
		if rng.randf() < 0.58:
			for j in 3:
				var a := phase+float(j)*2.4
				var q := p+Vector2(cos(a), sin(a))*0.16
				var tint := Color("e9b4bc" if j == 0 else "f1d7a1").srgb_to_linear()
				GROWTH.flower(s, GROWTH.floor_at(q, height-0.083), rng.randf_range(0.16, 0.23), a, tint)

## The broad bank is kept separate from the close trees. The two more distant
## ranks share north/south batches for frustum culling on smaller devices.
static func mount(host: Node3D) -> void:
	var bark := ShaderMaterial.new()
	bark.shader = BARK
	var s := SCULPT.new()
	GROWTH.ridge(s)
	_flush(host, s, "RainwoodRise", false, bark)
	var rng := RandomNumberGenerator.new()
	rng.seed = 913807
	for half in 2:
		s = SCULPT.new()
		for i in NEAR_TREES.size():
			var p: Vector2 = NEAR_TREES[i]
			if (0 if p.y < -37.0 else 1) == half:
				GROWTH.tree(s, p, i, true)
		for i in RIM.size():
			var centre: Vector2 = RIM[i]
			if (0 if centre.y < -37.0 else 1) != half:
				continue
			for j in 3:
				var a := float(i)*0.91+float(j)*2.39996
				var p := centre+Vector2(cos(a), sin(a))*(0.24+0.27*j)
				var size := Vector2(rng.randf_range(0.69, 1.13), rng.randf_range(0.74, 1.24))
				_plant(s, p, size, rng.randf_range(0.20, 0.36), a, rng)
			if i%3 == 0 and _clear(centre, 0.64):
				s.fern(GROWTH.floor_at(centre, -0.018), 0.42+0.07*sin(i), float(i)*2.4, GROWTH.GREEN.srgb_to_linear())
		for i in ISLANDS.size():
			var centre: Vector2 = ISLANDS[i]
			if (0 if centre.y < -37.0 else 1) != half:
				continue
			for j in 3:
				var a := float(i)*1.2+float(j)*2.39996
				var p := centre+Vector2(cos(a), sin(a))*(0.10+0.11*j)
				_plant(s, p, Vector2(0.30, 0.36), 0.13+0.025*j, a, rng)
			if _clear(centre, 0.52):
				for j in 2:
					var a := float(i)*2.4+float(j)*2.1
					var p := centre+Vector2(cos(a), sin(a))*0.13
					GROWTH.clover(s, GROWTH.floor_at(p, 0.025), 0.48+0.09*j, a,
						GROWTH.GREEN.srgb_to_linear().lerp(GROWTH.GOLD.srgb_to_linear(), 0.36+0.15*j))
				if i%2 == 0:
					for j in 2:
						var a := float(i)*1.7+float(j)*2.4
						var p := centre+Vector2(cos(a), sin(a))*0.14
						GROWTH.flower(s, GROWTH.floor_at(p, 0.02), 0.17+0.04*j, a,
							Color("e9b4bc" if j == 0 else "f1d7a1").srgb_to_linear())
		_flush(host, s, "RainwoodNear%d" % half, true, bark)
	var trees: Array = MID_TREES+FAR_TREES
	for half in 2:
		s = SCULPT.new()
		for i in trees.size():
			var p: Vector2 = trees[i]
			if (0 if p.y < -37.0 else 1) != half:
				continue
			GROWTH.tree(s, p, 17+i, false, i >= MID_TREES.size())
			if i < MID_TREES.size():
				# A low skirt around the middle trunks breaks the bare horizon.
				for j in 2:
					var a := float(i)*2.39996+float(j)*2.1
					var q := p+Vector2(cos(a), sin(a))*(1.48+0.18*j)
					GROWTH.mound(s, q, Vector2(0.94, 1.08), 0.31+0.04*j, a)
					GROWTH.clover(s, GROWTH.floor_at(q, 0.20), 0.88+0.10*j, a,
						GROWTH.GREEN.srgb_to_linear().lerp(GROWTH.GOLD.srgb_to_linear(), 0.42))
		_flush(host, s, "RainwoodDepth%d" % half, false, bark)
	# These pockets sit between the high trees, clear of the rill and the walk.
	var meadow := MEADOW.new()
	meadow.name = "RainMeadow"
	host.add_child(meadow)
	meadow.setup()
	if host._season >= 0:
		meadow.set_season(host._season)
	host._hearts.append(meadow._material)
	var thicket := THICKET.new()
	thicket.name = "RainThicket"
	host.add_child(thicket)
	thicket.setup()
	if host._season >= 0:
		thicket.set_season(host._season)
	host._hearts.append(thicket._material)
