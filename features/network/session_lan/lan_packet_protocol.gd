class_name LanPacketProtocol
extends RefCounted

## Versioned messages shared by the LAN runtime and its client cache.

const PROTOCOL_VERSION := 4
const TRANSFER_OFFER_TIMEOUT_SECONDS := 5.0
const MAX_PROFILE_NAME_LENGTH := 32

const PACKET_KIND_SNAPSHOT := &"snapshot"


static func wrap_snapshot(world_packet: Dictionary, session_id: String,
		region_id: StringName, region_epoch: int, host_mode: StringName,
		host_profile: Dictionary, guest_profile: Dictionary) -> Dictionary:
	var packet := world_packet.duplicate(true)
	packet["version"] = PROTOCOL_VERSION
	packet["kind"] = PACKET_KIND_SNAPSHOT
	packet["session_id"] = session_id
	packet["region_id"] = region_id
	packet["region_epoch"] = region_epoch
	packet["host_mode"] = host_mode
	packet["host_profile"] = host_profile.duplicate(true)
	packet["guest_profile"] = guest_profile.duplicate(true)
	return packet
