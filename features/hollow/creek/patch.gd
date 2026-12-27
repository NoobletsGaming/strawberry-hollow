extends Node3D
## A thumbprint of soil in the runnel beside the crossing. The worn
## scale on one leaf is a trace of earlier visits, not an interaction.
const M := preload("res://features/hollow/moss/loom.gd")
var scales: MeshInstance3D
var wick: Node3D
var _t := 0.0


func setup() -> void:
	var m := M.new()
	m.oval(Vector3(0,-0.019,0),Vector3(0.435,0.062,0.389),"352d29","835638",0.06,0.71,19)
	# A low trickle from the edge of the shelf to the crown. Snag a
	# bright edge of water on a pair of smooth blue pebbles.
	m.cord([Vector3(0.12,0.015,-0.04),Vector3(0.33,0.016,-0.103),
		Vector3(0.42,0.011,-0.224),Vector3(0.66,0.003,-0.31),Vector3(0.753,0.003,-0.315)],
		[0.024,0.036,0.024,0.018,0.003],"77c5b6",8)
	for i in 23:
		var angle := TAU*float(i)/23.0
		var radial := Vector3(cos(angle),0,sin(angle))
		var foot := radial*(0.32+0.02*cos(angle*3.0))
		foot.z *= 0.93
		foot.y = 0.022
		if i%3:
			m.oval(foot,Vector3(0.063,0.039,0.051),"423329","998162",0.27*sin(angle),0.82,7)
		else:
			m.oval(foot,Vector3(0.093,0.074,0.065),"355143","a6b487",0.31*cos(angle),0.65,9)
	m.oval(Vector3(0.416,0.031,-0.13),Vector3(0.086,0.065,0.056),"414e50","84aca7",0.24,0.4,12)
	m.oval(Vector3(0.347,0.025,-0.225),Vector3(0.057,0.038,0.052),"42474f","89b1b5",-0.27,0.5,11)
	m.piece(self,"RiverClay")
	var tip := Vector3(-0.491,0.12,0.166)
	var root := Vector3(-0.145,0.033,0.105)
	m.leaf(root,tip,Vector3(0.014,0,0.131),Vector3.UP*0.043,"83a63d",1)
	for i in 5:
		var a := i*0.61
		var start := Vector3(0.31*cos(a),0.028,0.32*sin(a))
		m.leaf(start,start+Vector3(cos(a)*0.21,0.105+0.049*sin(a),sin(a)*0.21),
			Vector3(sin(a),0,-cos(a))*0.055,Vector3.UP*0.056,"96bf56",1)
	m.piece(self,"Pennywort")
	for i in 8:
		var p := tip.lerp(root,0.15+0.092*i)
		p.y += 0.015+0.045*sin(PI*(0.15+0.092*i))
		p.z += 0.013*sin(1.66*i)
		m.oval(p,Vector3(0.01,0.005,0.017),"b65f1e","ffda61",0.1,0.42,7)
	scales = m.piece(self,"AStrokeOfGold")
	scales.hide()
	m.oval(Vector3(0.345,0.055,-0.128),Vector3(0.025,0.003,0.008),"d9fae4","fffcd8",-0.2,0.65,8)
	m.oval(Vector3(0.395,0.039,-0.197),Vector3(0.034,0.004,0.009),"c3eee8","fffed7",-0.1,0.65,9)
	wick = m.piece(self,"AThreadOfWater")


func act(dt: float, visited: bool) -> void:
	_t += dt
	scales.visible = visited
	wick.position.x = sin(2.47*_t)*0.010
	wick.position.z = sin(2.47*_t+0.4)*0.006
	wick.position.y = sin(1.26*_t)*0.002
