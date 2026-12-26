extends RefCounted
# Closed longitudinal sections. Use one indexed surface per plant group.
var st=SurfaceTool.new()
var count=0
var rng=RandomNumberGenerator.new()
var up=Vector3.UP
func _init():
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv(Vector2.ZERO)
	rng.seed=1883

func point(p,col,flex):
	var c=col.srgb_to_linear()
	c.a=flex
	st.set_color(c)
	st.add_vertex(p)
	count+=1

func join_rings(start,n):
	for j in n:
		var a=start+j
		var b=start+(j+1)%n
		for index in [a,a+n,b,b,a+n,b+n]: st.add_index(index)

func finish():
	st.generate_normals()
	return st.commit()

func stem(a,b,r,col,flex):
	var axis=(b-a).normalized()
	var w=axis.cross(Vector3(.79,.12,.27)).normalized()
	var v=axis.cross(w)
	var start=count
	for k in 2:
		for j in 6:
			var u=TAU*j/6.
			point(a.lerp(b,k)+(w*cos(u)+v*sin(u))*r,col,flex[k])
	join_rings(start,6)

func oval(p,size,col,flex,n=10):
	var start=count
	for k in 7:
		var angle=PI*(.001+.998*k/6.)
		for j in n:
			var u=j*TAU/n
			var v=Vector3(sin(angle)*cos(u),-cos(angle),-sin(angle)*sin(u))
			point(p+size*v,col.darkened(.18*(1.-k/6.)),flex)
		if k: join_rings(start+(k-1)*n,n)

# Heart, spoon, leaf, and blade share a tapered edge and a gently pinched spine.
func blade(p,d,w,col,kind,flex,segments=8,n=10):
	var start=count
	var normal=d.cross(w).normalized()
	if normal.y<0.:
		w=-w
		normal=-normal
	var length_=d.length()
	var heart=kind==1
	var petal=kind==2
	var bow=[.19,.235,-.115,.105][kind]
	for i in segments+1:
		var t=.001+.998*i/segments
		var width=pow(sin(PI*t),.5 if petal or heart else .406)
		if kind==0:width*=.74+.51*t
		if petal or heart: width*=.53+.86*t
		for j in n:
			var theta=j*TAU/n
			var x=cos(theta)
			var y=sin(theta)
			var notch=.0
			if heart: notch=.24*pow(t,3.)*exp(-21.*x*x*width*width)
			var crease=(.13 if heart else .067)*absf(x)*width
			var thickness=(.094 if petal else .124)*width
			var pt=p+d*(t-notch)+w*x*width+normal*length_*(bow*sin(PI*t)+crease+thickness*y)
			var tint=col.darkened(.24*(1.-t)+.09*maxf(0.,-y)).lerp(Color("#fffab1"),(.065*t+.048*pow(absf(x),5.)) if not petal else .018)
			if not petal and absf(x)<.04 and y>.5: tint=tint.lightened(.075)
			if heart:
				tint=tint.lerp(Color("#c7e75b"),.19*pow(absf(x),3.))
			if petal:
				tint=tint.lerp(Color("#ffc467"),.52*pow(1.-t,2.))
			tint=tint.darkened(.23*maxf(0.,-y)+.095*absf(x))
			st.set_uv(Vector2(x,t) if not petal else Vector2.ZERO)
			point(pt,tint,flex)
		if i: join_rings(start+(i-1)*n,n)
	st.set_uv(Vector2.ZERO)

func clover(base,h,angle):
	var axis=Vector3(cos(angle),0,sin(angle))
	var tip=base+up*h+axis*h*.32
	stem(base-up*.03,tip,.004,Color("#82ae39"),[0.,.64])
	for j in 3:
		var dir_=axis.rotated(up,j*TAU/3.)
		var l=h*(.72+.15*sin(angle+j))
		var col=Color("#50ad47").lerp(Color("#a2d939"),rng.randf_range(.08,.75))
		blade(tip,(dir_+up*(.17+.22*sin(j+angle)))*l,dir_.cross(up)*l*.57,col,1,.64,14,16)

func flower(base,h,angle,col):
	var dir_=Vector3(cos(angle),0,sin(angle))
	var tip=base+up*h+dir_*h*.29
	stem(base-up*.03,tip,.0042,Color("#83ab37"),[0.,.88])
	for sign_ in [-1.,1.]:
		var out=dir_*sign_
		blade(base.lerp(tip,.32),out*.077+up*.04,out.cross(up)*.029,Color("#87bb38"),0,.36,5,8)
	var tilt=Basis(dir_,.52+.31*sin(4.*angle))
	var r=clampf(h*.29,.042,.077)
	var petals=7 if h>.17 else 6
	for i in petals:
		var a=angle+i*TAU/petals
		var out=Vector3(cos(a),0,sin(a))
		blade(tip+tilt*out*r*.09,tilt*(out+up*(.21+.115*sin(i*7.)))*r,tilt*out.cross(up)*r*.339,col,2,.88,7,10)
	oval(tip+up*r*.136,Vector3(.32,.24,.32)*r,Color("#ffaf18"),.88,12)

func frond(base,dir_,size):
	var last=base
	for i in range(1,10):
		var t=i/9.
		var p=base+size*(dir_*t+up*(1.55*t-1.18*t*t+.12*sin(dir_.z*5.)*t))
		stem(last,p,.0045,Color("#8ab63d"),[(i-1)*.09,i*.09])
		if i>=2:
			for side in [-1.,1.]:
				var length_=size*(.36-.24*t)
				var d=dir_.rotated(up,side*(1.23-.43*t))
				blade(p,(d+up*(.27-.38*t+.13*sin(dir_.x*4.+i)))*length_,d.cross(up)*size*.079,Color("#21623b").lerp(Color("#b4d645"),t*.76),3,i*.09,7,8)
		last=p
