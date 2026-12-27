extends RefCounted
## One shared surface for each kind of footing and each binding. All cuts,
## knot turns and folded wefts use the same fibre and light as the nest.
const LOOM := preload("res://features/hollow/moss/loom.gd")
const HONEY := ["d98b46","e8a857","edb767","d39451","e4ac66","d69149"]
const RUSH := ["c0923e","d0ac46","dcbe68","add15c","d6c15d"]
const THREAD := ["f7bf54","db543e"]


static func bearers(m: LOOM, length: float) -> void:
	# Forked hazel runners, sleeved where the two cut ends meet.
	for s: float in [-1.0,1.0]:
		var root := Vector3(0.46*s,-0.128,0)
		var points := []
		for i in 19:
			var t := i/18.0
			var grain := Vector3(0.009*sin(t*17.2),0.005*sin(t*11.4),0)
			points.append(root + Vector3.BACK*(t-0.5)*length + grain*s)
		m.cord(points,[0.077],"79432d",13)
		for j in 3:
			var ridge := []
			for p: Vector3 in points:
				var r := (j-1)*0.59+sin(2.37*p.z)*0.071
				ridge.append(p+Vector3(s*cos(r),sin(r),0)*0.076)
			m.cord(ridge,[0.006],"a96839",5)
		for joint: float in [-0.25,0.0,0.25]:
			var base := root + Vector3.BACK*length*joint
			for k in 4:
				var at := base + Vector3.BACK*(k-1.5)*0.029
				m.loop(at,Vector3.RIGHT*0.083,Vector3.UP*0.084,0.015,"b98345")
			m.cord([base+Vector3(0.039*s,-0.011,-0.11),base+Vector3(0.091*s,-0.06,0),
					base+Vector3(0.036*s,-0.018,0.091)],[0.013],"f1c075")
	for z: float in [-1.0,1.0]:
		var foot := Vector3(0,-0.12,z*(length*0.5-0.086))
		m.cord([foot+Vector3.LEFT*0.49,foot+Vector3.RIGHT*0.49],[0.064],"98613a",10)


static func _board(m: LOOM, at: float, pitch: float, n: int) -> void:
	var top := Color(HONEY[n])
	var edge := Color("985130")
	var w := pitch*0.475
	# Saw marks on the flanks and a bevel thin enough to catch the sun.
	var loop := [Vector2(-w+0.017,-0.004),Vector2(w-0.017,-0.004),
		Vector2(w,-0.019),Vector2(w,-0.057),Vector2(w-0.012,-0.071),
		Vector2(-w+0.012,-0.071),Vector2(-w,-0.057),Vector2(-w,-0.019)]
	for j in 13:
		var x := (j/12.0-0.5)*(1.06+0.023*sin(2.4*n))
		var lift := 0.003*sin(7.4*x+1.3*n)
		for k in 8:
			var p: Vector2 = loop[k]
			var dye := top if k<2 else edge
			if k in [2,7]:
				dye = top.darkened(0.19)
			var point := Vector3(x,lift+p.y,at+p.x+0.002*sin(13.0*x+n))
			m._point(point,dye.lightened(0.026*sin(19.0*x+n)))
		if j > 0:
			m._row(8)
		if j == 0 or j == 12:
			var first := m.index-8
			for k in range(1,7):
				m.spool.add_index(first)
				m.spool.add_index(first+k if j == 0 else first+k+1)
				m.spool.add_index(first+k+1 if j == 0 else first+k)
	for line in 3:
		var path := []
		for j in 10:
			var x := -0.46 + 0.099*j
			path.append(Vector3(x,-0.003+0.003*sin(7.4*x+1.3*n),at+(line-1)*0.074+0.011*sin(x*8.0+n)))
		m.cord(path,[0.001,0.004,0.003,0.002],"bb763b" if line == 1 else "f4bd71",4)
	if n in [1,4]:
		var heart := Vector3(0.14*cos(2*n),-0.001,at+0.028)
		for radius: float in [0.036,0.069]:
			m.loop(heart,Vector3.RIGHT*radius,Vector3.BACK*(radius*0.39),0.003,"ac642e")


static func wood(m: LOOM, length: float) -> void:
	for i in 6:
		_board(m,length*((i+0.5)/6.0-0.5),length/6.0,i)


static func _weft(m: LOOM, across: bool, i: int, pitch: float, z_span: float) -> void:
	var count := 12 if across else 22
	var width := pitch*0.49
	var tint := Color(RUSH[(3*i+(1 if across else 0))%5])
	if across:
		tint = tint.darkened(0.14)
	for j in 2*count+1:
		var t := j/(2.0*count)
		var at := pitch*(i+0.5-(11.0 if across else 6.0))
		var bend := sin(t*PI*count) * (1.0 if i%2 == 0 else -1.0)
		var y := -0.011 + 0.009*bend*(1.0 if across else -1.0)
		for k in 3:
			var edge := at + width*(k-1)
			var p := Vector3((t-0.5)*1.05,y,edge) if across else Vector3(edge,y,(t-0.5)*z_span)
			p.y += 0.003 if k == 1 else -0.001
			m._point(p,tint.lightened(0.09) if k == 1 else tint.darkened(0.11))
		if j:
			m._stitch(m.index-6,m.index-5,3)
			m._stitch(m.index-5,m.index-4,3)


