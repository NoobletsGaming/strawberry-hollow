extends "res://tests/sandboxed_test.gd"
## Blending, priority and edge cases independent of frame rate and device.
const MIX := preload("res://features/hollow/immersion/stream/current.gd")
const BROOK := {"dominant":&"stream","outdoor":true,"quiet":false}
const HIGH := {"dominant":&"pool","outdoor":true,"quiet":false}
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",label)


func _pace(fps: int) -> void:
	var flow := MIX.new()
	var n := MIX.source(MIX.ISLE.x)
	var s := MIX.source(MIX.ISLE.y)
	var dt := 1./fps
	var largest := .0
	for i in fps*4:
		var before := flow.north
		flow.step(dt,n,BROOK,false,{})
		largest = maxf(largest,absf(flow.north-before))
	_check(largest<.06 and flow.north>.75 and flow.south<.20,"Fades onto north post")
	for i in fps*12:
		flow.step(dt,n.lerp(s,minf(1.,float(i)/(fps*8))),BROOK,false,{})
		_check(flow.north*flow.north+flow.south*flow.south<1.01,"Crossing gain ceiling")
	_check(flow.south>.74 and flow.north<.20,"Southern post takes over")
	for veto: Dictionary in [{},{"dominant":&"stream","quiet":false,"outdoor":false},
			{"dominant":&"stream","outdoor":true,"quiet":true},{"dominant":&"meadow","outdoor":true,"quiet":false}]:
		for i in fps:
			flow.step(dt,s,BROOK,false,{})
		for i in fps:
			flow.step(dt,s,veto,false,{})
		_check(flow.north<.002 and flow.south<.002 and flow.quiet,"Fails quiet on missing or vetoed information")
	for i in fps*3:
		flow.step(dt,Vector3(95.01,s.y,s.z),BROOK,false,{})
	_check(flow.quiet and flow.south<.002,"No new voice past east boundary")
	var count := 0
	var point := MIX.POOLS.MAIN
	var rings := {"ring_id":0,"diverted":false}
	flow.hush()
	for i in fps*15:
		# Missed visits, focus and a reading break must not queue old sounds.
		var held := i>=fps*4 and i<fps*6
		if i==fps: rings.ring_id=5
		if i==fps*4: rings.ring_id=6
		if i==fps*5: rings.ring_id=7
		if i==fps*6+1: rings.ring_id=8
		if i==fps*8: rings.ring_id=9
		if i==fps*9: rings.ring_id=0
		if i==fps*10: rings.ring_id=1
		if flow.step(dt,point,HIGH,held,rings):
			count+=1
			_check(i in [fps,8*fps,10*fps],"Only a fresh visible splash sounds")
	_check(count==3,"Three audible splashes in this visit")
	for i in fps*3:
		flow.step(dt,MIX.POOLS.STILL,HIGH,false,{"ring_id":1,"diverted":false})
	_check(flow.pool<.32,"Still water does not borrow the main flow")
	for i in fps*4:
		flow.step(dt,MIX.POOLS.STILL,HIGH,false,{"ring_id":1,"diverted":true})
		if i==floori(fps*.72):
			_check(not flow.lower,"A new branch is silent until the water arrives")
	_check(flow.lower and flow.pool>.86,"A live branch reaches the lower water")
	_check(flow.step(dt,point,HIGH,false,{"ring_id":2,"diverted":true,"second":false}) and not flow.lower,
			"Only the upper splash was visible")
	_check(flow.step(dt,point,HIGH,false,{"ring_id":3,"diverted":true,"second":true}) and flow.lower,
			"The new surface reports water in both pools")
	flow.hush()
	_check(not flow.step(dt,point,HIGH,false,{"ring_id":90}),"Mounting a well-used pool gives no cue")
	_check(not flow.step(dt,Vector3.INF,HIGH,false,{"ring_id":91}) and flow.quiet,"Lost position")
	_check(not flow.step(NAN,point,HIGH,false,{"ring_id":92}) and flow.quiet,"Lost frame")


func _run() -> void:
	for rate in [15,30,60,120]:
		_pace(rate)
	print("STREAM ",failures," failures")
	quit(0 if failures==0 else 1)
