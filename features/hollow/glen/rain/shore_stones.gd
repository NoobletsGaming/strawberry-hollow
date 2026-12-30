extends Node3D
## Rounded river stones and the low moss growing into them share one surface.
## Coordinates follow the bank in runnels.gd, including the asymmetric inlets.
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
const SHADE := preload("res://features/hollow/glen/rain/occlusion.gd")
const PAINT := preload("res://features/hollow/glen/rain/shore_stones.gdshader")
const COLOURS := ["a3846b", "92796b", "92867d", "877369", "827e70", "b8a48a"]
const MAX_FACES := 26000

var _mat: ShaderMaterial
var _vertices := 0
var triangles := 0
var sites: Array[Dictionary] = []
var _state := Vector2(-1,-1)
var _shade := -1
var footprint: ImageTexture
var _surface := SurfaceTool.new()

func _face(a: int,b: int,c: int) -> void:
	_surface.add_index(a)
	_surface.add_index(b)
	_surface.add_index(c)
	triangles += 1

func _point(at: Vector3, dye: Color, channel: float, cap: float) -> int:
	_surface.set_color(dye)
	_surface.set_uv(Vector2(channel,cap))
	_surface.add_vertex(at)
	_vertices += 1
	return _vertices-1

## A few little stars growing upright through the nap. Each narrow
## paired blade has one low fold and a lighter rounded shoulder.
func _star(at: Vector3, normal: Vector3, tint: Color, angle: float, scale_by: float, channel: float) -> void:
	var axis := normal.slerp(Vector3.UP,0.39).normalized()
	var side := axis.cross(Vector3.FORWARD).normalized()
	var centre := at - normal*(scale_by*0.21)
	for j in 5:
		var a := angle+float(j)*2.40
		var dir := side.rotated(axis,a)
		var across := axis.cross(dir)
		var size := scale_by*(.97+.25*sin(7.3*a))
		var wide := across*size*.132
		var base := centre+dir*size*.071
		var mid := centre+(dir*.25+axis*.62)*size
		var end := centre+(dir*(.48+.15*cos(2.*a))+axis*.88)*size
		var tip := tint.lerp(Color(.62,.59,.11),.31+.27*cos(a+angle))
		var k := _point(base-wide*.34, tint*.64,channel,2.0)
		_point(base+wide*.34, tint*.64,channel,2.0)
		_point(mid-wide, tint,channel,2.0)
		_point(mid+wide, tint*1.21,channel,2.0)
		_point(end-wide*.51, tip,channel,2.0)
		_point(end+wide*.51, tip*1.035,channel,2.0)
		_point(end+size*.085*(dir+axis), tip,channel,2.0)
		_face(k,k+1,k+2)
		_face(k+1,k+3,k+2)
		_face(k+2,k+3,k+4)
		_face(k+3,k+5,k+4)
		_face(k+4,k+5,k+6)

