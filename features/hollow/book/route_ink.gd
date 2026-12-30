extends RefCounted
## Short pencil strokes on known paths. A sightline, a proposed errand
## or a friend’s report never paints terrain on the other side of a gap.
const SURVEY := preload("res://features/hollow/book/atlas/projection.gd")
const REACH := preload("res://features/hollow/glen/land/reach_map.gd")
const ALONG := {
	"lane":"town", "roots":"hollow", "window":"hollow", "pods":"hollow",
	"frame":"hollow","south":"hollow","beech":"hollow","oak":"hollow","skiff":"hollow"
}
const SIDE := {
	"beech":[REACH.PLOTS[0]] + REACH.RAIN_NORTH,
	"oak":REACH.EAST_S + REACH.RAIN_SOUTH,
	"skiff":[Vector2(108.,-32.82),Vector2(109.26,-35.37),Vector2(110.54,-39.75),
		Vector2(109.62,-41.73),Vector2(106.38,-41.73),Vector2(105.46,-39.75),
		Vector2(106.72,-35.37)],
	"frame":[Vector2(11.2,-32.12),Vector2(11.86,-33.85)],
	"south":[Vector2(75,-35.95),Vector2(78.3,-33.2),Vector2(80,-29.6),
		Vector2(83,-29.6),Vector2(87,-29.6),Vector2(90,-33.)],
	"window":[Vector2(27,-35.4),Vector2(27,-39.5),Vector2(26.6,-42.4)],
	"pods":[Vector2(27,-35.4),Vector2(25.02,-36.62)]
}
var _strokes := {}

func _init() -> void:
	for chain: String in ALONG:
		var street: bool=ALONG[chain]=="town"
		var route: Array=SIDE.get(chain,SURVEY.TRAILS[ALONG[chain]])
		var points:=PackedVector2Array()
		# Spacing is fixed in survey units and independent of screen zoom.
		# Identify each sample by where it lies, never its order in a list.
		for j in range(1,route.size()):
			var a: Vector2=route[j-1]
			var b: Vector2=route[j]
			var n:=ceili(a.distance_to(b)/(9. if street else 2.83))
			if j==1:points.append(a)
			for k in n:points.append(a.lerp(b,float(k+1)/n))
		var strokes: Array=[]
		for p in points:
			var key:="_%s_%d_%d"%[chain,roundi((p.x+64.)*10.),roundi((p.y+187.)*10.)]
			strokes.append({"point":p,"id":key})
		_strokes[chain]=strokes

func observe(map: Dictionary, zone: String, feet: Vector3) -> void:
	if not feet.is_finite():return
	var current:=SURVEY.xz(feet)
	var step:=9.8 if zone=="town" else 2.24
	for chain: String in _strokes:
		if ALONG[chain]!=zone:continue
		for mark: Dictionary in _strokes[chain]:
			if not map.has(mark.id) and current.distance_squared_to(mark.point)<=step*step:
				map[mark.id]=2

func _known(map: Dictionary, chain: String, p: Vector2) -> bool:
	# Old story checkpoints establish a small number of unavoidable walks.
	# Restore these in memory. Optional side trips stay blank on old pages.
	var reached:=func(id: String):return int(map.get(id,0))==2
	match chain:
		"lane":
			return reached.call("bank") or (reached.call("log") and p.x<=112.) or (reached.call("park") and p.x<=65.)
		"roots":
			if p.x<=1. and reached.call("tree"):return true
			if p.x<=16.3 and reached.call("nest"):return true
			if p.x<=27. and reached.call("cottage"):return true
			if p.x<=31.67 and reached.call("glen_path"):return true
		"window":return reached.call("cottage")
	return false

func draw(map: Dictionary, marks: Array) -> void:
	for chain: String in _strokes:
		var part:=0
		var zone: String=ALONG[chain]
		for mark: Dictionary in _strokes[chain]:
			if not map.has(mark.id) and not _known(map,chain,mark.point):
				part+=1
				continue
			var p: Vector2=mark.point
			marks.append({"id":mark.id,"title":"","words":"","point":Vector3(p.x,0.,p.y),
				"kind":"path","path_id":"%s_%d"%[chain,part],"zone":zone,"stage":"visited",
				"radius":8.3 if zone=="town" else 2.52,"track":""})
