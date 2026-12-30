extends RefCounted
## A single three-drop tune per adventure. The old fourteen-field Rainwater
## record stays intact. The player can choose a different tune on a new visit.
const H := preload("res://features/hollow/glen/habitat.gd")
const KEY := "frog_song"
const ACTION := "rain_answer"
const LIMIT := 1000000

static func melody(value: Variant) -> bool:
	if not value is String or value.length()!=3:
		return false
	for i in 3:
		if value[i] not in ["0","1","2"]:
			return false
	return true

static func _stamp_ok(value: Variant,earliest: int,latest: int) -> bool:
	return value is Dictionary and value.size()==2 and melody(value.get("tune")) \
		and H._whole(value.get("at"),earliest,latest)

## Rain has already proved its welcome, visit, bank, discovery and time.
## A crossing with an old mark remains valid while a new boat is afloat.
static func valid(d: Dictionary) -> bool:
	if not d.has(KEY):
		return true
	if not H._whole(d.get("minute"),0,H.FOREVER) or not d.get("rain") is Dictionary:
		return false
	var r: Dictionary = d.rain
	if not r.get("bank") is Array or r.bank.size()!=2 or not H._whole(r.bank[0],0,d.minute) \
			or not r.get("visits") is Array or r.visits.size()!=2 or not H._whole(r.visits[0],0,int(r.bank[0])):
		return false
	var note: Variant = d[KEY]
	if not note is Dictionary or note.size()!=3 or not H._whole(note.get("revision"),1,LIMIT) \
			or not _stamp_ok(note.get("first"),int(r.bank[0]),int(d.minute)) \
			or not _stamp_ok(note.get("last"),int(note.first.at),int(d.minute)):
		return false
	if note.revision==1:
		return note.first==note.last
	if note.revision==2:
		return note.first.tune!=note.last.tune
	return true

static func revision(d: Dictionary) -> int:
	return int(d[KEY].revision) if d.has(KEY) else 0

static func previous(d: Dictionary) -> String:
	return d[KEY].last.tune if d.has(KEY) else ""

static func earlier(d: Dictionary) -> bool:
	return d.has(KEY) and int(d[KEY].last.at/H.DAY)<int(d.minute/H.DAY)

## Called by the ordinary Garden command path after the free-hand check.
## A stale visit, an identical reply or a late repeat cannot replace a tune.
static func answer(d: Dictionary,side: int,arg: Variant) -> String:
	if side!=0 or not valid(d) or not arg is Array or arg.size()!=3 or not arg[0] is int \
			or arg[0]!=revision(d) or arg[0]>=LIMIT or not arg[1] is int or arg[1]!=int(d.minute/H.DAY) \
			or not melody(arg[2]) or arg[2]==previous(d):
		return ""
	if d.rain.cast>=0 or d.rain.bank[0]<0 or d.rain.visits[0]<0:
		return ""
	var latest := {"tune":arg[2],"at":int(d.minute)}
	var first: Dictionary = d[KEY].first.duplicate() if d.has(KEY) else latest.duplicate()
	d[KEY] = {"first":first,"last":latest,"revision":arg[0]+1}
	return "He knows our little song."
