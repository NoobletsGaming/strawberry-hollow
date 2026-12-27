extends Node3D
## A quarter-fold keeps Chibi's print on the outside, too. All distances in
## metres. With the sheet open (+Y), the far edge is -Z. No clock or save.
const WIDTH := 0.220
const DEPTH := 0.150
const THICKNESS := 0.00062
const IMPRESSIONS := {"sun":0,"sprig":1,"cups":2,"flower":3}
const THREADS := {"briar":0,"bee":1,"snail":2}

# One small shared sheet of printing blocks. The paper, woodcuts and corner
# stitches occupy separate padded rectangles, each with its own mip gutter.
const STOCK := """
<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="896" viewBox="0 0 1024 896">
<defs>
 <linearGradient id="ream" x2=".22" y2="1"><stop stop-color="#fff0bd"/><stop offset=".46" stop-color="#fff8dc"/><stop offset="1" stop-color="#f9dda9"/></linearGradient>
 <linearGradient id="amber" x2=".25" y2="1"><stop stop-color="#fff39a"/><stop offset=".48" stop-color="#ffce44"/><stop offset="1" stop-color="#f88331"/></linearGradient>
 <linearGradient id="leaf" x2=".2" y2="1"><stop stop-color="#b3cf68"/><stop offset="1" stop-color="#40825d"/></linearGradient>
 <linearGradient id="roast" x2=".25" y2="1"><stop stop-color="#efa54b"/><stop offset="1" stop-color="#a34c2f"/></linearGradient>
 <linearGradient id="rose" x2="0" y2="1"><stop stop-color="#ffada1"/><stop offset=".46" stop-color="#ee616b"/><stop offset="1" stop-color="#ca374b"/></linearGradient>
 <linearGradient id="honey" x2="0" y2="1"><stop stop-color="#ffef8b"/><stop offset=".56" stop-color="#ffbb30"/><stop offset="1" stop-color="#ea731a"/></linearGradient>
 <linearGradient id="lilac" x2="0" y2="1"><stop stop-color="#e0c2ff"/><stop offset=".56" stop-color="#b282e1"/><stop offset="1" stop-color="#7046bb"/></linearGradient>
</defs>
<g stroke-linecap="round" stroke-linejoin="round">
<!-- Front. A blind crease, linen thread and a little mended corner. -->
<g transform="translate(14 14) scale(1.1)">
 <path fill="url(#ream)" d="M-10-10H450V310H-10Z"/>
 <path fill="#fffbdf" d="M122 147C137 27 216 15 287 54C355 92 343 208 278 241C217 275 105 242 122 147Z"/>
 <path fill="none" stroke="#ecd4a7" stroke-width="3" d="M221 0V300M0 151H440"/>
 <path fill="none" stroke="#fff7d9" stroke-width="2" d="M219 2V296M2 148H438"/>
 <path fill="none" stroke="#ac6843" stroke-width="3" d="M19 64Q14 24 34 19Q103 14 179 17M254 17Q332 20 397 17Q425 15 423 46L421 204M423 248Q420 282 393 281L111 282M50 282Q16 287 17 260L18 115"/>
 <path fill="none" stroke="#daa768" stroke-width="3" stroke-dasharray="7 8" d="M34 31H403Q409 79 407 118M403 259Q166 272 35 267L32 157"/>
 <path fill="#649064" stroke="#426643" stroke-width="3" d="M40 65Q28 32 23 35Q12 54 40 65ZM44 67Q40 42 72 38Q70 60 44 67ZM42 90Q52 70 74 75Q67 95 42 90Z"/>
 <path fill="none" stroke="#496848" stroke-width="4" d="M19 116Q52 95 38 61M36 91L56 84M41 71L55 55"/>
 <path fill="#d86249" stroke="#893e33" stroke-width="2" d="M25 85a8 8 0 1 0 1 0M70 60a6 6 0 1 0 1 0"/>
 <path fill="none" stroke="#b66048" stroke-width="4" d="M53 282Q88 266 96 240Q99 223 81 237C64 254 118 285 140 253M80 268L100 281"/>
 <path fill="#de8e35" d="M214 5L225 17L214 29L203 17ZM386 58L391 70L404 74L391 79L386 89L381 79L369 74L381 70Z"/>
 <path fill="none" stroke="#658954" stroke-width="5" d="M343 246Q399 256 417 184M369 246Q355 219 335 230M409 211Q393 201 399 186"/>
 <path fill="#638457" d="M346 249Q329 234 315 248Q328 262 346 249ZM415 192Q395 168 424 152Q431 174 415 192Z"/>
</g>
<!-- Back of the last flap. The little pressed medallion is printed on paper. -->
<g transform="translate(526 14) scale(1.1)">
 <path fill="#dfac73" d="M-10-10H450V310H-10Z"/>
 <path fill="#fbd493" stroke="#ab704a" stroke-width="5" d="M0 0L251 171L440 0V300H0Z"/>
 <path fill="#fff0bf" stroke="#b57647" stroke-width="5" d="M-8 302L199 119Q218 107 251 128L448 303Z"/>
 <path fill="#d7a16d" d="M-4 10L208 243Q218 252 232 240L445 10Z"/>
 <path fill="url(#ream)" stroke="#935440" stroke-width="5" d="M-6-6V9L201 218Q221 239 240 219L447 7V-6Z"/>
 <path fill="none" stroke="#b9814e" stroke-dasharray="10 10" stroke-width="4" d="M19 5L211 201Q220 210 232 198L421 5M19 173V277H418V154"/>
 <circle cx="220" cy="147" r="104" fill="#ae6d46"/>
 <circle cx="220" cy="143" r="101" fill="#fff6d3"/>
 <circle cx="220" cy="143" r="95" fill="none" stroke="#d4a460" stroke-width="4" stroke-dasharray="10 9"/>
 <path fill="none" stroke="#507254" stroke-width="7" d="M73 206C30 212 53 261 86 235Q114 209 123 240M72 222L94 247M96 222L73 248"/>
 <path fill="#c2553b" d="M67 104l5 13 14 6-14 5-5 13-5-13-14-5 14-6ZM368 126l7 14 12 6-12 5-7 15-5-15-14-5 14-6Z"/>
</g>
"""

