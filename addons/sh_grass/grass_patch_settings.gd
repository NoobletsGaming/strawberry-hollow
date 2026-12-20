@tool
class_name GrassPatchSettings
extends Resource

## Density is measured in clumps per square metre, before surface rejection.
@export_range(0.0, 64.0, 0.1) var density := 24.0
@export var seed := 0
@export_range(0.1, 3.0, 0.01) var blade_scale := 1.0
@export var responds_to_player_presence := true
@export var responds_to_wind := true
## Time after contact during which the strongest bend is held.
@export_range(0.0, 10.0, 0.05, "or_greater", "suffix:s") var presence_hold_seconds := 1.0
## Time taken to ease back to the resting shape after the hold.
@export_range(0.0, 10.0, 0.05, "or_greater", "suffix:s") var presence_recovery_seconds := 2.0
## Mesh UV.y runs from 0 at the root to 1 at the tip; UV.x spans the blade.
@export var mesh: Mesh
## Replacement shaders can implement the instance uniforms documented in the README.
@export var material: Material
