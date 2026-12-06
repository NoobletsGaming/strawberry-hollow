extends Resource
class_name WaterProfile

## Shared appearance and lightweight behavior settings for a WaterBody3D.

@export_group("Underwater camera tint")
@export var underwater_color: Color = Color(0.06, 0.42, 0.48, 1.0)
@export_range(0.5, 40.0, 0.1, "or_greater") var visibility_distance: float = 10.0

@export_group("Surface")
@export var shallow_color: Color = Color(0.42, 0.94, 0.88, 1.0)
@export var deep_color: Color = Color(0.04, 0.52, 0.64, 1.0)
@export var foam_color: Color = Color(0.92, 1.0, 0.94, 1.0)
@export_range(0.0, 1.0, 0.01) var surface_opacity: float = 0.34
@export_range(0.0, 0.04, 0.001) var wave_height: float = 0.008
@export_range(0.0, 0.03, 0.001) var refraction_strength: float = 0.005
@export_range(0.05, 2.0, 0.01) var shoreline_width: float = 0.32

@export_group("Depth bands")
## Blends vertical depth shading and shallow refraction into the legacy surface.
@export_range(0.0, 1.0, 0.01) var depth_band_strength: float = 0.0
@export var mid_depth_color: Color = Color(0.19, 0.74, 0.74, 1.0)
## Centers of the shallow-to-mid and mid-to-deep transitions, in metres.
@export_range(0.05, 4.0, 0.01) var depth_band_near: float = 0.38
@export_range(0.10, 8.0, 0.01) var depth_band_far: float = 1.15

@export_group("Shoreline waves")
## Visual edge ripples only; these never change the queried water surface.
@export_range(0.0, 1.0, 0.01) var shore_wave_strength: float = 0.0
## Wave phase density in radians per metre.
@export_range(1.0, 16.0, 0.1) var shore_wave_scale: float = 7.0
## Shoreward wave travel speed in metres per second.
@export_range(0.0, 1.5, 0.01) var shore_wave_speed: float = 0.24

@export_group("Vertex waves")
## Maximum visible displacement in metres. The physical waterline stays fixed.
@export_range(0.0, 0.08, 0.001) var vertex_wave_amplitude: float = 0.0

@export_group("Sun sparkles")
@export_range(0.0, 1.0, 0.01) var sun_sparkle_strength: float = 0.0

@export_group("Obstacle foam")
## Adds a brighter contact rim with broken edges.
@export_range(0.0, 1.0, 0.01) var foam_detail_strength: float = 0.0
@export_range(0.0, 2.0, 0.01) var obstacle_foam_strength: float = 0.0
## Dimensionless attenuation along the authored downstream wake length.
@export_range(0.0, 3.0, 0.01) var obstacle_foam_decay: float = 1.15

@export_group("Warm caustics")
@export var caustic_color: Color = Color(1.0, 0.78, 0.39, 1.0)
@export_range(0.0, 2.0, 0.01) var caustic_strength: float = 0.62
## Spectral color on the edges of the warm caustic veins.
@export_range(0.0, 1.0, 0.01) var caustic_fringe_strength: float = 0.0
@export_range(0.1, 8.0, 0.05) var caustic_scale: float = 1.8
@export_range(0.0, 2.0, 0.01) var caustic_speed: float = 0.22
@export_range(0.05, 1.0, 0.01) var caustic_shore_fade: float = 0.7

@export_group("Small water effects")
@export var ripple_color: Color = Color(0.77, 1.0, 0.94, 0.74)
@export var bubble_color: Color = Color(0.76, 1.0, 0.99, 0.88)
@export_range(0.2, 4.0, 0.05) var bubble_rise_speed: float = 1.25
