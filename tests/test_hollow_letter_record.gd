extends "res://tests/test_hollow_community.gd"
## Inherit the disposable home guard, actual meadow and clock, and the
## existing headless first-tea witness fixture. No actor or camera required.
const POSTCARD := preload("res://features/hollow/morning/bedside_postcard.gd")
const LETTER := preload("res://features/hollow/neighbours/reply_record.gd")


func _community() -> bool:
	var ok := await _letter()
	print("HOLLOW_LETTER_RECORD ", "PASS" if ok else "FAIL")
	return ok


func _open(first := false) -> bool:
	if not super(first):
		return false
	if not first:
		return true
	var trip := level.trip
	var old := trip.read()
	if not _check(not old.has("reply") and not old.has("journal") and not old.has("witnessed_gift")
			and trip.can_reply() and trip.can_reply("briar","sprig") and not trip.can_reply("briar","cups")
			and not trip.can_reply("briar","flower") and not trip.send_reply("bee","sun")
			and not trip.send_reply("snail","sprig") and not trip.send_reply("stranger","sun")
			and not trip.send_reply("briar","ink") and trip.reply().is_empty() and trip.read() == old,
			"Only the nest and simple drawings are known at dawn"):
		return false
	var ready := old.duplicate(true)
	ready["reply"] = trip._drawing("briar","sun")
	if not _check(trip._check(ready).is_empty() and ready.reply.source == "nest"
			and not ready.reply.has("pigment") and _schedule(ready.reply), "First-morning note"):
		return false
	# Force a rejected final journey write without corrupting any file. The
	# ordinary SaveScope will only write a registered participant.
	var slot := trip.scope()
	if not slot.unregister(trip,false):
		return false
	var rolled := not trip._store(ready) and trip._snapshot == old
	var restored := slot.register(trip)
	return _check(rolled and restored and trip.read() == old and trip.can_reply(), "No seal after rejection")


func _schedule(seal: Dictionary) -> bool:
	var start := int(seal.sent) - int(seal.sent)%POST.DAY
	for minute in [420,477,478,479,1439]:
		var trial := seal.duplicate(true)
		trial.sent = start+minute
		var at := start+478+(POST.DAY if minute >= 478 else 0)
		var before := LETTER.status(trial,at-1)
		var lifted := LETTER.status(trial,at)
		var arriving := LETTER.status(trial,at+97)
		var reached := LETTER.status(trial,at+98)
		if not LETTER.status(trial,trial.sent-1).is_empty() or before.picked_up or before.delivered \
				or before.pickup != at or before.arrival != at+98 or before.has("pigment") \
				or not lifted.picked_up or lifted.delivered or arriving.delivered or not reached.delivered:
			return false
	return true


func _lose_owner() -> bool:
	var trip := level.trip
	var prior := trip.read()
	var slot := trip.scope()
	var timer: SaveParticipant = clock.get("_participant")
	var revoke := func(participant: SaveParticipant, ok: bool) -> void:
		if participant == timer and ok:
			slot.authority = false
	clock.advance_minutes(0.25)
	timer.scope().written.connect(revoke)
	var safe := not trip.send_reply("bee","flower") and not slot.authority and trip.read().is_empty() \
		and not trip.can_reply() and trip.reply().is_empty() and not trip._busy
	timer.scope().written.disconnect(revoke)
	slot.authority = true
	return safe and trip.read() == prior and trip.can_reply("bee","flower")


func _shape(data: Dictionary) -> bool:
	for key in LETTER.FIELDS+LETTER.BLOOM:
		var missing := data.duplicate(true)
		missing.reply.erase(key)
		if RECORD.check(missing).is_empty():
			return false
	for pair in [["surprise",0],["owner",adventure],["home",who],["source","nest"],
			["recipient","other"],["motif","flower "],["motif","sun"],["sent",true],["sent",INF],
			["sent",data.reply.sent+0.1],["sent",kept.minute-1],["root",flower+1],
			["observed",data.reply.sent+1],["pigment",false],["pigment",3],["pigment",-1]]:
		var extra := data.duplicate(true)
		extra.reply[pair[0]] = pair[1]
		if RECORD.check(extra).is_empty():
			return false
	for key in ["witnessed_gift","journal"]:
		var absent := data.duplicate(true)
		absent.erase(key)
		if RECORD.check(absent).is_empty():
			return false
	var other := data.duplicate(true)
	other.reply.source.tick += 1
	var wrong: Dictionary = data.reply.duplicate(true)
	wrong.pigment = 2
	var detached := SimSave.encode(garden._world)
	var stale := data.duplicate(true)
	stale.reply = wrong
	var future := data.duplicate(true)
	future.reply.sent = floori(clock.world_minutes) + 1
	if not POSTCARD._matches(data,clock.world_minutes,detached) \
			or POSTCARD._matches(stale,clock.world_minutes,detached) \
			or POSTCARD._matches(future,clock.world_minutes,detached) \
			or detached != SimSave.encode(garden._world):
		return false
	return not RECORD.check(other).is_empty() and not LETTER.matches(garden._world,wrong) \
		and RECORD.check(JSON.parse_string(JSON.stringify(data))).is_empty()


