extends RefCounted
## The meeting keeps a permanent drawing of Chibi's droplets. The spider
## drinks from that arrangement, and the neighbours return water to it.
## Never charge a sip or a pour here. Only the simulation may do that.
const WEB := preload("res://features/hollow/dew_web.gd")
const SPARES := [Vector2(0.61,0.43),Vector2(0.30,0.52),Vector2(0.42,0.19),Vector2(0.65,0.73)]

var _silk: WEB
var _views: Array[WEB.Bead] = []
var _portions := 0
var _sips := 0
var _fills := 0
var _moving := -1
var _time := 0.0
var _from := 0.0
var _to := 0.0
var _delay := 0.0

func setup(silk: WEB, state: Dictionary) -> void:
	_silk = silk
	# On reload and during the original visit start from the same spoon
	# marks. The number of pours is separate from the number of pearls.
	for drop in _silk._drops:
		drop.landing += drop.shift
		drop.shift = Vector3.ZERO
		drop.remaining = 1.0
		drop.thanks = false
		_views.append(drop)
	# One mouthful may be spread over several pearls. An early handback
	# may leave a thread for the next neighbour to fill.
	while _views.size() < WEB.NEED:
		var free := Vector3.ZERO
		var widest := -1.0
		for uv: Vector2 in SPARES:
			var spot := _silk.to_local(_silk.target(uv))
			var gap := INF
			for bead in _views:
				gap = minf(gap,bead.landing.distance_to(spot))
			if gap > widest:
				free = spot
				widest = gap
		_views.append(_silk._bead(free,0.032,-4.0,true))
	_silk._round_water.assign(_views)
	_apply(state,false)
	_silk.advance(0.0)

func next_mark() -> Vector2:
	var bead := _views[(_sips+_portions)%WEB.NEED]
	var mark := bead.landing - WEB.CORNER
	return Vector2(mark.x / WEB.SPAN.x,mark.y / WEB.SPAN.y)

func _apply(state: Dictionary, show_change: bool) -> void:
	var last := _sips
	var pours := _fills
	_sips = int(state.sips)
	_fills = int(state.web_refills)
	_portions = int(state.portions)
	_moving = -1
	_time = 0.0
	_delay = 0.0
	if show_change and _sips == last+1 and _fills == pours and state.now - state.last_sip < 1.6:
		_moving = last % WEB.NEED
		_from = 1.0
		_to = 0.0
		var chosen := _views[_moving]
		chosen.thanks = true
		_silk._begin_tending(chosen)
		_silk._slide = Vector3.ZERO
		_delay = _silk._approach + 0.16
	elif show_change and _fills == pours+1 and _sips == last and state.now - state.last_web < 1.6:
		_moving = (_sips + _portions - 1) % WEB.NEED
		_from = 0.0
		_to = 1.0
		_views[_moving].impact = _silk._time
	for i in _views.size():
		var slot := i % WEB.NEED
		if slot == _moving:
			_views[i].portion = _from
		else:
			_views[i].portion = 1.0 if posmod(slot-_sips,WEB.NEED) < _portions else 0.0
			_views[i].remaining = 1.0
	if not show_change:
		_silk._held = null
		_silk._waiting = null
		_silk.advance(0.0)

func update(delta: float, state: Dictionary, visible_here: bool) -> void:
	if state.sips != _sips or state.web_refills != _fills or state.portions != _portions:
		_apply(state,visible_here)
	if _moving == -1:
		return
	_time += delta
	var t := smoothstep(_delay,_delay + 0.32,_time) if visible_here else 1.0
	for i in range(_moving,_views.size(),WEB.NEED):
		_views[i].portion = lerpf(_from,_to,t)
	if t >= 1.0:
		_moving = -1
