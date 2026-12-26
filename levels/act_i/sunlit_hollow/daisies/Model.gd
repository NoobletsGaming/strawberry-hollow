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
func tube(a,b,r,c):
	var d=(b-a).normalized()
	var w=d.cross(Vector3(.431,.17,.91)).normalized()
	var v=d.cross(w)
	var start=count
	for k in 2:
		for j in 8:
			var t=j*TAU/8.
			vertex(a.lerp(b,k)+(w*cos(t)+v*sin(t))*r,c,2.,.5)
	stitch(start,8)
func ball(p,size,c,n=12,fruit=false):
	var start=count
	for k in n+1:
		var t=PI*(.0001+.9998*k/n)
		for j in n:
			var a=j*TAU/n
			var radius=sin(t)*(1.-.31*cos(t) if fruit else 1.)
			vertex(p+Vector3(radius*cos(a),-cos(t),-radius*sin(a))*size,c.darkened(.23*(1.-float(k)/n)),2.,k/float(n))
		if k: stitch(start+(k-1)*n,n)
func daisy(p,tilt,angle,idx,tier):
	var rows=[16,7,4][tier]
	var cols=[18,6,4][tier]
	var lat=[12,5,2][tier]
	var lon=[24,10,7][tier]
	var n=7
	for k in n:
		var d=Vector3.FORWARD.rotated(up,k*TAU/n+angle+.026*sin(angle+k*4.6))
		var w=d.cross(up)
		var curl=.0034*sin(angle+k*2.35+idx*.41)
		var reach=.046+.0024*cos(k*4.3+angle)
		var start=count
		for i in rows+1:
			var t=.0001+.9998*float(i)/rows
			var s=pow(sin(PI*t),.43)*(.63+.81*t)
			for b in (2 if tier==2 else cols):
				var theta=(PI*(1-b) if tier==2 else b*TAU/cols)
				var x=s*cos(theta)
				var y=s*sin(theta)
				var h=.0095*t+curl*t*t-.0034*sin(t*PI)+.0035*x*x+.0055*y+.0013*t*t*t+.0022*x*t*sin(k*4.)
				var c=Color("#edb790").lerp(Color("#fffdf8"),t).darkened(.17*maxf(0.,-y))
				vertex(p+tilt*(d*(.005+reach*t)+w*x*(.0176+.00085*sin(k*4.+angle))+up*h),c,4.5+x*.46,t)
			if i and tier==2:
				var offset=start+2*i
				for z in [offset-2,offset,offset-1,offset-1,offset,offset+1]:st.add_index(z)
			elif i:stitch(start+(i-1)*cols,cols)
	var start=count
	for i in lat+1:
		var theta=.001+(PI-.002)*float(i)/lat
		for j in lon:
			var a=TAU*j/lon
			var r=.0142*sin(theta)
			vertex(p+tilt*Vector3(r*cos(a),.004-.0088*cos(theta),-r*sin(a)),(Color("#f99b14") if tier==0 else Color("#ffb72b")),2.,.5)
		if i:stitch(start+(i-1)*lon,lon)
	if tier>0:return
	for k in 72:
		var v=Vector3.FORWARD.rotated(up,k*2.4)
		var r=sqrt(k/72.)
		var seed=Color("#fca414").lerp(Color("#ffdc42"),.47+.37*cos(k*4.1))
		ball(p+tilt*(up*(.0048+.0088*sqrt(1.-r*r))+v*.014*r),Vector3.ONE*(.00158+.00021*sin(k)),seed,6)
