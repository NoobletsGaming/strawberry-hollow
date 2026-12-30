extends RefCounted
## One calendar for the nursery, the bank and the village. The cycle is read
## from the same absolute day as the rest of the adventure.
const TERM := preload("res://features/hollow/glen/habitat.gd").TERM
const WATCH := preload("res://features/hollow/immersion/watch.gd")
const LEAF := [Color(1.,1.,1.),Color(.88,1.04,.85),Color(1.45,.83,.53),Color(.93,.86,.98)]
const FLOWER := [Color(1.,1.,1.),Color(1.15,.94,.76),Color(1.07,.62,.41),Color(.81,.88,1.)]
var index := 0
var day := 0
var absolute := 0
var leaves := Color.WHITE
var petals := Color.WHITE
var gust := .0
var _vigour := .0


func read(today:int, glen:Node = null) -> void:
	absolute=maxi(0,today)
	day=posmod(absolute,TERM)
	index=posmod(floori(float(absolute)/TERM),4)
	if is_instance_valid(glen) and glen.has_method("season_index"):
		var live := int(glen.season_index())
		if live>=0 and live<=3:
			index=live
	var t := smoothstep(float(TERM-6),float(TERM),float(day))
	leaves=LEAF[index].lerp(LEAF[(index+1)%4],t)
	petals=FLOWER[index].lerp(FLOWER[(index+1)%4],t)
	_vigour = [.76,.56,1.,.8][index]


func breeze(seconds:float,hour:float) -> float:
	# A passing gust has a long, quiet tail. The same pulse reaches each
	# blade and loose seed, with a small delay across the bend.
	var front := .5+.32*sin(.24*seconds+absolute*5.7)+.18*cos(.17*seconds+hour*.48)
	gust = _vigour*smoothstep(.47,.87,front)
	return clampf((.64+.26*gust)*WATCH.breeze(seconds,absolute)+.25*gust,.02,1.)


func nesting() -> bool:
	return index==0 and day>=2 and day<=18


func chill(hour:float) -> float:
	if index!=3:
		return 0.
	return (.36+.64*(1.-smoothstep(7.7,11.8,hour))+ .57*smoothstep(17.,20.,hour)) \
		* smoothstep(-1.,4.,float(day))*(1.-smoothstep(16.,21.,float(day)))
