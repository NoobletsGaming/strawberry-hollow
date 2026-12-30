extends "res://tests/sandboxed_test.gd"

const AIR:=preload("res://features/hollow/morning/canopy_weather.gd")
const DAY:=preload("res://features/hollow/morning/day.gd")

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var previous:=AIR.read(0.,true)
	var failed:=false
	var shower_minutes:=0
	var peak:=0.
	var rain_at:=-1
	for minute in range(0,84*1440+4,4):
		var w:=AIR.read(minute,true)
		if w.drizzle>.35:shower_minutes+=4
		if minute<1860 and w.drizzle>.002:failed=true
		if w.drizzle>peak and minute%1440>8*60 and minute%1440<16*60:
			peak=w.drizzle
			rain_at=minute
		for key in ["cloud","drizzle","mist","breeze"]:
			if w[key]<0. or w[key]>1. or not is_finite(w[key]) or absf(w[key]-previous[key])>.08:
				failed=true
		previous=w
	var day:=DAY.new()
	var clock:=root.get_node("WorldClock")
	var saved:float=clock.world_minutes
	day._clock=clock
	day._solo=true
	day.awake=true
	day.beat=&"morning"
	clock.world_minutes=rain_at
	var baseline:=day.weather()
	if not baseline.sky_exposed or baseline.drizzle<.75:failed=true
	day.cutaway=1.
	var inside:=day.weather()
	if inside.sky_exposed or inside.cloud!=baseline.cloud:failed=true
	day.cutaway=0.
	day.weather().clear()
	clock.world_minutes=rain_at + 2240.0
	if day.weather()==baseline:failed=true
	clock.world_minutes=rain_at
	if day.weather()!=baseline:failed=true
	day.beat=&"dream"
	if day.weather().sky_exposed:failed=true
	clock.world_minutes=saved
	day.free()
	if shower_minutes<800 or shower_minutes>34000:failed=true
	print("HOLLOW WEATHER ", "FAIL" if failed else "PASS"," showers=",shower_minutes, " peak_day_min=",rain_at, " peak=",peak)
	quit(1 if failed else 0)
