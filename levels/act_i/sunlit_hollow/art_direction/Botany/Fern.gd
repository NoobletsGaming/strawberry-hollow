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
func fern(style=0):
	begin()
	for j in 8: frond(j,style)
	curl([.21,.53,.08][style])
	return finish()
func frond(j,style):
	var a=j*2.4+.34+.31*sin(j*1.74+style)
	var reach=Vector3(sin(a),0.,cos(a))
	var side=up.cross(reach)
	var bend=[0.,-.29,.18][style]+2.42-.188*j+.25*sin(j*2.68+style)
	var length_=(.525-.014*j+.042*sin(j*2.))*(1.+.18*sin(style*2.+a*2.)+.07*cos(a*4.7))
	var points=[]
	var radii=[]
	var cols=[]
	for i in 41:
		var t=i/40.
		var b=t*bend+.12
		var p=(reach*(cos(.12)-cos(b))+up*(sin(b)-sin(.12)))*length_/bend
		p+=side*length_*.19*sin(a*4.)*t*t
		points.append(p)
		radii.append(.0068*(1.-.86*t))
		cols.append(Color("#538327").lerp(Color("#c1d43d"),t))
		if i<8 or i%3!=2:continue
		var axis=reach*sin(b)+up*cos(b)
		var n=axis.cross(side).rotated(axis,.58*t*sin(a*4.1+t*3.))
		var size=.094*pow(sin(PI*(t-.04)),.68)
		var c=Color("#103e30").lerp(Color("#adc847"),clampf(.04+t*.56+.19*sin(a+style)+.17*j/7.,0.,1.))
		for sign_ in [-1,1]:
			var wave=sin(a*5.+i*1.4+sign_)
			var d=(n.cross(axis)*sign_+axis*(.51+.48*t+.12*wave)+n*(.28+.12*wave)).normalized()
			var branch=p.lerp(points[i-1],.33 if sign_<0 else .045)
			blade(branch,d,n,size*(1.+.08*wave),.023*(1.-.42*t)*(.91+.18*cos(a*2.)),c)
	if tier>0:
		var skip=2 if tier==1 else 5
		var idx=range(0,41,skip)
		tube(idx.map(func(i):return points[i]),idx.map(func(i):return radii[i]),idx.map(func(i):return cols[i]),side)
	else:tube(points,radii,cols,side)
	blade(points[-1],(points[-1]-points[-2]).normalized(),(points[-1]-points[-2]).normalized().cross(side),.041,.012,Color("#94b838"))
func blade(p,d,n,l,w,c):
	var start=count
	var y=n.slide(d).normalized()
	var side=y.cross(d)
	var sections=[11,4,3][tier]
	var sides=[10,6,3][tier]
	for i in sections+1:
		var t=.0001+.9998*(.5-.5*cos(PI*i/sections))
		var span=pow(sin(t*PI),.43)*(.54+.85*t)*[1.,1.035,1.065][tier]
		for j in sides:
			var phi=j*TAU/sides if tier<2 else PI*(1.-j*.5)
			var x=cos(phi)*span*(1.+.056*sin(t*15.+d.x*2.))
			var h=w*(.302*sin(phi)*span+.312*absf(x)-.16*x*x)+l*(.096*sin(PI*t)-.067*pow(t,4.)+.037*x*t*sin(d.z*7.))
			pt(p+d*t*l+side*w*x+y*h,c.darkened(.18*(1.-t)),x,t)
		if i:
			if tier<2:link_ring(start+(i-1)*sides,sides)
			else:
				for j in 2:
					var k=start+(i-1)*3+j
					for v in [k,k+3,k+1,k+1,k+3,k+4]:st.add_index(v)
func curl(opening):
	for j in 2:
		var stage=opening if j==0 else pow(opening,1.65)*.74
		var pts=[]
		var cols=[]
		var radii=[]
		var d=Vector3(1.,0.,.065).normalized()*(1 if j==0 else -1)
		var scale_=[1.,.72][j]
		var origin=Vector3(-.065 if j==0 else .135,0.,.048 if j==0 else -.04)
		for k in 31:
			var f=k/30.
			pts.append(up*.321*f+origin*sin(f*1.57)+d*.025*sin(f*PI))
			radii.append(.007+.002*f*f)
			cols.append(Color("#548527").lerp(Color("#76ab24"),f))
		var theta=0.
		for k in 100:
			var t=k/99.
			var radius=.042-.032*t
			var ds=.196/100.
			theta+=ds/(radius+.004*stage)*smoothstep(.47*stage,.47*stage+.09,t)
			pts.append(pts[-1]+(up*cos(theta)+d*sin(theta))*ds)
			radii.append((.0077-.0035*t)*(.08 if k==99 else 1.))
			cols.append(Color("#76ab24").lerp(Color("#78a720"),t))
		for i in pts.size():pts[i]*=scale_
		var ids=range(0,pts.size(),[1,3,7][tier])
		tube(ids.map(func(i):return pts[i]),ids.map(func(i):return radii[i]*scale_),ids.map(func(i):return cols[i]),Vector3.BACK,12)
		if tier==2:continue
		for k in [21,23,25,27,29,32,38,44,49,55,61,66,73,81,87]:
			var aim=(pts[k+1]-pts[k-1]).normalized()
			var outside=aim.cross(Vector3.BACK)*(1. if j else -1.)
			var release=1.-smoothstep(24.+43.*stage,44.+43.*stage,float(k))
			var size=scale_*(.015+.028*release)
			for side in [-1.,1.]:
				var wave=sin(k*1.61+j+side*1.5)
				var radial=(outside*(.44+.33*wave)+Vector3.BACK*side).normalized()
				var tip=(aim*(1.-release*.65+.17*wave)+radial*(.45+.60*release)).normalized()
				var tint=Color("#448222").lerp(Color("#c0d840"),.28+.49*k/90.+.095*side)
				blade(pts[k]+radial*.004*scale_+aim*.002*side,tip,radial,size*(.88+.17*wave),(.0059+.0028*release)*scale_,tint)
