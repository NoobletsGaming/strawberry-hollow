@tool
class_name RooftopSkyPalette
extends Resource

## One time-of-day look for the Rooftop sky. RooftopSkyCycle holds this palette
## from `hour` for `hold_hours`, then blends toward the next palette.

@export var label := "Golden hour"
@export_range(0.0, 24.0, 0.05, "suffix:h") var hour := 17.5
@export_range(0.0, 12.0, 0.05, "suffix:h") var hold_hours := 1.0

@export_group("Sun position")
## Compass heading of the sun in degrees; 0 looks down -Z, positive turns toward +X.
@export_range(-180.0, 180.0, 0.5, "suffix:°") var sun_heading := -55.0
@export_range(-90.0, 90.0, 0.5, "suffix:°") var sun_elevation := 21.0

@export_group("Sky")
@export var zenith := Color("6aaeb6")
@export var mid := Color("9fcac4")
@export var horizon := Color("fab596")
@export var ground_haze := Color("c9a6b5")
@export var sun_glow := Color("ffc25c")
@export_range(0.0, 1.0, 0.01) var horizon_glow := 0.48
@export_range(0.0, 1.0, 0.01) var star_visibility := 0.0

@export_group("Clouds")
@export var cloud_lit := Color("ffeeb8")
@export var cloud_shadow := Color("a38ab0")
@export var cloud_rim := Color("fab38f")
@export var wisp := Color("ffdcbc")

@export_group("Scene light")
## Key light color. At night the key light follows the moon instead of the sun.
@export var light_color := Color("ffdfb2")
@export_range(0.0, 3.0, 0.01) var light_energy := 1.12
@export var ambient_color := Color("e9ddf2")
@export_range(0.0, 2.0, 0.01) var ambient_energy := 0.56
@export_range(0.0, 1.0, 0.01) var fill_energy := 0.28
@export var fog_color := Color("efc4ae")
