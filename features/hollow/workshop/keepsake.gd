extends RefCounted
## The book holds a pair of little cuttings. Their colour and crossing order
## come from the finished work in this save, never the last hover or draft.

const CARD := preload("res://features/hollow/workshop/sampler.gd")
const LOOM := preload("res://features/hollow/workshop/woven.gd")

static func _name(code: int) -> String:
	return CARD.DYES[LOOM.dye_of(code)] + " " + CARD.NAMES[LOOM.pattern_of(code)].to_lower()


static func page(work: Dictionary) -> Dictionary:
	var home := int(work.get("stool", -1))
	var gift := int(work.get("rack", -1))
	if home < 0 and gift < 0:
		return {}
	var words := ""
	if home == gift:
		words = "%s. One for my stool and one for Briar’s rack. I wonder if she’ll spot the pair." % _name(home)
	elif home < 0:
		words = "%s. I left mine beside Briar’s. She tucks her ends in so neatly." % _name(gift)
	elif gift < 0:
		words = "%s. When I sit at the window I can feel the criss-cross under my fingers." % _name(home)
	else:
		words = "%s on my stool. %s on Briar’s rack. My fingers know the way now." % [_name(home), _name(gift)]
	return {"id":"my_weaving", "title":"My weaving", "words":words,
		"code":"%d,%d" % [home, gift], "sketch":draw}


static func draw(c: Control, code: String, box: Rect2) -> void:
	var pair := code.split(",")
	if pair.size() != 2:
		return
	var cuts := PackedInt32Array()
	for s in pair:
		var design := int(s)
		if s.is_valid_int() and design >= 0 and design < LOOM.CODE_COUNT:
			cuts.append(design)
	var edge := minf(box.size.x,box.size.y)
	for i in cuts.size():
		var side := float(i) * 2. - 1. if cuts.size()==2 else 0.
		var width := edge * (.60 if side == 0 else .43)
		var at := box.get_center() + Vector2(.206,.172) * side * edge
		var angle := -.13 if side <= 0 else .09
		c.draw_set_transform(at, angle)
		var left := -width * .5
		var right := width * .5
		var dyes: Array = LOOM.COLOURS[LOOM.dye_of(cuts[i])]
		var gap := width / LOOM.COUNT
		for j in LOOM.COUNT:
			var start := Vector2(left + gap * (j + .53), right)
			for direction in [-1.,1.]:
				var a := Vector2(start.x, start.y * direction)
				var b := a + Vector2(cos(j * .78) * 1.1, direction * gap * (.6 + .22 * sin(j * .97)))
				c.draw_line(a,b,dyes[2],maxf(1.,gap*.57),true)
				c.draw_line(a,b,dyes[1],maxf(.6,gap*.2),true)
		CARD.cloth(c,Vector2.ZERO,width,cuts[i])
		var pin := Vector2(0.,left)
		c.draw_line(pin-Vector2(width*.22,0),pin+Vector2(width*.22,0),CARD.INK,1.5,true)
		for amount in [-.15, .15]:
			var hole := pin+Vector2(width*amount,0.)
			c.draw_circle(hole,2.1,CARD.INK,true,-1,true)
			c.draw_line(hole+Vector2(-2.,-2.),hole+Vector2(2.,2.),CARD.CREAM,1.4,true)
		c.draw_set_transform(Vector2.ZERO)
