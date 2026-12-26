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
func leaf(p,d,w,c,kind=0):
	var normal=d.cross(w).normalized()
	if normal.y<0:
		normal=-normal
		w=-w
	var start=count
	var steps=18 if kind==1 else 9
	var n=24 if kind==1 else 12
	for i in steps+1:
		var t=.0001+.9998*i/steps
		var broad=pow(sin(PI*t),.51)*(.52+.89*t)
		for j in n:
			var a=TAU*j/n
			var x=cos(a)*broad
			var y=sin(a)
			var h=.09*sin(t*PI)+.133*absf(x)+.044*broad*y
			if kind==2: h=-.12*sin(t*PI)+.107*absf(x)+.078*broad*y
			var cut=.162*pow(t,4.)*exp(-26.*x*x) if kind==1 else 0.
			var col=c.darkened(.235*(1.-t)+.12*maxf(0.,-y))
			vertex(p+d*(t-cut)+w*x+normal*d.length()*h,col,x,t)
		if i: stitch(start+(i-1)*n,n)
func shape(t,a):
	var r=.068*sin(t)*(1.-.245*cos(t))*(1.+.018*cos(5.*a+.4)*sin(t))
	return Vector3(r*cos(a),-.075*cos(t)-.008*pow(maxf(0.,-cos(t)),13.),-r*sin(a))
func outward(t,a):
	return (shape(t,a+.001)-shape(t,a-.001)).cross(shape(t+.001,a)-shape(t-.001,a)).normalized()
func berry(j,base,rot,scale_):
	var spots=[]
	var rng=RandomNumberGenerator.new()
	rng.seed=372+j
	for row in 7:
		var n=[4,7,9,11,13,14,13,10][row]
		for k in n:
			var t=.38+row*.313+rng.randf_range(-.038,.038)
			var a=(k+.47*(row%2)+rng.randf_range(-.089,.089))*TAU/n+.13*row
			spots.append(Vector2(t,a))
	var rings=91
	var cols=148
	var start=count
	for k in rings+1:
		var t=.0001+(PI-.0002)*k/rings
		var near_spots=[]
		for spot in spots:
			if absf(t-spot.x)<.32:near_spots.append(spot)
		for i in cols:
			var a=i*TAU/cols
			var pos=shape(t,a)
			var q=16.
			for spot in near_spots:
				var dx=wrapf(a-spot.y,-PI,PI)*sin(t)*(1.-.245*cos(t))/.092
				var dy=(t-spot.x)/.111
				q=minf(q,dx*dx+dy*dy)
			var well=exp(-q)
			pos+=outward(t,a)*(-.00285*well+.00046*exp(-.74*q)*q)
			var blush=sin(t)*(.048*sin(3.*a+1.7*t+j)+.021*cos(6.*a-3.*t)+.012*sin(11.*a+5.*t))
			var height_=.5-.5*cos(t)+blush
			var tint=[Color("#8c031c"),Color("#ea3242"),Color("#ba081a")][j]
			tint=tint.lerp([Color("#e5122b"),Color("#ff7952"),Color("#ff3822")][j],smoothstep(.02,.64,height_))
			var shoulder=[Color("#ff4a29"),Color("#ffe29a"),Color("#ff8a41")][j]
			tint=tint.lerp(shoulder,smoothstep([.58,.42,.57][j],1.,height_)*[.66,1.,.60][j])
			tint=tint.darkened(.14*smoothstep(.885,1.,height_))
			vertex(base+rot*pos*scale_,tint.darkened(.137*well),3.+well,t/PI)
		if k:stitch(start+(k-1)*cols,cols)
	for spot in spots:
		var pos=shape(spot.x,spot.y)
		var n=outward(spot.x,spot.y)
		var tangent=(shape(spot.x+.001,spot.y)-pos).normalized().rotated(n,rng.randf_range(-.21,.21))
		var lateral=tangent.cross(n)
		var centre=pos-n*.00193
		var offset=count
		for k in 9:
			var h=.0001+3.14139*k/8.
			var r=sin(h)*(1.+.18*cos(h))
			for m in 10:
				var angle=m*TAU/10.
				var pt=centre-tangent*.00326*cos(h)+r*(lateral*.00183*cos(angle)-n*.00145*sin(angle))
				vertex(base+rot*pt*scale_,[Color("#ffb74a"),Color("#efbc60"),Color("#ffcc58")][j].lerp(Color("#fff29c"),.34*k/8.),5.,k/8.)
			if k:stitch(offset+(k-1)*10,10)
	var crown=base+rot*up*.068*scale_
	for i in [7,5,6][j]:sepal(j,i,base,rot,scale_)
	ball(crown,Vector3(.011,.006,.011)*scale_,Color("#5c9524"),14)
	var joint=crown+Vector3(.008,.047,-.079)
	var bend=Vector3(.019*cos(1.9*j+2.7),.027,-.001)
	var stem_start=count
	var cross_axis=Vector3.RIGHT
	for k in 17:
		var u=k/16.
		var point=crown.lerp(joint,u)+bend*sin(u*PI)
		var tangent=(joint-crown+bend*PI*cos(u*PI)).normalized()
		cross_axis=cross_axis.slide(tangent).normalized()
		for m in 12:
			var theta=m*TAU/12.
			vertex(point+cross_axis.rotated(tangent,theta)*(.0053-.0013*u),Color("#88aa33").lerp(Color("#4f8325"),u),2.,u)
		if k:stitch(stem_start+(k-1)*12,12)
	ball(joint,Vector3.ONE*.0049,Color("#4f8325"),10)
	tube(joint,base+Vector3(.025,-.166,-.23),.004,Color("#538327"))
	for i in 3:
		var d=Vector3.RIGHT.rotated(up,[-.12,1.68,3.31][i]+.24*sin(3.*j+i))
		leaf(joint,d*(.093+.014*sin(i+j))+up*(.049+.019*cos(i*4.+j)),d.cross(up)*.042,Color("#458223"))
