extends Node3D
## A pressed greeting. Use only at the settled doorstep close-up.
## The carrier owns the real letter, its transform and its daily lifetime.
const LOOM := preload("res://features/hollow/moss/loom.gd")
const FONT := preload("res://ui/menu/berry_journal_font.tres")
const WIDTH := 0.112
const H := 0.036
const HALF := WIDTH * 0.5
const GREETING := "A little sun\nfor you."

# Single UV sheet. Left and right leaves each fold over half of the
# message. The top triangle is a separate fold along the sun's horizon.
# The post route has no calendar. Only the pressed sprig changes with
# the morning, never with play time, inventory or a future invitation.
const PETALS := [
	["d6594a","fff7c5"],["ea922d","ffe791"],["9662aa","ffe8fd"],["d68592","fff1bf"],["fff5da","f7ad44"]
]
const PRINT := """
<svg xmlns="http://www.w3.org/2000/svg" width="896" height="432" viewBox="0 0 896 432">
<defs>
<linearGradient id="vellum" x2="0" y2="1"><stop stop-color="#ffc871"/><stop offset=".40" stop-color="#ffe5ad"/><stop offset=".69" stop-color="#fff1cc"/><stop offset="1" stop-color="#f3d19c"/></linearGradient>
<linearGradient id="nut" x2=".35" y2="1"><stop stop-color="#ffa553"/><stop offset=".55" stop-color="#bf552a"/><stop offset="1" stop-color="#742c29"/></linearGradient>
<linearGradient id="sage" x2=".12" y2="1"><stop stop-color="#b9cb72"/><stop offset="1" stop-color="#467258"/></linearGradient>
<linearGradient id="dawn" x2="0" y2="1"><stop stop-color="#fffbd6"/><stop offset="1" stop-color="#ffbb2c"/></linearGradient>
</defs>
<path fill="url(#vellum)" d="M0 0H896V432H0Z"/>
<g stroke-linecap="round" stroke-linejoin="round">
<path fill="#fbb35e" d="M365 146L307 97 395 129 368 34 427 110 448 30 468 110 535 24 501 128 589 88 533 146Z"/>
<circle cx="448" cy="147" r="67" fill="#f69036"/>
<circle cx="448" cy="143" r="59" fill="url(#dawn)"/>
<path fill="#ffe7b5" d="M263 144Q357 122 459 161Q572 126 649 152L631 216H266Z"/>
<path stroke="#94512d" stroke-width="4" fill="none" d="M393 112q21-39 56-34M481 87l14 12"/>
<path fill="#fffae3" d="M335 150q-22-3-14-14q10-9 27-3q26-16 37 6q19-2 22 9zM512 130q-6-17 15-13q14-16 24 3q19-1 12 9z"/>
<path fill="none" stroke="#e7a558" stroke-width="4" d="M284 176q51-28 97-25q47 0 76 11q62 17 130-12M384 181q42-13 77 0q43 11 73-3"/>
<path fill="url(#sage)" d="M0 215Q65 179 161 256Q207 268 257 240L312 226L283 286L205 341L0 366ZM637 244Q732 252 803 208Q860 180 896 189V350L653 386L597 291Z"/>
<path fill="#ffedc4" d="M205 346C288 312 309 212 298 180Q472 206 611 181Q599 270 701 344L676 389L241 397Z"/>
<path fill="#86a058" d="M0 337Q97 314 149 332Q243 320 288 366L337 375Q278 379 204 368Q94 387 0 370ZM577 367Q723 303 896 316V380Q792 397 692 370Q609 360 577 367Z"/>
<!-- Pencil-dark seam, knotted ends, and the warm gliding foot. -->
<path d="M16 191V389Q16 416 46 416H857Q880 416 880 394V193" stroke="#aa6b43" stroke-width="5" stroke-dasharray="10 11" fill="none"/>
<path d="M19 189V390Q19 411 47 411H854Q875 411 875 390V187" stroke="#fff3d2" stroke-width="3" stroke-dasharray="10 11" fill="none"/>
<path d="M34 347Q63 303 128 301Q151 299 157 265C158 235 202 224 224 257Q241 300 211 317Q175 359 44 353Z" fill="#ffe4a3" stroke="#693332" stroke-width="6"/>
<path d="M58 342Q179 349 202 315" stroke="#e69660" stroke-width="6" fill="none"/>
<circle cx="102" cy="265" r="67" fill="url(#nut)" stroke="#692f2c" stroke-width="6"/>
<path d="M124 310C58 327 37 252 78 227C120 195 168 252 134 283C109 306 70 281 92 254C106 236 131 263 109 271" stroke="#6a3228" stroke-width="13" fill="none"/>
<path d="M122 306C58 317 41 255 79 225C118 201 165 248 131 281C109 300 73 277 94 252C107 238 124 258 111 264" stroke="#ffbc64" stroke-width="6" fill="none"/>
<path d="M45 243Q60 208 93 206" fill="none" stroke="#ffdfa5" stroke-width="7"/>
<path d="M138 212L96 303" stroke="#335742" stroke-width="15"/>
<path d="M139 212L99 299" stroke="#90aa56" stroke-width="6"/>
<path d="M61 293L121 279 130 323Q98 351 68 336Z" fill="url(#sage)" stroke="#354d3c" stroke-width="5"/>
<path d="M61 293L101 309 121 279M90 307l15 12M91 320l13-17" stroke="#ffd67d" stroke-width="5" fill="none"/>
<path d="M173 251Q152 240 158 223M214 242Q225 232 224 211" fill="none" stroke="#7e3828" stroke-width="6"/>
<g fill="#f6a680" stroke="#7e3828" stroke-width="4"><circle cx="158" cy="220" r="8"/><circle cx="224" cy="205" r="8"/></g>
<path d="M163 240Q169 200 199 205Q212 211 215 233L231 240Q202 231 163 240Z" fill="#3c6954" stroke="#393e31" stroke-width="5"/>
<path d="M190 216l6-6 7 6-7 10Z" fill="#ffe376"/>
<g fill="#442032"><ellipse cx="183" cy="270" rx="7" ry="10"/><ellipse cx="213" cy="266" rx="7" ry="10"/></g>
<g fill="#fff9dd"><circle cx="185" cy="265" r="3"/><circle cx="215" cy="262" r="3"/></g>
<path d="M193 286q8 8 15-3" stroke="#753c33" stroke-width="4" fill="none"/>
<g fill="#f19272"><ellipse cx="173" cy="288" rx="8" ry="5"/><ellipse cx="221" cy="280" rx="7" ry="5"/></g>
<!-- Same round window and two tied curtains as the cottage on this path. -->
<path d="M677 262L756 191 851 247 843 343Q773 364 683 340Z" fill="#b56739" stroke="#653329" stroke-width="6"/>
<path d="M687 284L837 268M686 313L843 300M696 335L841 327" stroke="#87432e" stroke-width="5"/>
<path d="M657 276Q662 223 748 184Q806 170 865 254Q832 239 802 259Q770 232 739 260Q697 244 657 276Z" fill="url(#sage)" stroke="#375639" stroke-width="6"/>
<path d="M677 251Q725 187 773 196M715 240Q727 216 747 211M799 239Q790 223 769 206" stroke="#dee38a" stroke-width="6" fill="none"/>
<circle cx="812" cy="288" r="22" fill="#ffdf69" stroke="#643529" stroke-width="7"/>
<path d="M812 268v38M794 287h32" stroke="#a15c2c" stroke-width="4"/>
<path d="M700 344V296Q702 264 735 264Q764 264 770 298V349Z" fill="#ffd97e" stroke="#67312b" stroke-width="6"/>
<path d="M700 344V296Q702 270 726 265Q724 302 708 313L719 344ZM770 346V297Q765 270 740 265Q743 300 759 312L751 347Z" fill="#b2473b"/>
<path d="M700 314l12-3M756 312l14 4" stroke="#ffe992" stroke-width="6"/>
<path d="M33 363Q77 374 174 359C289 333 302 417 433 381M464 382C573 419 632 339 733 354Q773 377 862 367" stroke="#a23b34" stroke-width="6" stroke-dasharray="12 9" fill="none"/>
<path d="M256 348l14 22m-17-4 20-14M620 350l17 19m-19-1 18-22" stroke="#91392d" stroke-width="5" fill="none"/>
<path d="M17 170H879" stroke="#e9aa65" stroke-dasharray="8 13" stroke-width="3"/>
<!-- Tiny pressed sprig, tied with a crossing of the same thread. -->
<g transform="translate(618 286) rotate(ANGLE)">
<path d="M-8 63Q23 27 11-3" fill="none" stroke="#58703a" stroke-width="5"/>
<path d="M4 39Q-29 38-25 9Q2 13 4 39ZM7 49Q43 44 40 18Q14 16 7 49Z" fill="#789649" stroke="#475c36" stroke-width="3"/>
<path d="M-5 45l20 9M-6 55l17-11" fill="none" stroke="#b75034" stroke-width="5"/>
<g fill="#PETAL" stroke="#8c4339" stroke-width="3" transform="translate(11 -10)">
<path d="M0-10C-22-37 20-44 12-13C36-31 43 4 16 4C45 20 14 38 5 16C-2 43-28 26-11 9C-38 21-44-11-16-7C-34-25-7-40 0-10Z"/>
<circle r="10" fill="#POLLEN"/>
</g></g>
</g></svg>
"""

