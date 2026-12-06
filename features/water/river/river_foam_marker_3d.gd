extends Marker3D

## Authored waterline footprint for a fixed obstacle.
@export_range(0.05, 4.0, 0.01) var radius: float = 0.5
@export_range(0.0, 8.0, 0.05) var wake_length: float = 2.2
@export_range(0.0, 1.0, 0.01) var strength: float = 1.0
