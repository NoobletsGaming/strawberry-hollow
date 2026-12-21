extends RefCounted
## Shared visibility and input policy for LAN controls.

static func enabled(node: Node) -> bool:
	var policy := node.get_node_or_null("/root/DeveloperConsolePolicy")
	return policy != null and bool(policy.call("is_lan_enabled"))
