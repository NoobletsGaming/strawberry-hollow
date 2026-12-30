extends RefCounted
## Short conversations run on the safe stretches of path. There is no point
## at which Chibi has to stand still, wait for a reply or be good at jumping.
var _next := 0
var _rest := 0.0
var _oops := false
var _watched := false

func speak(route: Node, delta: float) -> void:
	var path = route.traversal
	var voice = route.story.talk
	var d: float = path.distance_along
	_rest = maxf(0.0,_rest-delta)
	if route.since < 0.34 or _rest > 0.0 or voice.visible:
		return
	if _next == 0:
		_line(route,"Pip","When we get to the top, you can just fly...",2.54)
		return
	if not path.grounded or path.stations.has_active_station():
		return
	if _next == 1:
		if path.local_feet.y > 2.1 or d >= 7.10:
			_line(route,"Pip","Oh! You climb faster than I fly.",2.56)
		else:
			_line(route,"Pip","Oh. Sorry. I forgot about the wings.",2.65)
		return
	if d < 7.1 and not path.has_climbed:
		if not _oops and route.since > 13.0:
			_oops = true
			voice.say("Pip","Try that low bit with the moss on it.",3.04,true)
		return
	if d < 15.6 and path.local_feet.y < 1.65 or path.misses > 0 and path.local_feet.y < 1.45:
		return
	# Leave the little trill that sets the vine loose clear.
	if d > 14.0 and not path.vine_free:
		return
	if _next == 2:
		_line(route,"Chibi","Do you do that every morning? The drops?",2.79)
	elif _next == 3:
		_line(route,"Pip","Only when it doesn't rain. Then I sleep in.",3.09)
	elif d >= 26.55 and not _watched:
		_watched = true
		if path.has_swung:
			voice.say("Pip","You looked like you were flying!",2.47,true,&"excited")
		else:
			voice.say("Pip","How did you get over there?",2.30,true)
	elif d >= 15.48 and _next == 4:
		_line(route,"Pip","Do all humans shed their skins?",2.48)
	elif _next == 5:
		_line(route,"Chibi","We what?",1.66)
	elif _next == 6:
		_line(route,"Pip","I've seen them! Hanging up in rows.",2.66)
	elif _next == 7:
		_line(route,"Chibi","That's our washing. I shed my socks a lot.",3.24)

func _line(route: Node, name: String, text: String, seconds: float) -> void:
	var reaction:=&"warm"
	match _next:
		0,4: reaction=&"surprised"
		1: reaction=&"thoughtful"
		3,6: reaction=&"amused"
	route.story.talk.say(name,text,seconds,true,reaction)
	if name == "Pip":
		route.voice.play(&"question" if text.ends_with("?") else &"answer",0.97 + _next*0.014,-23.0)
	_next += 1
	_rest = seconds + 0.34