func _interrupted_sleep(record: Dictionary) -> bool:
	var trip := level.trip
	var slot := trip.scope()
	var path := slot.path_of(trip)
	var timer: SaveParticipant = clock.get("_participant")
	var wake := (int(clock.day)+1)*POST.DAY+RECORD.DAWN
	var interrupt := func(participant: SaveParticipant, ok: bool) -> void:
		if participant == timer and ok and clock.world_minutes == wake:
			slot.authority = false
	timer.scope().written.connect(interrupt)
	var stopped := not trip.sleep_to_morning(true) and not slot.authority
	timer.scope().written.disconnect(interrupt)
	var envelope: Variant = SaveFile.parse(path)
	if not stopped or not envelope is Dictionary or envelope.data.stage != "sleep_pending" \
			or envelope.data.reply.sent != record.sent or not trip.reply().is_empty():
		return false
	await _close()
	if clock.load_saved() != SaveLoad.Result.SAVE or not _open():
		return false
	return clock.world_minutes == wake and level.trip.read().reply == record and level.trip.reply().pickup == wake+58 \
		and not level.trip.reply().picked_up and level.trip.sleep_to_morning() and clock.world_minutes == wake


func _letter() -> bool:
	if not _settle() or not _check(not level.trip.can_reply("bee","sun") and not level.trip.read().has("reply"),
			"Tea alone is not a witnessed handover") or not await _memory_fixture(before_pickup,pickup):
		return false
	var trip := level.trip
	if not _check(trip.can_reply("snail","cups") and trip.can_reply("bee","sun") and trip.can_reply("briar","cups")
			and not trip.can_reply("bee","flower") and garden.flower(0).pose == 5.0,
			"The bloom must be remembered, even when open"):
		return false
	note.flower_pose = 5
	note.observed_minute = floori(clock.world_minutes)
	if not _check(trip.remember(note) and trip.can_reply("bee","flower") and _lose_owner(),
			"Loss of authority while saving leaves the original drawing available"):
		return false
	var before := trip.read()
	if not _check(trip.send_reply("bee","flower") and not trip.send_reply("briar","sun") and not trip.can_reply(),
			"One explicit send only"):
		return false
	var after := trip.read()
	var record: Dictionary = after.reply.duplicate(true)
	var copy := trip.reply()
	copy.pigment = 2
	if not _check(_shape(after) and record.pigment == 1 and trip.reply().pigment == 1
			and record.root == flower and record.source == kept and not trip.reply().picked_up,
			"Only the correct Honey bloom and visitor can identify this note"):
		return false
	after.erase("reply")
	if not _check(after == before and _step(1),"Sealing changes no earlier page"):
		return false
	note.pollen = true
	note.observed_minute = floori(clock.world_minutes)
	if not trip.remember(note) or not await _reload() or level.trip.read().reply != record \
			or not level.trip.read().reply.sent is int or not level.trip.reply().pigment is int:
		return false
	if not _check(await _interrupted_sleep(record),"Finish a pending sleep once with the same letter"):
		return false
	# No post actors or observers. Walk through both boundaries on the
	# quiet morning between invitations, reopening during the journey.
	if not _check(_step(57) and not level.trip.reply().picked_up and _step(1)
			and level.trip.reply().picked_up and not level.trip.reply().delivered,
			"07:58 pickup") or not await _reload():
		return false
	if not _check(level.trip.reply().picked_up and _step(97) and not level.trip.reply().delivered
			and _step(1) and level.trip.reply().delivered, "09:36 arrival") or not await _reload(10):
		return false
	if not _check(level.trip.read().reply == record and level.trip.reply().delivered
			and level.trip.reply().pigment == 1 and level.trip.read().journal == note
			and level.trip.witnessed_gift() == kept and not level.trip.send_reply("bee","sprig"),
			"No duplicate for the same recipient on a later round or capped catch-up"):
		return false
	var late := level.trip.read()
	late.erase("reply")
	late.erase("witnessed_gift")
	var missed := LETTER.draw(late,garden._world,"bee","cups",floori(clock.world_minutes))
	if not _check(not missed.is_empty() and int(missed.source.get("visits",0))>=2 and not late.has("witnessed_gift")
			and LETTER.valid(late,missed) and LETTER.matches(garden._world,missed),
			"Later tea can be answered without a false first-gift memory"):
		return false
	missed.source.visits = 1
	if not _check(not LETTER.valid(late,missed) and not LETTER.matches(garden._world,missed),
			"A single missed exchange cannot stand for returning friends"):
		return false
	if not _check(level.trip.send_reply("snail","sprig") and level.trip.read().reply.kept==[record]
			and not level.trip.reply().picked_up and not level.trip.can_reply(),
			"The second friend gets a different round") or not await _reload():
		return false
	var second := level.trip.read()
	var invalid := second.duplicate(true)
	invalid.reply.kept.append(record)
	if not _check(not RECORD.check(invalid).is_empty(),"No duplicate past recipients"):
		return false
	invalid = second.duplicate(true)
	invalid.reply.sent = int(record.sent)+1
	if not _check(not RECORD.check(invalid).is_empty(),"No second letter in the same bag"):
		return false
	invalid = second.duplicate(true)
	invalid.reply.kept[0]["kept"] = [record]
	if not _check(not RECORD.check(invalid).is_empty(),"A stack cannot contain another stack"):
		return false
	if not _step(POST.DAY) or not await _reload() or not level.trip.reply().delivered \
			or not level.trip.send_reply("briar","sun") or not _step(POST.DAY) or not await _reload():
		return false
	var cards := level.trip.reply()
	return _check(cards.delivered and cards.kept.size()==2 and cards.kept[0].recipient=="bee"
			and cards.kept[0].pigment==1 and cards.kept[1].recipient=="snail" and cards.recipient=="briar"
			and not level.trip.can_reply("bee","sun") and not level.trip.can_reply("snail","sprig")
			and not level.trip.can_reply("briar","sun"),"Three different homes. No keeper is overwritten")