## The cap follows the stone and rolls back into it. The last loops sample the
## rounded, broken margin more closely than the broad centre of the cushion.
func _skin(c: Vector3, extents: Vector3, yaw: float, seed: float, tint: Color, channel: float, cap: bool) -> void:
	var large := extents.x>.085
	var segments := (20 if large else 14) if cap else (18 if large else 12)
	var profile: Array = [0.0,.19,.39,.59,.78,.91,.975,1.035] if large else [0.0,.31,.58,.79,.94,1.035]
	var rows: int = profile.size()-1 if cap else (8 if large else 6)
	var rot := Basis(Vector3.UP,yaw)
	var rgb := tint.srgb_to_linear()
	var rise := extents.y
	var lean := Vector3(.09*cos(seed*3.4),0,.07*sin(2.6*seed))
	var last := -1
	var buds := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in rows+1:
		var f := float(profile[i]) if cap else float(i)/rows
		var start := _vertices
		# Close the upper and lower poles with true fans. Reinvest the
		# former pinhead rings in the buds at real silhouette edges.
		var pole := i == 0 or (not cap and i == rows)
		for j in (1 if pole else segments):
			var a := TAU*float(j)/segments
			var theta := lerpf(.004,PI-.014,f)
			if cap:
				var notch := pow(maxf(0.0,cos(a-.83*seed-.6)),16.0)
				var edge := .89+.17*sin(2*a+.71*seed)+.13*cos(3*a-.63*seed)+.071*sin(5*a+seed)-.20*notch
				theta = .004+f*clampf(edge,.48,1.22)
			if pole:
				theta = 0.0 if i == 0 else PI
			var v := cos(theta)
			var span := sin(theta)
			# Broad worn shoulders and an uneven crest, with the underside buried.
			var planar := Vector3(cos(a),0,sin(a))
			var bend := .067*sin(3*a+seed+theta*.72)+.046*cos(2*a-seed+.74*v)+.023*sin(5*a+seed)
			var shape := planar*span*(1.0+bend)
			shape.y = v*(1.0+.095*span*span)+.11*span*cos(a+seed)+.034*span*span*cos(2*a-.8*seed)
			shape += lean*v
			var local := shape*extents
			if not cap and channel < 0.0 and v<0.0:
				# Bury the underside, even at the outside of the steep little shelf.
				local.y += v*.31*extents.y
			var n := ((planar*span+Vector3.UP*(v-.052*span*cos(a+seed)))/extents).normalized()
			if cap:
				var p := Vector2(planar.x,planar.z)*span
				var cushion := .19+.038*sin(3.8*p.x+seed)*cos(4.3*p.y-seed)+.025*sin(5.1*p.y+.7*seed)
				cushion += .025*sin(PI*clampf(f,0.0,1.0))
				cushion += span*(.041*sin(7.0*a+seed+3.0*f)+.032*cos(5.0*a-9.0*f))
				var drop := smoothstep(.78,1.035,f)
				local += n*lerpf(cushion*rise,-.045*rise,drop)
			var light := (.86+.17*v+.065*span*cos(3*a+seed)) if not cap else lerpf(1.08,.55,smoothstep(.71,1.035,f))
			var col := Color(rgb.r*light,rgb.g*light,rgb.b*light)
			_point(c+rot*local,col,channel,1.0 if cap else 0.0)
			if cap and large and i in [2,3,4] and j%4==i%4 and cos(2.19*j+1.37*seed+3.17*i)>.22:
				var spot := rot*local
				if Vector2(spot.x,spot.z).length() < extents.x*.92:
					buds.append(c+spot)
					normals.append(rot*n)
		if last >= 0:
			for k in segments:
				var l := (k+1)%segments
				if i != 1:
					_face(last+k,start+k if not pole else start,last+l)
				if not pole:
					_face(last if i==1 else last+l,start+k,start+l)
		last = start
	for i in buds.size():
		_star(buds[i],normals[i],rgb,seed+3.7*i,clampf(rise*.16,.012,.023),channel)

func _cluster(rill: Node3D, centre: Vector2, shore: Vector2, scale_by: float, index: int,
		water: float, channel := -1.0) -> void:
	var ground: float = rill.surface_height(centre)
	var t := float(index)*2.39996
	var across := Vector2(-shore.y,shore.x)
	for j in (3 if index%3==0 else 2):
		var radius := scale_by*float([1.0,.53,.34][j])
		var offset := float([0.0,1.18,-1.17][j])*scale_by
		var xz := centre+across*offset-shore*(float([.0,.36,.16][j])*scale_by)
		if channel>=0.0:
			xz += shore*scale_by*.20*float(j)
		var bottom: float = rill.surface_height(xz)
		var y := minf(bottom-.004,water+.017)-radius*(.08+.082*sin(t+j))
		if channel<0.0:
			y = minf(bottom-.009,water+.010-.26*radius)
		if bottom<.07 or ground<.08 or radius<.019:
			continue
		var at := Vector3(xz.x,y,xz.y)
		var extents := Vector3(radius*(1.05+.109*cos(t+float(j))),radius*(.94+.13*sin(t)),radius*.87)
		var yaw := atan2(-across.y,across.x)+.17*sin(2.17*index+j)
		var dye := Color(COLOURS[(index*7+j*5)%COLOURS.size()])
		var cap := (j==0 and index%4!=2) or (j==1 and index%3==1)
		_skin(at,extents,yaw,t+j,dye,channel,false)
		if cap:
			var moss := Color("6f813c").lerp(Color("a0ad53"),.5+.4*sin(t))
			_skin(at,extents,yaw,t+j,moss,channel,true)
		sites.append({"at":at,"r":radius,"channel":channel,"cap":cap,"size":extents,"yaw":yaw})