const SUN := """
<circle r="66" fill="url(#amber)" stroke="#9d492a" stroke-width="7"/>
<path d="M-49-19Q-31-53 7-49M24-43L32-38" fill="none" stroke="#fff7c2" stroke-width="9"/>
<path d="M-41 0Q-28 14-17 0M17 0Q29 14 40 0M-11 21Q0 33 13 19" fill="none" stroke="#683128" stroke-width="7"/>
<ellipse cx="-40" cy="18" rx="10" ry="6" fill="#ed7740"/>
<ellipse cx="40" cy="18" rx="10" ry="6" fill="#ed7740"/>
"""

const SPRIG := """
<path d="M-58 94Q-16 45-6-5Q-1-44 27-78M-21 39L-60 14M-4-8L-45-57M-23 48L39 9" fill="none" stroke="#46553c" stroke-width="11"/>
<g stroke="#274f43" stroke-width="6">
 <path fill="url(#leaf)" d="M-7-9C-57-8-80-44-66-88Q-6-81-7-9Z"/>
 <path fill="#47946a" d="M-23 40C-81 59-96 22-102-11Q-50-21-23 40Z"/>
 <path fill="url(#leaf)" d="M-21 48C5-12 58-13 93-1Q76 61-21 48Z"/>
 <path fill="#77a34a" d="M8-38Q11-93 64-108Q83-44 8-38Z"/>
</g>
<path d="M-11-16L-52-69M-36-45L-36-64M-29 35Q-47 22-86 2M-14 42Q19 16 77 6M23 22L45 30M18-46L53-88" fill="none" stroke="#e6ec96" stroke-width="5"/>
<g fill="#e85d45" stroke="#813933" stroke-width="5">
 <circle cx="61" cy="-32" r="18"/><circle cx="86" cy="-47" r="16"/><circle cx="49" cy="-60" r="14"/>
</g>
<path d="M43-62l3-4M56-36l5-4M84-52l4-2" stroke="#ffd6a1" stroke-width="5"/>
<path fill="none" stroke="#b74835" stroke-width="9" d="M-65 53L-23 80M-62 79L-19 55Q17 56 6 75Q-9 88-22 61"/>
"""

