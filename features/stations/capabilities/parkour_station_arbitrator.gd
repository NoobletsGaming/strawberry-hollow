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
	return offer != null and offer.contact != null \
		and is_instance_valid(offer.source) and not offer.source.is_queued_for_deletion() \
		and offer.source.enabled and offer.source.is_available() \
		and is_instance_valid(offer.support) and not offer.support.is_queued_for_deletion() \
		and offer.support.is_available() and is_finite(offer.score) and offer.target.is_finite()


static func _ranks_before(candidate: ParkourStationOffer, current: ParkourStationOffer) -> bool:
	if candidate.priority != current.priority:
		return candidate.priority > current.priority
	if candidate.score > current.score:
		return candidate.score > current.score
	if candidate.score < current.score:
		return false
	return candidate.stable_key < current.stable_key
