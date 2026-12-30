extends RefCounted
var st
var count
var tier=0
var up=Vector3.UP
func begin():
	st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	count=0
func pt(p,col,u,t):
	st.set_color(col.srgb_to_linear())
	st.set_uv(Vector2(u,t))
	st.add_vertex(p)
	count+=1
func link_ring(prev,n):
	for i in n:
		var a=prev+i
		var b=prev+(i+1)%n
		for k in [a,a+n,b,b,a+n,b+n]:st.add_index(k)
func tube(points,radii,cols,side,n=8):
	n=[n,5,3][tier]
	var start=count
	for i in points.size():
		var aim=(points[mini(i+1,points.size()-1)]-points[maxi(0,i-1)]).normalized()
		side=side.slide(aim).normalized()
		var across=aim.cross(side)
		for k in n:
			var a=k*TAU/n
			pt(points[i]+radii[i]*(cos(a)*side+sin(a)*across),cols[i],2.,i/float(points.size()-1))
		if i:link_ring(start+(i-1)*n,n)
func finish():
	st.generate_normals()
	return st.commit()
func grow(kind):
	begin()
	var rng=RandomNumberGenerator.new()
	rng.seed=2743+kind*419
	var wood=Color("#614028")
	for j in 11:
		var angle=j*2.4+.87*kind+rng.randf_range(-.32,.32)
		var d=Vector3(sin(angle),0,cos(angle))
		var w=up.cross(d)
		var rank=sqrt(j/10.)
		var r=rank*(.454+.103*cos(j*1.7+kind))
		var h=.842-.416*pow(rank,2.25)+.096*sin(j*2.15)
		if kind==1:
			r*=1.3
			h=.61-.257*rank+.14*sin(angle*2.)
		elif kind==2:
			h=.736-.334*rank*rank+.068*sin(j*1.24)
			r*=.94
		h*=[1.12,.78,.94][kind]*(1.+.106*cos(2.*angle+kind))
		r*=[.87,1.19,1.05][kind]
		var tip=up*h+d*r+w*.069*cos(angle*3.)
		tip.x+=.13*h*[-1.,1.4,0.][kind]
		if kind==2:tip.x-=.117*rank
		tip+=w*rng.randf_range(-.117,.117)+up*rng.randf_range(-.055,.053)
		if kind==0 and tip.y>.73:
			tip.x+=.108*cos(angle)
			tip.y=.73+.78*(tip.y-.73)
		tip.y+=.17*sin(angle*2.+kind)
		var mid=up*h*.39+d*r*.41+w*rng.randf_range(-.08,.08)
		var elbow=mid.lerp(tip,.58)+w*rng.randf_range(-.061,.061)+d*.044
		tube([Vector3.ZERO,mid,elbow,tip],[.015,.009,.005,.0016],[wood,Color("#674126"),Color("#68542a"),Color("#59802c")],w)
		# Small lateral sprays grow from the upper internodes.
		if j%3!=2:
			var anchor=elbow.lerp(tip,.22+.17*sin(angle*3.))
			var reach=(d*.58+w*cos(4.*angle)+up*(.39+.32*sin(angle))).normalized()
			var bud=anchor+reach*(.116+.047*sin(j*5.))
			var joint=anchor.lerp(bud,.6)-up*.025
			tube([anchor,joint,bud],[.0037,.0022,.001],[wood,Color("#76532b"),Color("#78923b")],w)
			for m in 4:
				var axis=reach.rotated(up,(-.82 if m%2 else .72)+.12*m)
				var start=joint.lerp(bud,m/3.)
				var size=.096-.011*m
				blade(start,(axis+up*(.44*m-.52)).normalized(),size,.36*size,Color("#286832").lerp(Color("#92ae30"),m*.27),angle+m*1.8)
		for b in [-1,0,1]:
			if b!=0 and rng.randf()<.16:continue
			var foot=mid.lerp(elbow,rng.randf_range(.09,.72))
			var end=tip if b==0 else elbow.lerp(tip,rng.randf_range(-.28,.65))+w*rng.randf_range(.092,.213)*b+d*rng.randf_range(.03,.141)
			var knuckle=elbow if b==0 else foot.lerp(end,.5)+d*rng.randf_range(-.047,.05)-up*.028
			if b!=0:
				tube([foot,knuckle,end],[.005,.003,.0014],[wood,Color("#5e5727"),Color("#527329")],d)
			var leaves=rng.randi_range(8,11) if b==0 else rng.randi_range(5,9)
			var offset=angle+2.5*b+rng.randf_range(-1.,1.)
			for k in leaves:
				var a=k*2.4+offset+rng.randf_range(-.28,.28)
				var step_=k/float(leaves-1)
				var out=Vector3(sin(a),0,cos(a))
				var u=.21+.79*step_+.035*sin(6.28*step_+angle)*sin(PI*step_)+rng.randf_range(-.04,.04)*(1.-step_)
				var root=foot.lerp(knuckle,u*2.) if u<.5 else knuckle.lerp(end,2.*u-1.)
				var length_=(.179-.073*step_)*(.86+.24*sin(4.*a)+.09*sin(j*1.4))
				var dir=(out+d*.22+up*(-.61+step_*1.6+.43*sin(a*2.2))).normalized()
				var age=clampf(.44*step_+.48*end.y+.19*sin(a*1.7),.0,1.)
				var col=Color("#0e352e").lerp(Color("#346632"),smoothstep(0.,.75,age))
				col=col.lerp(Color("#a7b540"),smoothstep(.49,.99,age))
				col=col.lerp(Color("#ad7922"),.31*smoothstep(.75,1.,age)*maxf(0.,cos(a)))
				blade(root,dir,length_,length_*(1.+.12*cos(a*2.4))*[.417,.38,.456][kind],col,a)
	return finish()
