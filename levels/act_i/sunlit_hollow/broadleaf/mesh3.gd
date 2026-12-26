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
func bell(p,scale_):
	var start=count
	for i in 17:
		var t=i/16.
		for j in 48:
			var a=j*TAU/48.
			var ridge=cos(6.*a)
			var r=(.011+.036*sin(t*2.35)+.028*pow(t,5.))*(1.+.068*ridge)
			var offset=Vector3(cos(a)*r,-t*.1+pow(t,5.)*(.017+.014*ridge),sin(a)*r)
			var c=Color("#7941bf").lerp(Color("#e8afff"),.33+.18*ridge+.42*t*t)
			vertex(p+offset*scale_,c,2.,t)
		if i: stitch(start+(i-1)*48,48)
	for j in 6:
		var d=Vector3(cos(j*TAU/6.),0,sin(j*TAU/6.))
		leaf(p+up*.004,d*.028-up*.023,d.cross(up)*.012,Color("#79a32b"))
		var end=p+(d*.017-up*(.103+.008*sin(j)))*scale_
		tube(p,end,.0017,Color("#fff4bf"))
		ball(end,Vector3(.004,.007,.004),Color("#ffbd1c"),6)
func tuft(broad):
	for i in (7 if broad else 12):
		var d=Vector3(cos(i*2.4),0,sin(i*2.4))
		var w=d.cross(up)
		var h=(.27 if broad else .14)*(.94+.33*sin(4.*i))
		var start=count
		for k in 17:
			var t=k/16.
			var width=(.03 if broad else .008)*(.45+.7*sin(t*PI))*(1.-pow(t,5.))
			var curl=(2.45+.96*sin(i*4.7)) if broad else (2.06+.78*sin(i*2.3))
			var mid=d*(.017+h*1.65*(1.-cos(t*curl))/curl)+up*h*1.94*sin(t*curl)/curl+w*h*.16*sin(t*t*4.3+i)
			var ribbon=w.rotated((d*sin(t*curl)+up*cos(t*curl)).normalized(),t*t*1.29*cos(float(i)))
			for j in 5:
				var x=j*.5-1.
				vertex(mid+ribbon*width*x+up*width*.28*absf(x),Color.WHITE,j*.25,t)
				if k and j:
					var a=count-7
					for id in [a,a+1,a+5,a+5,a+1,a+6]: st.add_index(id)
	return finish()

func blossom(p,sz,angle):
	var start=count
	var num=120
	var lean=Basis(Vector3(.41,0,-.91).normalized(),.066+.074*sin(angle))
	var length_scale=1.+.038*cos(angle)
	for i in 55:
		var t=minf(1.,min(i,54-i)/24.)
		var roll=clampf((i-24)/6.,0.,1.)*PI
		var inner=.5-.5*cos(roll)
		for j in num:
			var a=j*TAU/num
			var u=5.*a+angle+.14*sin(t*PI)+.08*sin(a*2.)
			var lobe=.5+.5*cos(u)
			var fan=lobe*(1.18-.18*lobe)
			var wave=.5+.5*sin(3.*a+angle)
			var cleft=1.-lobe
			var tip=pow(t,5.)
			var r=.011+.043*pow(sin(t*2.1),.58)+(.008*fan-.003*cleft)*sin(t*2.3)
			r+=(.011+(.012+.005*wave)*fan)*tip
			var y=-.127*t*length_scale+(.033*cleft+.004*sin(2.*a+angle))*pow(t,4.)
			y+=(.015+.006*wave)*pow(t,12.)*fan
			r-=inner*(.0048-.0036*tip)
			y+=inner*.005*tip
			r+=.00265*sin(roll)
			y+=.0004*sin(roll)
			var c=Color("#6839b8").lerp(Color("#d698ff"),.14+.49*fan+.24*t)
			c=c.lerp(Color("#ffe5f8"),.52*smoothstep(.942,1.,t))
			c=c.lerp(Color("#7732a8"),inner*(1.-.88*t))
			vertex(p+lean*Vector3(cos(a)*r,y,sin(a)*r)*sz,c,7.+cos(u)*.5,t)
		if i: stitch(start+(i-1)*num,num)
	ball(p,Vector3(.024,.016,.024)*sz,Color("#7caa35"))
	for j in 5:
		var d=Vector3(cos((j*TAU-angle)/5.),0,sin((j*TAU-angle)/5.))
		var base=count
		for k in 15:
			var t=.0001+.9998*k/14.
			var span=pow(sin(t*PI),.53)
			for b in 14:
				var phi=b*TAU/14.
				var x=cos(phi)*span
				var y=.010-.037*t*t+.002*x*x+.0046*sin(phi)*span
				var col=Color("#538617").lerp(Color("#bcdb38"),.34+.42*t+.16*sin(phi))
				vertex(p+lean*(d*(.005+.036*t)+up*y+d.cross(up)*.013*x)*sz,col,2.,t)
			if k:stitch(base+(k-1)*14,14)
		var end=p+lean*(d*.012-up*(.131*length_scale+.0048*sin(j)))*sz
		tube(p,end,.00157*sz,Color("#ffeb99"))
		ball(end,Vector3(.0044,.0057,.0044)*sz,Color("#ffbc26"),10)