var opened := false
var turn := 0.0
var _left: Node3D
var _right: Node3D
var _flap: Node3D
var _heart: MeshInstance3D
var _tie: MeshInstance3D
var _words: Label3D
var _art: StandardMaterial3D
var _variant := -1
var _hidden: Array[MeshInstance3D] = []
var _layers: Array[int] = []


func _init() -> void:
	name = "MorningPost"
	hide()


func toggle() -> void:
	opened = not opened


# Mask only the two rendered pieces. In particular do not show yesterday's
# paper on reset if the carrier has already hidden it at midnight.
func _mask(envelope: MeshInstance3D) -> void:
	if not _hidden.is_empty():
		return
	for part in [envelope,envelope.get_node_or_null("Seal")]:
		if part is MeshInstance3D:
			_hidden.append(part)
			_layers.append(part.layers)
			part.layers = 0


func reset() -> void:
	hide()
	opened = false
	turn = 0.0
	for i in _hidden.size():
		if is_instance_valid(_hidden[i]):
			_hidden[i].layers = _layers[i]
	_hidden.clear()
	_layers.clear()


func _exit_tree() -> void:
	reset()


func advance(delta: float, envelope: MeshInstance3D, eye: Camera3D, day: int) -> void:
	if not opened and turn <= 0.0:
		return
	if not is_instance_valid(envelope) or not envelope.is_visible_in_tree() or not is_instance_valid(eye) \
			or not eye.current or not is_inside_tree() or (not _hidden.is_empty() and _hidden[0] != envelope):
		reset()
		return
	if delta <= 0.0:
		return
	turn = move_toward(turn,1.0 if opened else 0.0,delta / (1.74 if opened else 1.19))
	if turn <= 0.0:
		reset()
		return
	if not _art:
		_make()
	if not _print(day):
		reset()
		return
	_mask(envelope)
	# The whole shape stays above the two prompt leaves. Use the narrower
	# screen axis for portrait layouts. Never steer the player's lens.
	var screen := eye.get_viewport().get_visible_rect().size
	if screen.x <= 0.0 or screen.y <= 0.0:
		reset()
		return
	var aspect := screen.x / maxf(1.0,screen.y)
	var spread := tan(deg_to_rad(eye.fov * 0.5))
	var half_y := spread if eye.keep_aspect == Camera3D.KEEP_HEIGHT else spread / aspect
	var distance := maxf(0.091,0.147 / aspect) / maxf(0.01,half_y)
	var pose := eye.global_transform
	var source := envelope.global_transform
	var lift := smoothstep(0.0,0.51,turn)
	var face := pose.basis.orthonormalized() * Basis(Vector3.BACK,-0.028)
	var at := pose * Vector3(0,-0.005,-distance)
	var center := source.origin.lerp(at,lift) + Vector3.UP * (0.032*sin(lift*PI))
	global_transform = Transform3D(source.basis.orthonormalized().slerp(face,lift),center)
	# Reversing the same fold also works halfway through a turn.
	var release := smoothstep(0.22,0.43,turn)
	var slack := release * (1.0-smoothstep(0.77,0.95,turn))
	# One cord keeps the heart tied to the lower hem as it clears the
	# folding leaves. Bring it back to the stitched path when fully open.
	_heart.position = Vector3(0,0.004-0.029*release+0.005*slack,0.006+0.031*slack-0.002*release)
	var line := _heart.position - _tie.position
	_tie.basis = Basis(Vector3.RIGHT,line/0.035,Vector3.RIGHT.cross(line).normalized())
	_heart.scale = Vector3.ONE * (1.0-0.42*release)
	_heart.rotation.z = -0.23*release
	_flap.rotation.x = lerpf(PI,0.10,smoothstep(0.41,0.69,turn))
	_left.rotation.y = lerpf(PI,0.082,smoothstep(0.59,0.94,turn))
	_right.rotation.y = lerpf(-PI,-0.075,smoothstep(0.64,1.0,turn))
	_words.visible = turn >= 0.771
	show()