const CUP := """
<path d="M37-16C83-29 77 27 36 20" fill="none" stroke="#653328" stroke-width="15"/>
<path d="M39-16C78-25 73 22 38 19" fill="none" stroke="#f3b655" stroke-width="5"/>
<path d="M-38-25Q-42 31-9 43Q-12 57 1 56Q14 57 9 44Q43 32 38-25Z" fill="url(#roast)" stroke="#6b382b" stroke-width="6"/>
<path d="M-37-14Q0 1 38-14L32 17Q0 34-33 17Z" fill="#SLEEVE" stroke="#623c32" stroke-width="5"/>
<ellipse cy="-23" rx="39" ry="14" fill="#ffe39c" stroke="#753925" stroke-width="6"/>
<ellipse cy="-20" rx="29" ry="8" fill="#ab4b26"/>
<path d="M-20-21Q-8-26 5-24" fill="none" stroke="#ffe09b" stroke-width="4"/>
<path d="M-17 5L-10 13L0 4L8 13L17 5" fill="none" stroke="#fff3be" stroke-width="6"/>
"""

const PAIR := """
<path d="M-37-21C-71-52-2-64-33-99M36-22Q70-50 46-70" fill="none" stroke="#897158" stroke-width="7"/>
<path d="M-2-21Q-41-62-16-67Q-6-70 0-57C8-74 32-63 17-43Z" fill="#e56251" stroke="#943f38" stroke-width="4"/>
<path d="M-92 72Q-25 87 88 71" fill="none" stroke="#7d573a" stroke-width="8"/>
<path d="M-47 91Q-3 97 45 88" fill="none" stroke="#ca945c" stroke-width="5"/>
"""


const PETAL := """
<path d="M-5-10C-60-48-44-126 0-97C39-126 63-54 6-10Q0-6-5-10Z" fill="url(#DYE)" stroke="#EDGE" stroke-width="6"/>
<path fill="none" stroke="#fff3c7" stroke-width="5" d="M-26-70Q-26-94-11-94"/>
"""
const WILD := [
	["rose","8d3944","""<circle cx="-12" cy="-68" r="7" fill="#a72d43"/><circle cx="5" cy="-80" r="5" fill="#a72d43"/>"""],
	["honey","a75825","""<path d="M-5-19L-15-66L0-50L13-73L6-19" fill="#d9581d"/>"""],
	["lilac","5c3c80","""<path d="M0-91Q4-70 20-67Q5-64 0-44Q-5-62-19-67Q-5-70 0-91Z" fill="#fff7cd"/>"""]
]
const POLLEN := """
<circle r="33" stroke="#753926" stroke-width="6" fill="url(#amber)"/>
<g fill="#b56221"><circle cx="-14" cy="-6" r="5"/><circle cx="0" cy="-15" r="4"/><circle cx="13" cy="-4" r="5"/><circle cx="8" cy="11" r="4"/><circle cx="-10" cy="12" r="4"/></g>
<path d="M-4-22Q5-25 15-17" fill="none" stroke="#fff4b0" stroke-width="5"/>
"""

