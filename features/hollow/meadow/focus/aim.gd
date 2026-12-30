extends RefCounted
## Choose one visible flower from screen-space samples. The wider exit cone
## and score margin keep neighbouring petals from flickering under the lens.

const RANGE := 2.20
const ENTER := 0.38
const LEAVE := 0.48
const STICK := 0.075

## Each sample has an integer `id`, a normalized screen `offset` from the
## centre and a `distance` from Chibi's feet. Hidden samples are omitted.
static func choose(samples: Array, current: int = -1) -> int:
	var winner := -1
	var best := INF
	for sample in samples:
		if not sample is Dictionary:
			continue
		var id := int(sample.get("id", -1))
		var offset: Vector2 = sample.get("offset", Vector2.INF)
		var distance := float(sample.get("distance", INF))
		if id < 0 or not offset.is_finite() or not is_finite(distance) or distance < 0 or distance > RANGE:
			continue
		# A third-person lens points above the ground. Give the vertical axis
		# room so a small shoot can be selected without looking at Chibi's feet.
		var error := Vector2(offset.x, offset.y * 0.65).length()
		if error > (LEAVE if id == current else ENTER):
			continue
		var score := error + 0.10 * distance / RANGE - (STICK if id == current else 0.0)
		if score < best or (is_equal_approx(score, best) and (winner < 0 or id < winner)):
			best = score
			winner = id
	return winner
