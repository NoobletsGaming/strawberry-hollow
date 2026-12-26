extends RefCounted
var st=SurfaceTool.new()
var count=0
var up=Vector3.UP
func _init():
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
func vertex(p,c,u,v):
	st.set_color(c.srgb_to_linear())
	st.set_uv(Vector2(u,v))
	st.add_vertex(p)
	count+=1
func stitch(start,n):
	for j in n:
		var a=start+j
		var b=start+(j+1)%n
		for k in [a,a+n,b,b,a+n,b+n]: st.add_index(k)
func finish():
	st.generate_normals()
	return st.commit()
func tuft(broad,variant=0):
	var n=9 if broad else 13
	for i in n:
		var a=i*2.4+.22*sin(4.7*i+variant*2.3)+variant*.73
		var d=Vector3(cos(a)+.36,0,sin(a)-.15).normalized()
		var w=d.cross(up)
		var length_=(.413 if broad else .192)*(1.+.22*sin(i*4.17+variant*1.7))
		var arc
		var rank_=i/float(n-1)
		arc=1.54+1.93*rank_+.41*cos(i*3.5+variant*.81)
		length_*=.81+.21*sin(rank_*PI)-.16*rank_
		var p=d*(.007+.026*rank_)
		var hooked=(i in [3,5,7,9]) if broad else (i in [4,9,12])
		var rows=(27 if hooked else 15) if broad else (16 if hooked else 10)
		if hooked:length_*=1.11
		var cols=7 if broad else 3
		var previous=up
		for k in rows+1:
			var u0=k/float(rows)
			var t=1.-pow(1.-u0,1.45)
			var dt=t-(1.-pow(1.-(k-1.)/rows,1.45))
			var ang=.075+arc*pow(t,1.37)
			if hooked:
				var turn=smoothstep(.51,.997,t)
				ang=.075+(2.15+.25*sin(a))*pow(t,1.33)+(3.43+.49*cos(i*1.2))*turn*turn
			elif broad and i%3==1:ang+=1.42*pow(t,4.)
			var axis=up*cos(ang)+d*sin(ang)
			if k:p+=(previous+axis).normalized()*length_*dt
			previous=axis
			var across=w.rotated(axis,(.78 if hooked else 1.02)*t*sin(i*2.+t*1.7))
			var normal=across.cross(axis)
			var width=(.031 if broad else .0096)*(.29+.71*sin(PI*t*.87))*pow(1.-.99999*pow(t,7.),.34)
			if hooked:width*=1.-.28*smoothstep(.51,.91,t)
			for j in cols:
				var u=[0.,.052,.244,.5,.756,.948,1.][j] if broad else j*.5
				var x=2.*u-1.
				var roll=.30*x*x+.07*absf(x)-.15*pow(absf(x),12.)+.065*x*sin(t*6.+a)
				vertex(p+width*(across*x+normal*roll),Color.WHITE.darkened(.12+.10*cos(i*3.1)),u,t)
				if k and j:
					var q=count-cols-2
					for idx in [q,q+1,q+cols,q+cols,q+1,q+cols+1]:st.add_index(idx)
	return finish()

# Slender meadow sedges between the folded rosettes. Form an open fan of
# unequal blades with a shallow crease and lighter, translucent tips.
func sedge(style: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7965 + 17*style
	for blade in 31:
		var a := blade*2.39996 + rng.randf_range(-.2,.2)
		var direction := Vector3(cos(a),0,sin(a))
		var side := direction.cross(Vector3.UP)
		var spread := sqrt((blade+.36)/31.)
		var base := direction*spread*.064
		var length := rng.randf_range(.18,.43)*(.87+.28*sin(2.1*style+.8))*(1.15-.36*spread)
		var arc := (.025+.19*spread)*rng.randf_range(.57,1.4)
		var lean := Vector3(.025+sin(style)*.037,0,.035*cos(style))
		var width := rng.randf_range(.0013,.0042)
		var dye := Color.WHITE.darkened(rng.randf_range(.0,.24))
		for j in 7:
			var t := j/6.
			var axis := side.rotated(Vector3.UP,.46*sin(t*3.+a))
			var center := base + t*(Vector3.UP*length+lean) + direction*arc*t*t
			center.y -= arc*(.39+.19*cos(a))*t*t*t
			var radius := width*(1.-.983*t*t)
			for k in 3:
				var pos := center+axis*radius*(k-1.)
				if k==1:pos+=direction*.48*radius
				vertex(pos,dye,k*.5,t)
				if j and k:
					var i=count-5
					for idx in [i,i+1,i+3,i+3,i+1,i+4]:st.add_index(idx)
	return finish()