# A crossed golden stitch on Briar's green leaf, two wings, a coiled shell.
const MAKERS := [
"""
<path d="M-51 29Q-52-46 42-49Q65 37-14 48Q-31 45-51 29Z" fill="#477553" stroke="#29483f" stroke-width="7"/>
<path d="M-52 44L-22 20M21-22L37-38" fill="none" stroke="#abd06e" stroke-width="6"/>
<path d="M-23-20L22 23M-23 23L21-21" fill="none" stroke="#313c31" stroke-width="16"/>
<path d="M-23-20L22 23M-23 23L21-21" fill="none" stroke="#ffca55" stroke-width="11"/>
<path d="M-19 20L19-18" fill="none" stroke="#fff4aa" stroke-width="4"/>
""",
"""
<path fill="#b1ddd4" stroke="#426165" stroke-width="7" d="M-7-7Q-60-34-30-47Q-10-59-7-7ZM-4-12Q-8-58 20-49Q44-43-4-12Z"/>
<path fill="#ffc542" stroke="#583527" stroke-width="7" d="M-48 8Q-24-18 9-11Q40-9 41 14Q43 38 8 41Q-30 43-48 8Z"/>
<path fill="none" stroke="#593527" stroke-width="11" d="M-23-1Q-12 14-20 29M0-8Q10 13 0 37"/>
<circle cx="26" cy="6" r="6" fill="#49222b"/>
<path fill="none" stroke="#673534" stroke-width="5" d="M24-8L32-22L39-23M33 22Q40 21 43 14"/>
""",
"""
<path d="M33 0L25-22M42-3L47-29" stroke="#673934" stroke-width="6"/>
<circle cx="25" cy="-24" r="6" fill="#76342c"/><circle cx="47" cy="-29" r="6" fill="#76342c"/>
<path d="M-51 29Q4 33 21 6Q33-13 46-1Q59 14 41 30Q15 51-51 36Z" fill="#ffce74" stroke="#673934" stroke-width="6"/>
<circle cx="-10" cy="-4" r="36" fill="url(#roast)" stroke="#713327" stroke-width="6"/>
<path d="M12 19Q-13 37-30 13Q-42-11-21-24Q0-35 11-14Q21 5 2 12Q-14 18-18 5Q-22-7-8-7" fill="none" stroke="#ffe590" stroke-width="7"/>
<circle cx="40" cy="9" r="4" fill="#572323"/>
"""
]


static func _artwork() -> String:
	var art := STOCK + '<g transform="translate(128 496)">'
	for i in 12:
		var tip := -110 if i%2 == 0 else -98
		art += '<path transform="rotate(%d)" d="M-14-70L-2 %dQ7-95 14-70Z" fill="#f9a632" stroke="#b85927" stroke-width="5"/>' % [i*30,tip]
	art += SUN + '</g><g transform="translate(384 496)">' + SPRIG + '</g>'
	art += '<g transform="translate(640 496)">' + PAIR
	art += '<g transform="translate(-46 13) scale(-0.88 0.94) rotate(6)">' + CUP.replace("SLEEVE","477753") + '</g>'
	art += '<g transform="translate(40 17) scale(.90 .91) rotate(6)">' + CUP.replace("SLEEVE","3b7667") + '</g></g>'
	for pigment in 3:
		var form: Array = WILD[pigment]
		art += '<g transform="translate(%d 752)">' % (128+256*pigment)
		for i in 5:
			var angle: int = [1,71,145,215,288][i]
			art += '<g transform="rotate(%d)">' % angle
			art += PETAL.replace("DYE",form[0]).replace("EDGE",form[1]) + form[2] + '</g>'
		art += POLLEN + '</g>'
	for i in 3:
		art += '<g transform="translate(896 %d)">' % (440+184*i)
		art += '<circle r="68" fill="#fff5c7" stroke="#743621" stroke-width="7"/>'
		art += '<circle r="58" fill="none" stroke="#c58644" stroke-width="4" stroke-dasharray="6 8"/>'
		art += MAKERS[i] + '</g>'
	return art + '</g></svg>'


# Opaque, two-sided paper. No alpha sorting between stacked leaves.
# UV2.x identifies the front, the final reverse panel, backing and edges.
const PRINT_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D blocks : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 carving = vec2(128.0,496.0);
uniform vec2 stitch = vec2(896.0,440.0);
uniform float pressure : hint_range(0,1) = 1.0;
const vec2 sheet_size = vec2(1024.0,896.0);

vec4 mark(vec2 loc, vec2 at, float extent) {
	vec2 block_uv = (at+clamp(loc,vec2(-0.5),vec2(0.5))*extent)/sheet_size;
	vec4 sample_ink = texture(blocks,block_uv);
	sample_ink.a *= 1.0-step(0.5,max(abs(loc.x),abs(loc.y)));
	return sample_ink;
}