func setup(rill: Node3D) -> void:
	if _mat != null:
		return
	_mat = ShaderMaterial.new()
	_mat.shader = PAINT
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_smooth_group(0)
	var id := 0
	for lane: int in [-1,1]:
		var centre := Vector2(lane*RILL.POOL_X,RILL.POOL_Z)
		# Open patches, then groups of stones. Leave the landing, the
		# two pegs, the turning point, the sprig and the inlet unoccupied.
		var line := [Vector2(.166,.125),Vector2(.41,.083),Vector2(.672,.118),Vector2(.880,.103),
			Vector2(2.48,.108),Vector2(2.72,.076),Vector2(3.09,.138),Vector2(3.64,.104),Vector2(4.1,.093),
			Vector2(4.47,.124),Vector2(4.87,.079),Vector2(5.22,.103)]
		for patch: Vector2 in line:
			var theta := patch.x+.052*sin(lane*5.11+id)
			if (lane<0 and is_equal_approx(patch.x,2.72)) or (lane>0 and is_equal_approx(patch.x,5.22)):
				continue
			var shore := Vector2(lane*cos(theta),sin(theta))
			var reach := RILL._pool_wobble(shore.angle(),lane)
			var locus := centre+shore*RILL.POOL_RADIUS*reach*(.973+.022*sin(id*2.5))
			var radius := patch.y*(1.28+.095*cos(id*4.8))
			_cluster(rill,locus,shore,radius,id,.25)
			id += 1
		for stop: Vector2 in [Vector2(.28,.056),Vector2(.385,.087),Vector2(.49,.063),
				Vector2(.589,.063),Vector2(.82,.060),Vector2(.875,.051)]:
			var t := stop.x+.010*sin(3.28*id)
			var origin := RILL.channel_point(lane,t)
			var along := RILL.channel_point(lane,t+.005)-RILL.channel_point(lane,t-.005)
			var normal := Vector2(-along.z,along.x).normalized()*lane
			if is_equal_approx(stop.x,.589) or is_equal_approx(stop.x,.875):
				normal = -normal
			var centreline := Vector2(origin.x,origin.z)
			var site := centreline+normal*(RILL.half_width(t)+stop.y*.99+.011)
			_cluster(rill,site,normal,stop.y,id,origin.y,origin.y)
			id += 1
	if _vertices:
		_surface.generate_normals()
		_surface.set_material(_mat)
		var part := MeshInstance3D.new()
		part.mesh = _surface.commit()
		part.name = "WetSlate"
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
	_surface = null
	footprint = ImageTexture.create_from_image(SHADE.field(sites,rill))
	rill.shoreline(footprint)
	set_season(0)
	present(0.0,0.0)

func present(left: float,right: float) -> void:
	if _mat == null:
		return
	var y := Vector2(RILL.water_mark(-1,left).y,RILL.water_mark(1,right).y)
	if y.is_equal_approx(_state):
		return
	_state = y
	_mat.set_shader_parameter(&"water",_state)

func set_season(index: int) -> void:
	if _mat != null and _shade!=index:
		_shade = clampi(index,0,3)
		_mat.set_shader_parameter(&"season",_shade)