static func reeds(m: LOOM, length: float) -> void:
	for i in 22:
		_weft(m,true,i,length/22.0,length)
	for i in 12:
		_weft(m,false,i,1.05/12.0,length)
	# The mat is stretched across split stalks. The dark underside
	# also catches the light seen between the strips at grazing angles.
	for i in 13:
		var z := length*((i+0.5)/13.0-0.5)
		m.cord([Vector3(-0.52,-0.055,z),Vector3(0.52,-0.055,z)],[0.041],"976539",8)


static func selvedge(m: LOOM, length: float, style: int) -> void:
	for s: float in [-1.0,1.0]:
		var end := Vector3(s*0.468,0.003,-length*0.5)
		m.cord([end,end+Vector3.BACK*length],[0.013],"84432d")
		for j in 6:
			var p := end + Vector3.BACK*(j+0.5)*length/6.0
			for v: float in [-1.0,1.0]:
				var offset := 0.058*v
				var tail := 0.058*(-v if style == 0 else v)
				m.cord([p+Vector3(-s*0.043,-0.054,offset),p+Vector3(-s*0.042,0.004,offset),
					p+Vector3(0,0.021,0.5*(offset+tail)),p+Vector3(0.072*s,0.003,tail),
					p+Vector3(0.076*s,-0.079,tail),p+Vector3(0.021*s,-0.092,offset)],[0.011],THREAD[style],6)
			if style == 1:
				m.oval(p+Vector3(0,0.013,0),Vector3(0.029,0.012,0.047),"8f3828","e86a51",0.0,0.2,7)
				m.cord([p+Vector3(0,0.024,-0.01),p+Vector3(0.002,0.024,0.012)],[0.008],"ffda81",5)


static func peg(m: LOOM) -> void:
	m.cord([Vector3.DOWN*0.121,Vector3.UP*0.031],[0.055,0.043],"965835",10)
	m.oval(Vector3.UP*0.032,Vector3(0.046,0.011,0.046),"aa6b35","f9c478",0,0.13,10)
	m.loop(Vector3.UP*0.043,Vector3.RIGHT*0.023,Vector3.BACK*0.022,0.003,"ae662f")


static func knot(m: LOOM, style: int, turn: int) -> void:
	var shade: String = THREAD[style]
	if turn < 2:
		for j in 2:
			var angle := (turn*2+j)*0.019
			m.loop(Vector3.UP*(angle-0.039),Vector3.RIGHT*(0.056+0.002*turn),Vector3.BACK*0.056,0.011,shade)
		var q := Vector3((1-2*turn)*0.052,-0.014,0.034)
		m.cord([q,q+Vector3(0,-0.044,0.071),q+Vector3(0,-0.177,0.142),
				q+Vector3(-q.x,-0.233,0.164)],[0.01],shade)
	else:
		for s: float in [-1.0,1.0]:
			var base := Vector3(0,0.013,-0.067)
			m.loop(base+Vector3(0.055*s,0.025,-0.01),Vector3(0.056*s,0.021,0),Vector3.UP*0.034,0.011,shade)
			m.cord([base,base+Vector3(0.046*s,-0.009,-0.031),base+Vector3(0.099*s,-0.061,-0.066)],
					[0.014,0.012,0.006],shade)
		m.oval(Vector3(0,0.014,-0.067),Vector3(0.028,0.03,0.025),"893e29",shade,0.21,0.0,8)


static func cordon(m: LOOM) -> void:
	for s: float in [-1.0,1.0]:
		var foot := Vector3(s*0.462,0,0)
		m.cord([foot+Vector3.DOWN*0.032,foot+Vector3.UP*0.41],[0.028,0.021],"8e5327")
		m.oval(foot+Vector3.UP*0.411,Vector3(0.025,0.021,0.023),"bc7242","f6d573",0,0,7)
		m.leaf(foot+Vector3.UP*0.332,foot+Vector3(0.098*s,0.424,-0.016),
			Vector3(0.035,-s*0.034,0),Vector3.BACK*0.041,"95b248",1)
	m.cord([Vector3(-0.466,0.347,0),Vector3(-0.19,0.30,0),Vector3(0,0.287,0),
			Vector3(0.19,0.30,0),Vector3(0.466,0.347,0)],[0.015],"d89e42")
	for i in 5:
		var p := Vector3((i-2)*0.155,0.286+0.007*(i-2)*(i-2),0)
		m.leaf(p,p+Vector3(0.023,-0.11,0.017),Vector3.RIGHT*0.044,Vector3.BACK*0.028,
				"dd643c" if i%2 else "f4c452",0)
