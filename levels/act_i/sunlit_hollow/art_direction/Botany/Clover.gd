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
var tier=0
func stalk(base,p,r,seed_):
	st.set_uv2(Vector2(base.y,p.y))
	var start=count
	var steps=[18,7,3][tier]
	var sides=[12,6,3][tier]
	for i in steps+1:
		var t=float(i)/steps
		var bend=Vector3(.82,0,.48).rotated(up,.82*sin(seed_))*(.036+.012*cos(seed_))
		var centre=base.lerp(p,t)+bend*sin(t*PI)
		var n=(p-base+bend*PI*cos(t*PI)).normalized()
		var side=n.cross(Vector3.FORWARD).normalized()
		for j in sides:
			var w=j*TAU/sides
			vertex(centre+(side*cos(w)+n.cross(side)*sin(w))*r*(1.-.29*t),Color("#7fad29"),2.,t)
		if i: stitch(start+(i-1)*sides,sides)
func clover_pt(p,d,w,t,x,y,curl):
	var size=d.length()
	var cut=.155*t*t*exp(-8.8*x*x)
	var s=t-cut
	var h=.074*sin(s*PI)+(.326-.193*s)*(sqrt(x*x+.0036)-.06)-.102*x*x+.036*y
	h-=curl*(.148*pow(s,3.)+.024*x*t)
	h+=.043*sin(x*2.5+curl)*t-.025*pow(absf(x),3.)*s
	h+=.012*cos(21.*s+2.*curl+x)*x*x
	return p+d*s+w*x+d.cross(w).normalized()*(size*h)
func heart(p,d,c,curl):
	var start=count
	var w=up.cross(d).normalized()*d.length()*.698
	var rows=[28,15,9][tier]
	var cols=[40,18,10][tier]
	for k in rows+1:
		var t=.0001+.9998*float(k)/rows
		var radius=pow(sin(PI*t),.51)*(.43+1.06*t)
		for j in cols:
			var phi=j*TAU/cols
			var x=cos(phi)*radius
			var y=sin(phi)*radius
			vertex(clover_pt(p,d,w,t,x,y,curl),c.darkened(.15*(1.-t)+.085*maxf(0.,-y)),12.+x,t-.155*t*t*exp(-8.8*x*x))
		if k:stitch(start+(k-1)*cols,cols)
	var u=.49
	return clover_pt(p,d,w,u,0.,pow(sin(PI*u),.51)*(.43+1.06*u),curl)