func daisy(p,tilt,angle,idx):
	var n=6 if idx%3 else 5
	for k in n:
		var d=Vector3.FORWARD.rotated(up,k*TAU/n+angle+.045*sin(angle+k*4.6))
		var w=d.cross(up)
		var curl=.006*sin(angle+k*2.35)
		var reach=.043+.003*cos(k*4.3+angle)
		var start=count
		for i in 17:
			var t=.0001+.9998*i/16.
			var s=pow(sin(PI*t),.52)*(.66+.58*t)
			for b in 18:
				var theta=b*TAU/18.
				var x=s*cos(theta)
				var y=s*sin(theta)
				var h=.009*t+curl*t*t-.004*sin(t*PI)+.005*x*x+.00385*y+.0018*t*t*t+.003*x*t*sin(k*4.)
				var c=Color("#edb790").lerp(Color("#fffdf8"),t).darkened(.17*maxf(0.,-y))
				vertex(p+tilt*(d*(.005+reach*t)+w*x*(.0148+.0013*sin(k*4.+angle))+up*h),c,4.5+x*.46,t)
			if i: stitch(start+(i-1)*18,18)
	var start=count
	for i in 13:
		var theta=.001+(PI-.002)*i/12.
		for j in 24:
			var a=TAU*j/24.
			var r=.0142*sin(theta)
			vertex(p+tilt*Vector3(r*cos(a),.004-.0088*cos(theta),-r*sin(a)),Color("#f99b14"),2.,.5)
		if i:stitch(start+(i-1)*24,24)
	for k in 72:
		var v=Vector3.FORWARD.rotated(up,k*2.4)
		var r=sqrt(k/72.)
		var seed=Color("#fca414").lerp(Color("#ffdc42"),.47+.37*cos(k*4.1))
		ball(p+tilt*(up*(.0048+.0088*sqrt(1.-r*r))+v*.014*r),Vector3.ONE*(.00158+.00021*sin(k)),seed,6)

func arch(foot,p,side,view,angle):
	var start=count
	var h=(p-foot).y
	var swing=.132*cos(angle+.82)+.047*sin(angle*1.4)
	var a=foot+up*h*.8+side*(.074+.052*sin(angle))+view*swing
	var b=p+up*(.213+.048*sin(angle))+side*(.153+.045*sin(angle))+view*(swing-.096)
	var c=p+up*(.060+.016*cos(angle))+side*.022-view*.027
	var around=view
	for i in 41:
		var t=i/40.
		var q=1.-t
		var pt=foot*pow(q,4)+4.*a*t*pow(q,3)+6.*b*t*t*q*q+4.*c*t*t*t*q+p*pow(t,4)
		var normal=((a-foot)*pow(q,3)+3.*(b-a)*t*q*q+3.*(c-b)*t*t*q+(p-c)*pow(t,3)).normalized()
		around=around.slide(normal).normalized()
		var w=normal.cross(around)
		var r=.0086-.0024*t+.0017*smoothstep(.89,1.,t)
		for j in 14:
			var phi=j*TAU/14.
			var colour=Color("#598025").lerp(Color("#b9ce39"),.31+.39*t+.14*cos(3.*phi))
			vertex(pt+(around*cos(phi)+w*sin(phi))*r,colour,9.,t)
		if i:stitch(start+(i-1)*14,14)
	for j in 2:
		var base=count
		var f=view.rotated(up,(.69+.42*sin(angle))+(j*PI))
		var w=f.cross(up)
		var h2=h*(.43+.12*sin(j+angle))
		for i in 19:
			var t=.0001+.9998*i/18.
			var mid=foot+up*h2*(sin(1.94*t)) + f*(.17*t*t+.038*t)
			var width=.026*pow(sin(t*PI),.7)
			for k in 12:
				var phi=k*TAU/12.
				var ridge=absf(cos(phi))
				var col=Color("#3d721e").lerp(Color("#b8cb3b"),.13+.52*t+.23*ridge)
				vertex(mid+width*(w*cos(phi)+(up*t-f*(1.-t))*(.23*ridge+.09*sin(phi))),col,cos(phi),t)
			if i:stitch(base+(i-1)*12,12)