func sepal(j,i,base,rot,scale_):
	var total=[7,5,6][j]
	var a=(i+.07*sin(i*2.46+j))*TAU/total+.28*j+.16
	var d=Vector3.RIGHT.rotated(up,a)
	var side=d.cross(up)
	var phase_=i*2.39+j*1.6
	var radius=.060+.009*sin(phase_)+.004*cos(4.*a)
	var width=.021+.004*cos(phase_+1.)
	var curl=[.012,.018,.010][j]+.011*cos(phase_*1.4)
	var start=count
	var rings=18
	var cols=12
	for k in rings+1:
		var t=.0001+.9998*k/rings
		var reach=radius*(t+.066*sin(t*PI))
		var height_=.068+.007*sin(t*PI)-.030*pow(reach/.071,3.)+curl*pow(t,4.)
		var axis=d*reach+up*height_+side*.009*sin(phase_)*t*t
		var across=side.rotated(d,t*.39*sin(phase_))
		var span=pow(sin(PI*t),.65)*(1.13-.28*t)*(1.+.045*sin(14.*t+phase_))
		for m in cols:
			var theta=TAU*m/cols
			var x=cos(theta)
			var ridge=.0044*absf(x)+.0019*sin(theta)+.0009*sin(t*8.+phase_)*x
			var pt=axis+span*(across*width*x+up*ridge)
			var c=Color("#205826").lerp(Color("#95bd36"),.23+.18*cos(phase_)+.56*t)
			vertex(base+rot*pt*scale_,c.darkened(.15*maxf(0.,-sin(theta))),x*span,t)
		if k:stitch(start+(k-1)*cols,cols)

func build():
	for j in 3:
		berry(j,[Vector3(-.017,.001,-.009),Vector3(.117,-.032,-.067),Vector3(.218,.046,-.136)][j],Basis(Vector3.FORWARD,[.14,-.22,.28][j]),[1.,.84,.91][j])
	return finish()
