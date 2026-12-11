class_name ParkourContactSnapshot
extends RefCounted

## Read-only-by-convention contact and transfer data for runner presentation.
## ParkourController may retain a catch snapshot while the pose settles.

const SHIMMY_CATCH_PROGRESS := 0.78

var active: bool = false
var phase: StringName = &"none"
## 0 is left, 1 is right, and -1 means no single planted side.
var support_side: int = -1
## 0 left hand, 1 right hand, 2 left foot, 3 right foot, -1 none.
var lead_limb: int = -1
var catch_hand_count: int = 0 # 0 none, 1 lead hand, 2 both hands
var source_support: Node3D
var source_local_anchor: Vector3 = Vector3.ZERO
var source_world_anchor: Vector3 = Vector3.ZERO
var destination_support: Node3D
var destination_local_anchor: Vector3 = Vector3.ZERO
var destination_world_anchor: Vector3 = Vector3.ZERO
var progress: float = 0.0
var preload_progress: float = 0.0
var committed: bool = false
var direction_world: Vector3 = Vector3.ZERO
