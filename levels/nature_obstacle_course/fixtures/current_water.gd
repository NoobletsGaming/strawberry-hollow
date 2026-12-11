extends "res://features/water/scripts/water_body_3d.gd"

## Course-only current over the shared WaterBody3D depth and surface queries.

@export var current_velocity := Vector3(0.0, 0.0, -1.1)
@export_range(0.0, 3.0, 0.05) var current_edge_fade := 0.75


func get_current_at(point: Vector3) -> Vector3:
	if not contains_horizontal(point):
		return Vector3.ZERO
	if current_edge_fade <= 0.001:
		return current_velocity
	var local_point := to_local(point)
	var local_xz := Vector2(local_point.x, local_point.z)
	var edge_distance := INF
	if outline.size() >= 3:
		for index in outline.size():
			var nearest := Geometry2D.get_closest_point_to_segment(
				local_xz, outline[index], outline[(index + 1) % outline.size()]
			)
			edge_distance = minf(edge_distance, nearest.distance_to(local_xz))
	var weight := smoothstep(0.0, current_edge_fade, edge_distance)
	return current_velocity * weight
