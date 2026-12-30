extends RefCounted
## Blossom's star seam. A line is four small indices, always written in this
## order. Never use a display name, node path or random roll to save heredity.
const SHAPE := 0
const HABIT := 1
const SCENT := 2
const MARKS := 3
const TRAITS := ["shape", "opening", "scent", "petal marks"]
const NAMES := ["Dawn cup", "Hum bell", "Creek bell", "Milk bell", "Wing daisy", "Snow cup"]
const MODELS := ["cup", "bell", "lantern", "moon", "star", "plume"]
const OPEN := ["first light", "a wing hum", "passing shade", "cool evenings", "a warm rim", "warm breath"]
const SMELLS := ["clover", "honey", "dusk", "vanilla", "berry", "sweet hay"]
const RIMS := ["coral tips", "honey stripes", "lilac tips", "milk white", "freckles", "mint stripes"]
const COLORS := [0,1,2,3,4,5]
const PATTERNS := [3,2,3,0,1,2]
const ROOTS := ["0000","1111","2222","3333","4444","5555"]
const PET_NAMES := {"0100":"Bumblecup", "1011":"First chime", "3233":"Pyjamas",
	"2022":"Last Light", "2024":"Freckles", "4144":"Wing song", "5055":"Snowdrop"}
const LIMIT := 1296

static func valid(code: Variant) -> bool:
	if typeof(code) != TYPE_STRING or code.length() != 4:
		return false
	for i in 4:
		if code.unicode_at(i) < 48 or code.unicode_at(i) > 53:
			return false
	return true

static func gene(code: String, slot: int) -> int:
	return code.unicode_at(slot) - 48

static func cross(mother: String, donor: String, locus: int) -> String:
	if not valid(mother) or not valid(donor) or locus < HABIT or locus > MARKS:
		return ""
	return mother.left(locus) + donor[locus] + mother.substr(locus + 1)

static func title(code: String) -> String:
	if PET_NAMES.has(code):
		return PET_NAMES[code]
	var body := gene(code,SHAPE)
	if code == ROOTS[body]:
		return NAMES[body]
	var first: String = ["Dew","Humming","Shadow","Velvet","Sunny","Hearth"][gene(code,HABIT)]
	if gene(code,HABIT) == body:
		if gene(code,SCENT) != body:
			first = ["Clover","Honey","Twilight","Vanilla","Berry","Hayloft"][gene(code,SCENT)]
		else:
			first = ["Coral","Gilt","Lilac","Pearl","Spotted","Mint"][gene(code,MARKS)]
	return "%s %s" % [first,["cup","bell","arch","spire","daisy","bowl"][body]]

static func detail(code: String, locus: int) -> String:
	return [NAMES,OPEN,SMELLS,RIMS][locus][gene(code,locus)]

static func looks(code: String, token: int, ripe: bool) -> Dictionary:
	var shape := gene(code,SHAPE)
	var marks := gene(code,MARKS)
	return {"species":MODELS[shape], "color":COLORS[marks], "pattern":PATTERNS[marks],
		"form":[0,0,1,0,1,2][shape], "seed":token, "fruit":ripe,
		"lean":sin(float(token) * 2.4) * 0.72}

## A colour or a freckle never gates food. A butterfly can inspect a
## berry-scented bell, but can only settle on the broad daisy.
static func notices(code: String, guest: String) -> bool:
	var scent := gene(code,SCENT)
	match guest:
		"bee": return scent in [0,1,5]
		"butterfly": return scent == 4
		"moth": return scent in [1,2,3]
	return false

static func reaches(code: String, guest: String) -> bool:
	var body := gene(code,SHAPE)
	match guest:
		"bee": return body in [0,5]
		"butterfly": return body == 4
		"moth": return body in [1,2,3]
	return false

static func feeds(code: String, guest: String) -> bool:
	return notices(code,guest) and reaches(code,guest)

static func opens(code: String, hour: float, hum: bool, sheltered: bool, warmed: bool) -> bool:
	match gene(code,HABIT):
		0: return hour >= 5.0 and hour < 15.0
		1: return hum
		2: return sheltered or hour < 7.5 or hour >= 16.0
		3: return hour >= 16.0 or hour < 7.0
		4: return hour >= 8.0 and hour < 18.5
		5: return warmed
	return false
