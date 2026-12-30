extends RefCounted
## Read only what this particular adventure has made. The family follows the
## same spring and summer even after long absences or a change of device.
const B := preload("res://features/hollow/glen/seed_book.gd")
const YEAR := preload("res://features/hollow/immersion/year.gd")
const WOVEN := preload("res://features/hollow/workshop/woven.gd")
var cloth := -1
var flower := ""
var flower_day := -1
var settled := false
var maturity := -1.
var independent := false


func read(day: Node, year: YEAR) -> void:
	var thriving := false
	if is_instance_valid(day.garden) and day.garden.sim:
		var plot = day.garden.sim
		thriving = plot.state().get("resident",false)
		for site in plot.SITES.size():
			if plot.flower(site).get("stage",0) >= 2:
				thriving = true
				break
	var slips: Array = []
	if is_instance_valid(day.glen):
		thriving = thriving or int(day.glen.record.state.get("restoration",0)) >= 2
		slips = day.glen.keepsakes()
	var work = day.opening.trip.read().get("weaving",{})
	today(year,thriving,work if work is Dictionary else {},slips)


func today(year: YEAR, thriving: bool, weaving: Dictionary, kept: Array) -> void:
	# The rack is outdoors. If the first piece went home, a loose thread
	# from that one will do. Neither place ever loses its cloth.
	cloth = -1
	for slot in ["rack","stool"]:
		var code = weaving.get(slot)
		if typeof(code) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(code)) \
				and code >= 0 and code < WOVEN.CODE_COUNT and code == int(code):
			cloth = int(code)
			break
	flower = ""
	flower_day = -1
	for page in kept:
		if not page is Dictionary or page.get("id") != "glen_kept_flower":
			continue
		var found = page.get("day")
		if typeof(found) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(found)) \
				and found>=0 and found<year.absolute and found==int(found) and B.valid(page.get("code")):
			flower = page.code
			flower_day = int(found)
		break
	settled = thriving or not flower.is_empty()
	maturity = -1.
	independent = false
	if not settled:
		return
	# The last strand is carried in spring. The young bird returns on its
	# own on a few mornings towards the end of summer.
	var age := year.day - (YEAR.TERM - 2) if year.index==0 else year.day+2
	if year.index>1 or age<0:
		return
	independent = age>=17
	if independent and posmod(year.absolute,3)==1:
		return
	maturity = clampf(age / 14.,0.,1.)


func visiting(hour: float) -> bool:
	if maturity<0. or not is_finite(hour) or hour<0. or hour>=24.:
		return false
	return not independent or (hour>=6.28 and hour<9.44) or (hour>=16.53 and hour<18.31)