void fragment() {
	bool outside = UV2.x > 0.2 && UV2.x < 0.5;
	vec3 paper = vec3(0.54,0.286,0.094);
	if (UV2.x < 0.83) {
		vec2 start = outside ? vec2(526.0,14.0) : vec2(14.0,14.0);
		vec2 page = UV2.x > 0.50 ? vec2(0.29,0.34)+0.29*UV : UV;
		paper = texture(blocks,(start+page*vec2(484.0,330.0))/sheet_size).rgb;
		if (UV2.x < 0.5) {
			vec2 ratio = vec2(1.4666667,1.0);
			vec2 p = (UV-(outside ? vec2(0.5,0.477) : vec2(0.481,0.491)))*ratio;
			p /= outside ? 0.645 : 0.842;
			vec4 pic = mark(p,carving,240.0);
			vec4 seal = mark((UV-vec2(0.855,0.764))*ratio/0.255,stitch,154.0);
			// A thumb presses first at the centre, then rolls out to the tips.
			float line = 0.10+length(p)*1.31+0.015*sin(37.0*p.y+12.0*p.x);
			// A pale proof of the whole woodcut. Pressure brings the colour in
			// from the middle, so the player can pick a design before using it.
			float proof = 0.51*smoothstep(0.0,0.24,pressure);
			float spread = smoothstep(line-0.085,line+0.085,(pressure-0.26)/0.74);
			float wash = mix(proof,1.0,spread);
			paper = mix(paper,pic.rgb,pic.a*wash);
			paper = mix(paper,seal.rgb,seal.a*smoothstep(0.64,0.98,pressure));
		}
	}
	// Warm leaf edges tilt away from the viewer as the two hinges close.
	float facing = abs(dot(normalize(NORMAL),normalize(VIEW)));
	ALBEDO = paper * (0.72+0.28*smoothstep(0.04,0.85,facing));
}
"""

static var _blocks: Texture2D
static var _shader: Shader
static var _stock: Array[ArrayMesh] = []

var _paper: Node3D
var _bottom: Node3D
var _left: MeshInstance3D
var _lower_left: MeshInstance3D
var _dye: ShaderMaterial
var _block := 0
var _thread := 0
var _pressure := 1.0
var _closed := 0.0


static func _prepare() -> bool:
	if _blocks:
		return true
	var page := Image.new()
	if page.load_svg_from_string(_artwork()) != OK or page.is_empty():
		push_error("Could not cut the Hollow stationery blocks.")
		return false
	page.fix_alpha_edges()
	page.generate_mipmaps()
	_blocks = ImageTexture.create_from_image(page)
	_shader = Shader.new()
	_shader.code = PRINT_SHADER
	for section in 4:
		_stock.append(_panel(section))
	return true


# The same UVs meet on both sides of a crease. Tip the outermost paper
# fibres in by less than a millimetre to leave a soft, deckled edge.
static func _point(uv: Vector2, below: bool) -> Vector3:
	var x := WIDTH*(uv.x-0.5)
	var z := DEPTH*(uv.y-0.5)
	if uv.x <= 0.0001 or uv.x >= 0.9999:
		x -= signf(x)*(0.00033+0.00032*sin(uv.y*41.0+uv.x*1.9))
	if uv.y <= 0.0001 or uv.y >= 0.9999:
		z -= signf(z)*(0.00031+0.00029*cos(uv.x*48.0+uv.y*0.9))
	var raised := 0.00091+0.00011*sin(uv.x*18.0+uv.y*4.0)+0.00005*cos(uv.y*14.0+uv.x*9.0)
	return Vector3(x,raised-(THICKNESS if below else 0.0),z)


static func _vertex(tool: SurfaceTool, uv: Vector2, below: bool, face: float, normal: Vector3) -> void:
	# The near-right reverse turns upright on the outside of the packet.
	var outside := Vector2(2.0*uv.x-1.0,2.0-2.0*uv.y)
	tool.set_uv(outside if face > 0.20 and face < 0.50 else uv)
	tool.set_uv2(Vector2(face,0.0))
	tool.set_normal(normal)
	tool.add_vertex(_point(uv,below))


static func _edge(tool: SurfaceTool, a: Vector2, b: Vector2, toward: Vector3) -> void:
	_vertex(tool,a,false,1.0,toward)
	_vertex(tool,a,true,1.0,toward)
	_vertex(tool,b,true,1.0,toward)
	_vertex(tool,a,false,1.0,toward)
	_vertex(tool,b,true,1.0,toward)
	_vertex(tool,b,false,1.0,toward)


static func _panel(section: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var origin := Vector2(0.5 if section%2 == 1 else 0.0,0.5 if section >= 2 else 0.0)
	var dx := Vector2(1.0/16.0,0)
	var dy := Vector2(0,1.0/12.0)
	var back := 0.33 if section == 3 else 0.66
	for row in 6:
		for col in 8:
			var a := origin+dx*col+dy*row
			var b := a+dx
			var c := b+dy
			var d := a+dy
			for uv: Vector2 in [a,b,c,a,c,d]:
				_vertex(tool,uv,false,0.0,Vector3.UP)
			for uv: Vector2 in [a,d,c,a,c,b]:
				_vertex(tool,uv,true,back,Vector3.DOWN)
			if row == 0:
				_edge(tool,a,b,Vector3.FORWARD)
			if col == 7:
				_edge(tool,b,c,Vector3.RIGHT)
			if row == 5:
				_edge(tool,c,d,Vector3.BACK)
			if col == 0:
				_edge(tool,d,a,Vector3.LEFT)
	tool.index()
	return tool.commit()


func _ready() -> void:
	if _paper or not _prepare():
		return
	_dye = ShaderMaterial.new()
	_dye.shader = _shader
	_dye.set_shader_parameter(&"blocks",_blocks)
	_paper = Node3D.new()
	_paper.name = "Notepaper"
	add_child(_paper)
	_bottom = Node3D.new()
	_bottom.name = "SecondFold"
	_paper.add_child(_bottom)
	_left = _leaf(_paper,0,"FarLeft")
	_leaf(_paper,1,"FarRight")
	_lower_left = _leaf(_bottom,2,"NearLeft")
	_leaf(_bottom,3,"NearRight")
	_pattern()
	_fold()


func _leaf(host: Node3D, section: int, title: String) -> MeshInstance3D:
	var leaf := MeshInstance3D.new()
	leaf.name = title
	leaf.mesh = _stock[section]
	leaf.material_override = _dye
	host.add_child(leaf)
	return leaf


func _pattern() -> void:
	var centre := Vector2(128+256*(_block%3),752 if _block >= 3 else 496)
	_dye.set_shader_parameter(&"carving",centre)
	_dye.set_shader_parameter(&"stitch",Vector2(896,440+184*_thread))
	_dye.set_shader_parameter(&"pressure",_pressure)


static func _hinge(axis: Vector3, angle: float, height: float) -> Transform3D:
	var turn := Basis(axis,angle)
	var edge := Vector3.UP*height
	return Transform3D(turn,edge-turn*edge)


func _fold() -> void:
	# The second hinge carries both halves of the first. Its axis clears the
	# two paper thicknesses, even when reopening from a fully folded packet.
	var first := smoothstep(0.0,0.50,_closed)
	var last := smoothstep(0.50,1.0,_closed)
	_paper.position = Vector3(-0.25*WIDTH*first,0,0.25*DEPTH*last)
	var along := _hinge(Vector3.BACK,-PI*first,0.00115)
	_left.transform = along
	_lower_left.transform = along
	_bottom.transform = _hinge(Vector3.RIGHT,-PI*last,0.00245)


func present(motif: String, pigment: int, recipient: String, fold: float, ink: float = 1.0) -> void:
	var block: int = IMPRESSIONS.get(motif,0)
	if block == 3:
		block += clampi(pigment,0,2)
	var thread: int = THREADS.get(recipient,0)
	var pressure := clampf(ink,0.0,1.0)
	var closed := clampf(fold,0.0,1.0)
	if block != _block or thread != _thread:
		_block = block
		_thread = thread
		_pressure = pressure
		if _dye:
			_pattern()
	elif pressure != _pressure:
		_pressure = pressure
		if _dye:
			_dye.set_shader_parameter(&"pressure",pressure)
	if closed != _closed:
		_closed = closed
		if _paper:
			_fold()