func blade(p,d,l,width,c,a):
	var w=up.cross(d).normalized()
	var n=d.cross(w)
	var start=count
	if tier==2:
		# A folded silhouette with a raised midrib. The same UV and
		# branch shear as the near blade keep the wind continuous.
		for i in 4:
			var t=[.0001,.3125,.6775,.9999][i]
			var span=pow(sin(t*PI),.43)*(.64+.8*t)*1.111
			var across=w.rotated(d,.84*t*sin(a))
			for j in ([0] if i==0 or i==3 else [-1,0,1]):
				var x=span*j
				var y=span if j==0 else .0
				var h=.058*y+(.19+.068*sin(a))*absf(x)-.071*x*x+.032*x*sin(t*7.+a)+.106*sin(t*PI)-(.117+.101*sin(a*2.))*pow(t,4.)
				pt(p+l*(d*t+n*h)+across*x*width,c.darkened(.27*(1.-t)),x,t)
		for v in [0,1,2,0,2,3,1,4,2,2,4,5,2,5,3,3,5,6,4,7,5,5,7,6]:
			st.add_index(start+v)
		return
	var sections=[13,6][tier]
	var sides=[14,5][tier]
	for i in sections+1:
		var t=.0001+.9998*(.5-.5*cos(PI*i/sections))
		var span=pow(sin(t*PI),.43)*(.64+.8*t)*[1.,1.013,1.025][tier]
		var across=w.rotated(d,.84*t*sin(a))
		for j in sides:
			var phi=j*TAU/sides if tier==0 else PI*(1.-j*.25)
			var x=cos(phi)*span
			var y=sin(phi)*span
			var h=.058*y+(.19+.068*sin(a))*absf(x)-.071*x*x+.032*x*sin(t*7.+a)+.106*sin(t*PI)-(.117+.101*sin(a*2.))*pow(t,4.)
			pt(p+l*(d*t+n*h)+across*x*width,c.darkened(.27*(1.-t)),x,t)
		if i:
			if tier==0:link_ring(start+(i-1)*sides,sides)
			else:
				for j in sides-1:
					var k=start+(i-1)*sides+j
					for v in [k,k+sides,k+1,k+1,k+sides,k+sides+1]:st.add_index(v)