func _paper(tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = tint
	return mat


func _joint(label: String, at: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = label
	add_child(pivot)
	pivot.position = at
	return pivot


# Each sheet has an opaque unprinted back. Both sides use the same hinge.
func _face(host: Node3D, points: Array, tex: Array, stock: StandardMaterial3D, reverse := false) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(stock)
	for i in points.size():
		tool.set_uv(tex[i])
		var vertex: Vector3 = points[i]
		if reverse:
			vertex.z -= 0.00038
		tool.add_vertex(vertex)
	for i: int in ([0,1,2] if points.size() == 3 else [0,1,2,0,2,3]):
		tool.add_index(i)
	tool.generate_normals()
	var part := MeshInstance3D.new()
	part.name = "Back" if reverse else "Print"
	part.mesh = tool.commit()
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(part)


func _panel(host: Node3D, x: float, width: float, u: float, back: StandardMaterial3D) -> void:
	var end := x+width
	var v := u + width / (2.0*WIDTH)
	var xy := [Vector3(x,H,0),Vector3(end,H,0),Vector3(end,-H,0),Vector3(x,-H,0)]
	var uv := [Vector2(u,1.0/3),Vector2(v,1.0/3),Vector2(v,1),Vector2(u,1)]
	_face(host,xy,uv,_art)
	_face(host,xy,uv,back,true)


func _make() -> void:
	_art = _paper(Color.WHITE)
	_art.texture_repeat = false
	var cream := _paper(Color("ffedc1"))
	_panel(self,-HALF,WIDTH,0.25,cream)
	_left = _joint("LeftFold",Vector3(-HALF,0,0.0011))
	_right = _joint("RightFold",Vector3(HALF,0,0.0011))
	_panel(_left,-HALF,HALF,0.0,cream)
	_panel(_right,0.0,HALF,0.75,cream)
	_flap = _joint("Tuck",Vector3(0,H,0.0025))
	var points := [Vector3(-HALF,0,0),Vector3(0,0.032,0),Vector3(HALF,0,0)]
	var uv := [Vector2(0.25,1.0/3),Vector2(0.5,16.0/432),Vector2(0.75,1.0/3)]
	_face(_flap,points,uv,_art)
	_face(_flap,points,uv,_paper(Color("fff4d3")),true)
	var grain := _paper(Color.WHITE)
	grain.vertex_color_use_as_albedo = true
	var thread := LOOM.new()
	thread.cord([Vector3(-0.055,0,-0.0008),Vector3(0,0.032,-0.0008),Vector3(0.055,0,-0.0008)],
			[0.0012],"c68c4d",6)
	var rim := thread.piece(_flap,"Fold")
	rim.material_override = grain
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The reverse of the two wings shows their stitched seam as they
	# come together. On the open face those stitches tuck out of sight.
	for wing in [_left,_right]:
		var sign_x := -1.0 if wing == _left else 1.0
		for i in 8:
			var corner := Vector3(sign_x*(0.003+i*0.0067),-H+0.004,-0.00059)
			thread.cord([corner,corner+Vector3(sign_x*0.0038,0,0)],[0.00056],"b67546",5)
		var hem := thread.piece(wing,"Hem")
		hem.material_override = grain
		hem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	thread.cord([Vector3.ZERO,Vector3(-0.0026,0.009,0),Vector3(0.001,0.024,0),Vector3(0,0.035,0)],
		[0.00088,0.00075,0.00074,0.00083],"ac3c2a",7)
	thread.cord([Vector3.ZERO,Vector3(0.0026,0.009,0),Vector3(-0.001,0.024,0),Vector3(0,0.035,0)],
		[0.00075],"d88839",6)
	_tie = thread.piece(self,"HeartString")
	_tie.material_override = grain
	_tie.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tie.position = Vector3(0,-H+0.004,0.0025)
	# The same little red heart slips down the thread to hold the note flat.
	for side: float in [-1.0,1.0]:
		thread.oval(Vector3(side*0.004,0,0),Vector3(0.006,0.01,0.003),"922320","eb523e",-side*0.57)
	thread.oval(Vector3(-0.004,0.005,0.0024),Vector3(0.0027,0.0011,0.0006),"ff906e","ffe9ad",0.36)
	_heart = thread.piece(self,"Heart")
	_heart.material_override = grain
	_heart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_words = Label3D.new()
	_words.name = "Sunshine"
	_words.text = GREETING
	_words.font = FONT
	_words.font_size = 64
	_words.pixel_size = 0.000202
	_words.outline_size = 0
	_words.line_spacing = -5
	_words.modulate = Color("723123")
	_words.position = Vector3(-0.004,0.003,0.00041)
	_words.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_words)


func _print(day: int) -> bool:
	var index := posmod(day,PETALS.size())
	if index == _variant:
		return true
	var dye: Array = PETALS[index]
	var ink := PRINT.replace("PETAL",dye[0]).replace("POLLEN",dye[1]).replace("ANGLE",str(index*8-13))
	var page := Image.new()
	if page.load_svg_from_string(ink) != OK or page.is_empty():
		return false
	page.generate_mipmaps()
	_art.albedo_texture = ImageTexture.create_from_image(page)
	_variant = index
	return true
