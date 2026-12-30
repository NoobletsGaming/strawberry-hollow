extends RefCounted
## Small local distance field for the stones. No viewport, depth pass or
## screen read. Three watermarks and one ambient footprint occupy one texel.
const ARCH := preload("res://features/hollow/glen/rain/root_arch.gd")
const RES := Vector2i(220,376)
const ORIGIN := Vector2(-2.15,-7.4)
const STEP := Vector2(4.30,7.40)/Vector2(RES)
const HALF := Vector2(.5,.5)
const FILL := Vector3(.13,.205,.28)

static func field(stones: Array[Dictionary], rill: Node3D = null) -> Image:
	var image := Image.create(RES.x,RES.y,false,Image.FORMAT_RGBA8)
	image.fill(Color(0,0,0,0))
	for entry: Dictionary in stones:
		_stamp(image,entry.at,entry["size"],entry.yaw,entry.channel)
	if is_instance_valid(rill) and rill.has_method("surface_height"):
		for side: int in [-1, 1]:
			for t: float in [.043,.094,.147,.205,.268]:
				_shade_root(image,rill,side,t)
				_shade_root(image,rill,side,1.0-t)
	return image

## Contact attenuation follows the actual foot of the two arches. Only
## the alpha channel is shared with the ambient stone shadow. The three
## water channels must still describe stone intersections alone.
static func _shade_root(image: Image, rill: Node3D, side: int, u: float) -> void:
	var at := ARCH.root_point(side, u)
	var xz := Vector2(at.x, at.z)
	var radius := ARCH.root_radius(u)
	var sep := at.y - float(rill.surface_height(xz))
	var lift := maxf(.0,sep-radius)
	var strength := .86*(1.0-smoothstep(-.02,.59,lift))
	if strength < .01 or sep < -radius:
		return
	var shadow := 1.55*radius + .042 + lift*.24
	var base := (xz-ORIGIN)/STEP-HALF
	var extent := Vector2.ONE*shadow/STEP
	var lo := Vector2i((base-extent).floor().max(Vector2.ZERO))
	var hi := Vector2i((base+extent).ceil().min(Vector2(RES)))
	var reach := 1.0/(shadow*shadow)
	for j in range(lo.y,hi.y):
		var dz := (j-base.y)*STEP.y
		var dx := (lo.x-base.x)*STEP.x
		for i in range(lo.x,hi.x):
			var q := (dx*dx+dz*dz)*reach
			dx += STEP.x
			if q>=1.0:
				continue
			var amount := strength*(1.0-smoothstep(.038,1.0,q))
			var old := image.get_pixel(i,j)
			if old.a<amount:
				old.a = amount
				image.set_pixel(i,j,old)

static func _stamp(image: Image, centre: Vector3, size: Vector3, yaw: float, channel: float) -> void:
	var base := (Vector2(centre.x,centre.z)-ORIGIN)/STEP-HALF
	var reach := Vector2.ONE*(size.x*1.59+.019)/STEP
	var lo := Vector2i((base-reach).floor().max(Vector2.ZERO))
	var hi := Vector2i((base+reach).ceil().min(Vector2(RES)))
	var height := FILL if channel<0 else Vector3.ONE*channel
	var dy := (height-Vector3.ONE*centre.y)/size.y
	var square := (Vector3.ONE-dy*dy).max(Vector3.ZERO)
	var width := Vector3(sqrt(square.x),sqrt(square.y),sqrt(square.z))
	var step_x := Vector2(STEP.x,0).rotated(yaw)/Vector2(size.x,size.z)
	var step_y := Vector2(0,STEP.y).rotated(yaw)/Vector2(size.x,size.z)
	for j in range(lo.y,hi.y):
		var d := step_y*(float(j)-base.y)+step_x*(float(lo.x)-base.x)
		for i in range(lo.x,hi.x):
			var q := d.length()
			d += step_x
			if q>1.56:
				continue
			var wet := (width+Vector3.ONE*(.47-q)).clamp(Vector3.ZERO,Vector3.ONE)
			var old := image.get_pixel(i,j)
			var foot := 1.0-smoothstep(.47,1.56,q)
			image.set_pixel(i,j,Color(maxf(old.r,wet.x),maxf(old.g,wet.y),
				maxf(old.b,wet.z),maxf(old.a,foot)))
