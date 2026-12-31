extends Node3D
## Visible planting sites beside the pools. The skiff and splashes continue
## to belong to the watercourse. All growth comes from the shared minute.
const G := preload("res://features/hollow/glen/garden.gd")
const S := G.RAIN.SILL
const SOIL := preload("res://features/hollow/glen/rain/seep.gd")
const GRAIN := preload("res://features/hollow/glen/rain/grain.gd")
const SPRIG := preload("res://features/hollow/glen/rain/spray.gd")
var soil: SOIL
var grain: GRAIN
var flowers: Array[SPRIG] = []
var yard: Node3D
var _choice := -1
var _line := ""
var _wake := -1
var _ages := Vector2(-10,-10)

func setup(host: Node3D) -> void:
	yard = host
	name = "BankGardens"
	hide()

func build() -> void:
	if soil != null:
		return
	soil = SOIL.new()
	add_child(soil)
	soil.setup(yard.rill,yard.landings,yard.stones.sites)
	grain = GRAIN.new()
	add_child(grain)
	grain.setup()
	for side in 2:
		var plant := SPRIG.new()
		add_child(plant)
		plant.setup(side)
		plant.position = soil.anchor(side)
		flowers.append(plant)

func clear_choice() -> void:
	if grain!=null:
		grain.stop()
	_choice = -1
	_line = ""
	_wake = -1

func choose(side: int,line: String) -> void:
	_choice = side
	_line = line
	_wake = -1

func stir(side: int) -> void:
	_wake = side
	flowers[side].touch()

func answer(side: int, note: int, d: Dictionary) -> void:
	# Open the same real bloom before sending its first impulse. An
	# opening stem must not swallow the low note on a cold morning.
	if side!=_wake:
		_wake = side
		advance(d,0.0)
	flowers[side].answer(note)

func spill(into: Array) -> void:
	# Account for the trip down the channel before the trickle reaches
	# the indent in the bank. This small effect grants no extra growth.
	for side in 2:
		if into[side]>0:
			_ages[side] = -1.29

func clear() -> void:
	clear_choice()
	_ages = Vector2(-10,-10)
	hide()

func anchor(side: int) -> Vector3:
	return soil.anchor(side)

func tip(side: int) -> Vector3:
	return anchor(side)+flowers[side].crown()

func advance(d: Dictionary,delta: float) -> void:
	var bank: Array = d.rain.bank
	if bank[0]<0 and bank[1]<0:
		if visible:
			clear()
		return
	build()
	show()
	var season := G.season(d)
	var now := clampf(yard.glen.day._clock.world_minutes,d.minute,d.minute+.999999)
	for side in 2:
		var shown: bool = bank[side]>=0
		var earth := S.at(d,side)
		var wet: bool = shown and not earth.is_empty() and earth.wet>=0
		if not shown or not wet:
			_ages[side] = -10.0
		elif _ages[side]>-3.0:
			_ages[side] += delta
			if _ages[side]>2.60:
				_ages[side] = -10.0
		var t := _ages[side] if _ages[side]>=0 else -1.0
		soil.present(side,shown,wet and (_ages[side]<-3.0 or _ages[side]>=0.0),t,season)
		var preview := side==_choice and _line!=""
		var plant := flowers[side]
		var code: String = _line if preview else earth.get("line","")
		if not shown or code=="":
			plant.hide()
			continue
		plant.show()
		var f := 1.0 if preview else S.growth(earth,now)
		var open := preview or (f>=1.0 and (side==_wake or S.opens(code,side,d.minute)))
		plant.present(code,f,1.0 if open else .0,season,preview)
		plant.advance(delta)
