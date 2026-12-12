class_name ParkourStationArbitrator
extends RefCounted

## Pure deterministic selection for offers gathered in one movement opportunity.


static func select_winner(offers: Array[ParkourStationOffer]) -> ParkourStationOffer:
	var best: ParkourStationOffer
	for offer in offers:
		if not _is_usable(offer):
			continue
		if best == null or _ranks_before(offer, best):
			best = offer
	return best


static func _is_usable(offer: ParkourStationOffer) -> bool:
	return offer != null and is_instance_valid(offer.source) and offer.source.is_inside_tree() \
		and offer.support != null and offer.support.is_available()


static func _ranks_before(candidate: ParkourStationOffer, current: ParkourStationOffer) -> bool:
	if candidate.priority != current.priority:
		return candidate.priority > current.priority
	if candidate.score > current.score:
		return candidate.score > current.score
	if candidate.score < current.score:
		return false
	return candidate.stable_key < current.stable_key