func stalk(base,p,r,seed_):
	var start=count
	for i in 19:
		var t=i/18.
		var bend=Vector3(.82,0,.48)*(.036+.012*cos(seed_))
		var centre=base.lerp(p,t)+bend*sin(t*PI)
		var n=(p-base+bend*PI*cos(t*PI)).normalized()
		var side=n.cross(Vector3.FORWARD).normalized()
		for j in 12:
			var w=j*TAU/12.
			vertex(centre+(side*cos(w)+n.cross(side)*sin(w))*r*(1.-.29*t),Color("#7fad29"),2.,t)
		if i: stitch(start+(i-1)*12,12)
func clover_pt(p,d,w,t,x,y,curl):
	var size=d.length()
	var cut=.155*t*t*exp(-8.8*x*x)
	var s=t-cut
	var h=.074*sin(s*PI)+(.312-.205*s)*(sqrt(x*x+.0036)-.06)-.102*x*x+.099*y
	h-=curl*(.148*pow(s,3.)+.024*x*t)
	h+=.048*sin(x*2.5+curl)*t-.042*pow(absf(x),3.)*s
	return p+d*s+w*x+d.cross(w).normalized()*(size*h)
func heart(p,d,c,curl):
	var start=count
	var w=up.cross(d).normalized()*d.length()*.657
	for k in 29:
		var t=.0001+.9998*k/28.
		var radius=pow(sin(PI*t),.51)*(.43+1.06*t)
		for j in 40:
			var phi=j*TAU/40.
			var x=cos(phi)*radius
			var y=sin(phi)*radius
			vertex(clover_pt(p,d,w,t,x,y,curl),c.darkened(.15*(1.-t)+.085*maxf(0.,-y)),12.+x,t-.155*t*t*exp(-8.8*x*x))
		if k:stitch(start+(k-1)*40,40)
	var u=.49
	return clover_pt(p,d,w,u,0.,pow(sin(PI*u),.51)*(.43+1.06*u),curl)

func rosette(origin,size,seed_):
	for k in 9:
		var a=seed_+2.4*k
		var out=Vector3(cos(a),0,sin(a))
		var w=up.cross(out)
		var rank=k/8.
		var character=sin(seed_*3.15)
		var bend=.119*character+2.13-1.32*rank+.21*sin(a*3.)
		var length_=size*(1.-.205*rank+.104*sin(a))
		var r=length_/bend
		var start=count
		for i in 23:
			var t=.0001+.9998*i/22.
			var b=.145+t*bend
			var centre=origin+r*(out*(cos(.145)-cos(b))+up*(sin(b)-sin(.145)))
			var axis=up*cos(b)+out*sin(b)
			var twist=.55*sin(a+1.3)*t*t
			var n=(up*sin(b)-out*cos(b)).rotated(axis,twist)
			var cross_=w.rotated(axis,twist)
			centre+=w*length_*.11*t*t*sin(a*2.)
			var span=pow(sin(PI*t),.55)*(.64+.54*t)
			for j in 18:
				var phi=j*TAU/18.
				var x=cos(phi)*span
				var h=.027*span*sin(phi)+.056*absf(x)-.037*x*x+.012*sin(7.*t+a)*x
				h-=.042*pow(t,6.)*(1.+.59*sin(a*3.))
				h+=.006*span*sin(10.*t+a)*pow(absf(x),3.)
				var colour=Color("#134429").lerp(Color("#9fb92e"),.098+.59*t+.143*rank+.059*cos(a+seed_))
				vertex(centre+length_*(cross_*(.146+.025*cos(a*1.7))*x+n*h),colour,16.+x,t)
			if i:stitch(start+(i-1)*18,18)
