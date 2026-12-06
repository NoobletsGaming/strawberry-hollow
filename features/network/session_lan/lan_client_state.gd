class_name LanClientState
extends RefCounted

## Holds the latest world snapshot accepted for one authenticated session region.

var epoch := 0
var revision := -1
var needs_snapshot := true
var session_id := ""
var region_id: StringName = &""
var region_epoch := 0
var host_mode: StringName = &"private"
var host_profile: Dictionary = {}
var guest_profile: Dictionary = {}
var _state: Dictionary = {}


func snapshot() -> Dictionary:
	return _state.duplicate(true)


func begin_region(session: String, region: StringName, generation: int,
		new_host_mode: StringName = &"private", new_host_profile: Dictionary = {},
		new_guest_profile: Dictionary = {}) -> bool:
	if session.is_empty() or generation < 1:
		return false
	if not session_id.is_empty() and session_id != session:
		return false
	if session_id == session and generation < region_epoch:
		return false
	var region_changed := session_id != session or region_id != region or region_epoch != generation
	session_id = session
	region_id = region
	region_epoch = generation
	host_mode = new_host_mode
	host_profile = new_host_profile.duplicate(true)
	guest_profile = new_guest_profile.duplicate(true)
	if region_changed:
		epoch = 0
		revision = -1
		needs_snapshot = true
		_state.clear()
	return true


func apply(packet: Dictionary) -> bool:
	var packet_epoch: Variant = packet.get("epoch")
	var packet_revision: Variant = packet.get("revision")
	var data: Variant = packet.get("state")
	var packet_session := str(packet.get("session_id", ""))
	var packet_region := StringName(str(packet.get("region_id", &"")))
	var packet_region_epoch: Variant = packet.get("region_epoch", 0)
	if packet.get("version", 0) != LanPacketProtocol.PROTOCOL_VERSION \
			or not packet_epoch is int or packet_epoch < 1 \
			or not packet_revision is int or packet_revision < 0 \
			or packet.get("kind") != LanPacketProtocol.PACKET_KIND_SNAPSHOT \
			or packet_session.is_empty() or not packet_region_epoch is int \
			or packet_region_epoch < 1 or not data is Dictionary \
			or not data.get("player", {}) is Dictionary:
		return false
	if not session_id.is_empty() and packet_session != session_id:
		return false
	if region_epoch > 0 and (packet_region != region_id or packet_region_epoch != region_epoch):
		return false
	if packet_epoch < epoch or (packet_epoch == epoch and packet_revision < revision):
		return false
	if session_id.is_empty() and not begin_region(packet_session, packet_region,
			packet_region_epoch, StringName(str(packet.get("host_mode", &"private"))),
			packet.get("host_profile", {}), packet.get("guest_profile", {})):
		return false
	epoch = packet_epoch
	revision = packet_revision
	_state = data.duplicate(true)
	needs_snapshot = false
	return true
