extends RefCounted
## LAN scenarios opt into the same session permission as the developer UI.

static func enable(tree: SceneTree) -> bool:
	var policy := tree.root.get_node_or_null("DeveloperConsolePolicy")
	if policy == null:
		return false
	for _press in 3:
		policy.call("record_title_berry_press")
	return bool(policy.call("set_lan_enabled", true))
