extends "res://tests/sandboxed_test.gd"
## The rack keeps its order and every study fits its square at journal sizes.

const ART := preload("res://features/hollow/glen/blooms/swatch_ink.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures+=1
		printerr("FAIL: "+detail)

func _run() -> void:
	_check(ART.mask("swatch:")==0,"An undyed rack is valid")
	_check(ART.mask("swatch:bilberry,lilac")==5,"Earned colours select their own positions")
	_check(ART.mask("swatch:lilac,bilberry,bilberry")==5,"Order and repeats do not change the rack")
	for code: String in ["","cloth:bilberry","swatch:unknown","swatch:bilberry,","swatch:marigold:1"]:
		_check(ART.mask(code)<0,"Unknown or malformed codes are rejected")
	_check(ART.square(Rect2(10,20,100,40)).is_equal_approx(Rect2(40,20,40,40)),
		"Wide boxes centre the square")
	_check(ART.square(Rect2(Vector2(INF,0),Vector2.ONE)).size==Vector2.ZERO,"Nonfinite boxes are safe")
	ART.draw_keepsake(null,"swatch:bilberry",Rect2(0,0,48,48))
	for bits in 8:
		var painter := ART.Painter.new(null,Vector2.ZERO,1.0,bits)
		painter.tracking=true
		painter.draw_study()
		_check(painter.has_ink and Rect2(0,0,100,100).encloses(painter.bounds),
			"All painted edges stay in the square")
		for side in [48.0,172.0]:
			var scaled := Rect2(painter.bounds.position*side/100.0,painter.bounds.size*side/100.0)
			_check(Rect2(0,0,side,side).encloses(scaled) and scaled.size.x>side*0.84,
				"The rack fits and remains broad at %.0f pixels" % side)
	if failures==0:
		print("PASS: Swatch ink codes, rack order and painted bounds")
	quit(1 if failures else 0)
