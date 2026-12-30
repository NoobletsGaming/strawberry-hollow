extends RefCounted
## Two ways across the same stream. A packet is a renewable line of seed.
## The bridge made from bark is the only crossing that spends a material.
const H := preload("res://features/hollow/glen/habitat.gd")
const NAMES := ["reach_stream","look_again","meet_cress","lift_board","rack_board","build_crossing","lash_together","grow_crossing","reach_east","river_chat"]

static func fresh() -> Dictionary:
	return {"arrived":-1,"dew":-1,"tracks":-1,"met":-1,"board":-1,"rack":-1,"timber":-1,"source":"","together":false,
		"living":-1,"line":"","east":-1,"chat":-1,"topic":""}

## Shortcuts and years away never skip a chapter of the verge. A day
## only counts when the travelling player is here to see the change.
static func verge(d: Dictionary) -> int:
	return int(d.river.dew >= 0) + int(d.river.tracks >= 0)

static func new_view(d: Dictionary) -> bool:
	var r: Dictionary = d.river
	return r.arrived >= 0 and r.tracks < 0 and int(d.minute/H.DAY) > int(maxi(r.arrived,r.dew)/H.DAY)

static func board_held(d: Dictionary) -> bool:
	var r: Dictionary = d.river
	return r.board >= 0 and r.rack < 0 and r.timber < 0

static func can_cross(d: Dictionary) -> bool:
	return d.river.timber >= 0 or d.river.living >= 0

static func valid(d: Dictionary) -> bool:
	if not d.has("river"):
		return true
	var r: Variant = d.river
	if not r is Dictionary or not r.get("together") is bool or not r.get("line") is String or r.get("source") not in ["","drift","bark"] \
			or r.get("topic") not in ["","whistle","umbrella","lost"]:
		return false
	for key: String in ["arrived","dew","tracks","met","board","rack","timber","living","east","chat"]:
		if not H._whole(r.get(key),-1,d.minute):
			return false
	if r.together and (r.timber < 0 or r.met < 0 or r.met > r.timber):
		return false
	if r.dew >= 0 and (r.arrived < 0 or int(r.dew/H.DAY) <= int(r.arrived/H.DAY)):
		return false
	if r.tracks >= 0 and (r.dew < 0 or int(r.tracks/H.DAY) <= int(r.dew/H.DAY)):
		return false
	if r.arrived < 0:
		# The JSON reader yields floats. Compare scalar dates before
		# normalization, since whole dictionaries also compare their types.
		for key: String in ["met","board","rack","timber","living","east","chat"]:
			if r[key] != -1:
				return false
		return r.source == "" and r.line == "" and r.topic == ""
	if not d.seen or d.restoration < 2:
		return false
	for key: String in ["met","board","rack","timber","living","east","chat"]:
		if r[key] >= 0 and r[key] < r.arrived:
			return false
	if r.rack >= 0 and (r.board < 0 or r.rack < r.board):
		return false
	if r.timber < 0:
		if r.source != "":
			return false
	elif r.source == "drift":
		if r.board < 0 or r.board > r.timber or r.rack > r.timber:
			return false
	elif r.source == "bark":
		if r.board >= 0 or not d.has("house") or d.house.cut[1] < 0:
			return false
	else:
		return false
	if r.living >= 0:
		if r.met < 0 or r.met > r.living or not d.lines.has(r.line):
			return false
	elif r.line != "":
		return false
	if r.east >= 0 and not ((r.timber >= 0 and r.timber <= r.east) or (r.living >= 0 and r.living <= r.east)):
		return false
	if r.chat >= 0:
		return r.met >= 0 and r.met <= r.chat and r.topic != ""
	return r.topic == ""

static func apply(d: Dictionary, verb: String, value: Variant) -> String:
	if not d.seen or d.restoration < 2:
		return ""
	var r: Dictionary = d.river
	var now: int = d.minute
	if verb == "reach_stream" and r.arrived < 0:
		r.arrived = now
		return "There’s a stream up here. I can hear it laughing."
	if r.arrived < 0:
		return ""
	match verb:
		"look_again":
			if new_view(d):
				if r.dew < 0:
					r.dew = now
					return "There’s dew on the new clover. I remember the bare earth here."
				r.tracks = now
				return "Little paired prints. Who’s been coming down for a drink?"
		"meet_cress":
			if r.met < 0:
				r.met = now
				return "Cress knows how to grow a bridge."
		"lift_board":
			if r.board < 0 and r.timber < 0 and not d.house.carry:
				r.board = now
				return "A piece of the old bridge. I’ll take it to the gap."
		"rack_board":
			if board_held(d):
				r.rack = now
				return "My board is safe by the crossing."
		"build_crossing","lash_together":
			if r.timber >= 0 or (verb == "lash_together" and r.met < 0):
				return ""
			if value == "bark" and r.board < 0 and d.house.stock[1] > 0:
				d.house.stock[1] -= 1
			elif value != "drift" or r.board < 0:
				return ""
			r.source = value
			r.timber = now
			r.together = verb == "lash_together"
			if r.together:
				return "We pulled together. That ought to hold."
			return "It gives a little creak. I think it remembers being a tree."
		"grow_crossing":
			if r.living < 0 and r.met >= 0 and value is String and d.lines.has(value):
				r.living = now
				r.line = value
				return "My seeds have their toes in both banks."
		"reach_east":
			if r.east < 0 and can_cross(d):
				r.east = now
				return "Oh, the water sounds different over here."
		"river_chat":
			if r.met >= 0 and value in ["whistle","umbrella","lost"] and value != r.topic:
				r.chat = now
				r.topic = value
				return {"whistle":"Cress showed me how to whistle with a blade of grass.",
					"umbrella":"An umbrella just big enough for two.",
					"lost":"Cress saved the day with a very small spoon."}[value]
	return ""
