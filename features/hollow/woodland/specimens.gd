extends Resource
## One independent, deterministic set of forms. Keep only immutable GPU
## surfaces here. Transforms, pigments, LOD choice, collisions and wind
## remain local to the active scene. The original sculptors can rebuild
## any missing set, including when running an isolated botany study.
@export var forms: Array = []
@export var specimen: String = ""
