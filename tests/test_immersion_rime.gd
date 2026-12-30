extends "res://tests/sandboxed_test.gd"
## The shaded edge stays silver after the garden dew is gone. Frost must
## neither move the dewdrop nor keep a firefly awake.
const SEASONS := preload("res://features/hollow/immersion/year.gd")
const AIR := preload("res://features/hollow/immersion/lantern/dusk.gd")
const LEAF := preload("res://features/hollow/immersion/lantern/leafbed.gd")
const CLEAR := {"sky_exposed":true,"cloud":.05,"mist":.08,"breeze":.14,"drizzle":.0}
var errors := 0
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, why: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		if errors<6:
			push_error(why)


func _read(air: AIR, hour: float, weather: Dictionary) -> float:
	air.observe(weather)
	air.sample(.0,hour,.35,true)
	return air.rime


func _two_years() -> void:
	var year := SEASONS.new()
	var air := AIR.new()
	var silver := 0
	for d in 8*SEASONS.TERM:
		year.read(d)
		air.wake(year)
		for weather in [CLEAR,{"sky_exposed":true,"cloud":.96,"mist":.7,"breeze":.0,"drizzle":.0}]:
			air.observe(weather)
			var previous := 1.
			for minute in range(0,1440,10):
				var hour := minute/60.
				air.sample(.0,hour,.35,true)
				var cold := air.rime
				_expect(is_finite(cold) and cold>=.0 and cold<=1.,"Frost has a bounded amount")
				if hour>=7.:
					_expect(cold<=previous+.00001, "No new silver once the sun is up")
				if year.index!=3 or hour<4.2 or hour>=10.3:
					_expect(cold==.0,"Summer and warm hours never use the winter finish")
				var dawn := smoothstep(4.7,5.4,hour)*(1.-smoothstep(6.32,6.75,hour)) if year.index==3 else .0
				_expect(is_equal_approx(air.wet,dawn),"The original garden dew window")
				if minute==440 and cold>.50:
					silver+=1
					_expect(air.wet==.0 and air.expected(hour)==0,"Visible on the way from the pillow, without dew")
				previous=cold
	_expect(silver>=52,"At least thirteen mornings a winter in clear and cloudy weather")
	print("SILVER mornings ",silver," of ",4*SEASONS.TERM," sampled clear and cloudy")


func _withdraw() -> void:
	var year := SEASONS.new()
	year.read(67)
	var air := AIR.new()
	air.wake(year)
	var full := _read(air,7.2,CLEAR)
	var half := _read(air,8.5,CLEAR)
	var dim := CLEAR.duplicate()
	dim.cloud=.95
	dim.mist=.65
	var overcast := _read(air,8.5,dim)
	_expect(full>.65 and half<full and half>.0 and overcast>half,"Shaded edges last longer")
	var rain := CLEAR.duplicate()
	rain.drizzle=.66
	_expect(_read(air,7.,rain)==.0 and air.wet>.84,"A shower leaves liquid instead")
	var inside := CLEAR.duplicate()
	inside.sky_exposed=false
	for weather in [inside,{},{"sky_exposed":true}, {"sky_exposed":true,"cloud":NAN,"mist":.1,"breeze":.2,"drizzle":.0}]:
		_expect(_read(air,7.2,weather)==.0,"Only with an outdoor forecast")
	_expect(_read(air,NAN,CLEAR)==.0,"Ignore invalid time")
	_expect(is_equal_approx(full,_read(air,7.2,CLEAR)),"Returning to a saved time gives the same frost")
	var leaf := LEAF.new()
	root.add_child(leaf)
	leaf.setup()
	var before := leaf.drops()
	var at := leaf.footmark()
	var mesh := leaf._leaves.mesh
	var children := leaf.get_child_count()
	leaf.light_at(.0,Vector3.INF,.0,.74,full)
	_expect(is_equal_approx(leaf._rime,full) and is_zero_approx(leaf._wet),"A dry, cold leaf")
	leaf.light_at(.0,Vector3.INF,.0,.74,.0001)
	leaf.light_at(.0,Vector3.INF,.0,.74,.0)
	_expect(leaf._rime==.0 and leaf.drops()==before and leaf.footmark().is_equal_approx(at),
			"A clean melt with the same drops and feet")
	leaf.light_at(.0,Vector3.INF,.0,.5,NAN)
	_expect(leaf._rime==.0 and leaf._leaves.mesh==mesh and leaf.get_child_count()==children,
			"One clover all year with no extra weather geometry")
	leaf.free()


func _run() -> void:
	_two_years()
	_withdraw()
	print("WINTER LEAVES ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
