class_name FootprintSurface
extends Node
## Put a surface on anything that takes footprints. The level's
## `FootprintService` sends it the steps of every `FootprintMaker` that lands
## on it; a body without a surface takes none. Subclasses decide what a step
## leaves: `TerrainFootprintSurface` (painted Terrain3D: dirt, grass, moss),
## `MaterialFootprintSurface` (bodies whose material includes
## `footprint_stamps.gdshaderinc`) and `OverlayFootprintSurface` (any mesh).


## Whether a foot on the body with `support_rid` lands on this surface.
func takes(_support_rid: RID) -> bool:
	return false


## A foot of `maker` lands here.
func step(_maker: FootprintMaker, _side: StringName, _position: Vector3, _normal: Vector3,
		_forward: Vector3) -> void:
	pass


## A loaded foot stands still here. Return true to keep a press under it until
## `release()`; the default keeps none.
func hold(_maker: FootprintMaker, _side: StringName, _position: Vector3, _forward: Vector3) -> bool:
	return false


func release(_maker: FootprintMaker, _side: StringName) -> void:
	pass


## Remove every print at once (a respawn).
func clear() -> void:
	pass
