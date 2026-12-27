extends RefCounted
var st=SurfaceTool.new()
var count=0
var lod=0
var tree_id=0
var up=Vector3.UP
var rnd=RandomNumberGenerator.new()
var clumps=[]
var style
var near_tree
func put(p,c,u,v):
	st.set_color(c.srgb_to_linear())
	st.set_uv(Vector2(u,v))
	st.add_vertex(lean_tree(tree_id,p) if tree_id>=2 else p)
	count+=1
func link(a,b,c,d):
	for idx in [a,b,c,a,c,d]:st.add_index(idx)
func stem(p,q,r,w):
	if lod==2 and r<.019:return
	var sides=[7,4,3][lod]
	var dir=(q-p).normalized()
	var side=dir.cross(Vector3(.32,.4,.87)).normalized()
	var start=count
	for i in 2:
		for j in sides:
			var v=side.rotated(dir,j*TAU/sides)
			put((p+v*r if i==0 else q+v*w),Color("#774322").lerp(Color("#b68542"),.35+.25*v.y),2.,.5)
	for j in sides:
		var a=start+j
		var b=start+(j+1)%sides
		link(a,a+sides,b+sides,b)
func make(index,x,f,elbow,bend,tip,fork,end,slices=null):
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	tree_id=index
	style=index%3
	near_tree=index<2
	rnd.seed=6231+index*49
	var spread=[1.05,.74,1.14][style]
	var rise=[.74,1.22,.83][style]
	var top=tip
	var outer=end+up*1.53+x*.24
	var inner=fork+x*.48+up*1.53
	for h in 4:
		var hub=[top,outer,inner,bend+up*1.25-x*.23][h]
		var reach=[1.68,1.25,.86,1.49][h]*spread
		for k in [11,8,4,6][h]:
			if slices and slices.batch_due():await slices.next_batch
			var a=k*2.4+h*1.32+index*.57
			var out=Vector3(sin(a),0,cos(a))
			var bias=[-x*.24,x*.22,-f*.18,-x*.58][h]
			if style==2:bias+=f*.44
			var u=.17+.105*k+.105*sin(k*3.6)
			var root=hub-up*u
			if h==0:root=hub.lerp(bend+up*1.25-x*.23,u/2.45)
			if h==1:root=hub.lerp(end,u/1.53)
			if h==3:root=hub.lerp(bend,u/1.25)
			if h==2:root=hub.lerp(fork+x*.49+up*.72,.21+.14*k)
			var radius=reach*rnd.randf_range(.66,1.13) if k else .13
			var dst=hub+(out+bias)*radius+up*(rise*(.79-.76*radius/reach)+.26*sin(3.73*k)-(.64 if h==1 else 0.))
			if h==1 and k==1:dst=end+Vector3(-.72,.33,.43)
			if k==0:root=hub
			if h==0:dst.y-=.08*k
			if h==1:dst.y-=.095*cos(k*3.4)
			if h==1 and k==1:dst+=Vector3(-.076,-.193,.07)
			var joint=root.lerp(dst,.49)+up*(.096+.129*sin(k*1.83))+out.cross(up)*.187
			var knee=root.lerp(joint,.47)+out*.07-up*.049
			sweep_limb([root,knee,joint,dst],[.071,.05,.036,.011])
			bunch(dst,rnd.randf_range(.86,1.15)*[1.14,.94,.86,.96][h],a,h)
			if k%3==0 or (h==0 and k%2==1):
				var subtip=joint+up*(.08+.19*cos(a))+out.cross(up)*.35
				stem(joint,subtip,.025,.009)
				bunch(subtip,.69,a+.41,h)
	for i in 3:
		if slices and slices.batch_due():await slices.next_batch
		var start=top.lerp(bend+up*1.25-x*.23,.38+.184*i)
		var ray=x.rotated(up,i*2.4+.32*index)
		var knee=start+ray*.43+up*.36
		var cap=knee+ray*.52+up*.14
		stem(start,knee,.049,.024)
		stem(knee,cap,.027,.009)
		bunch(cap,.78,i*2.4,0)
	# Link the edges of neighbouring sprays, keeping open sky between separate boughs.
	var joins=[]
	for b in clumps:
		if slices and slices.batch_due():await slices.next_batch
		var closest=1.93
		var target=null
		for c in clumps:
			var dist=b[0].distance_to(c[0])
			if dist<.97 or dist>=closest or absf(c[0].y-b[0].y)>1.38:continue
			closest=dist
			target=c
		if target==null:continue
		var delta=target[0]-b[0]
		var foot=b[0]
		var bud=foot+delta*.48+up*(.17*sin(b[2]*3.2)-.115)
		var allowed=true
		for c in clumps:
			if bud.distance_to(c[0])<.46:allowed=false
		for pt in joins:
			if bud.distance_to(pt)<.77:allowed=false
		if not allowed:continue
		joins.append(bud)
		var joint=foot.lerp(bud,.46)+up*.09
		stem(foot,joint,.018,.011)
		stem(joint,bud,.011,.005)
		fringe(bud,clampf(closest*.396,.45,.72),b[2]+.82,b[3],true)
	if index>=2:await lower_limbs(index,elbow,bend,fork,x,f,slices)
	if slices and slices.batch_due():await slices.next_batch
	return done()
func done():
	st.generate_normals()
	return st.commit()
func bunch(p,s,angle,h):
	clumps.append([p,s,angle,h])
	fringe(p,s,angle,h,false)
func fringe(p,s,angle,h,small):
	var shoots=5 if small else (10 if near_tree else 8)
	var young=rnd.randf_range(-.13,.13)
	for i in shoots:
		var a=angle+i*2.4+rnd.randf_range(-.16,.16)
		var out=Vector3(sin(a),0,cos(a))
		var r=sqrt(i/float(shoots))
		var side=out.cross(up)
		var fan=.77+.116*sin(3.*a+angle)+.056*cos(5.*a)
		var tip=p+s*(out*r*fan+up*(.48-.72*r*r+.118*r*cos(a*2.+h)+rnd.randf_range(-.085,.085)))
		var mid=p.lerp(tip,.55)+s*(up*.084+side*.053*sin(i*2.2))
		stem(p,mid,.014*s,.008*s)
		stem(mid,tip,.009*s,.003*s)
		var n=6 if small else (8 if near_tree else 7)
		for k in n:
			var t=k/float(n-1)
			var u=.23+.77*t
			var q=p.lerp(mid,2.*u) if u<.5 else mid.lerp(tip,2.*u-1.)
			var twist=(1. if k%2 else -1.)*(1.34-.72*t)+rnd.randf_range(-.45,.45)
			var dir=(out.rotated(up,twist)+up*(.46-.96*r+.22*t+rnd.randf_range(-.29,.29))).normalized()
			var new_leaf=smoothstep(.5,1.,t)
			var vigor=1.+.137*sin(angle*3.35+2.1*i)+.079*cos(6.*p.z+3.*p.y)
			var l=s*rnd.randf_range(.286,.418)*vigor*(1.03+.09*sin(PI*t)-.475*new_leaf)
			var broad=1.+.105*cos(4.5*a+k)-.103*new_leaf
			var age=clampf(.24+.38*t+.26*(1.-r)+young+.094*sin(a+k)+.076*new_leaf+.069*sin(p.x*1.6+p.y+p.z),0.,1.)
			var c=Color("#0c442e").lerp(Color("#629231"),smoothstep(.08,.79,age)).lerp(Color("#a3b92e"),smoothstep(.62,.98,age))
			var w=dir.cross(up).normalized().rotated(dir,.52*cos(a*4.+k))
			var normal=w.cross(dir).normalized()
			var rows=(10 if l>.245 else 7) if near_tree else 5
			var cols=5 if near_tree and l>.223 else 3
			if lod>0:
				rows=4 if lod==1 else 3
				cols=3
				if lod==2:broad*=1.065
			var base=count
			for row in rows+1:
				var v=.0001+.9998*(.5-.5*cos(PI*row/rows))
				var width=broad*.424*pow(sin(PI*v),.399)*(.59+.76*v)
				var across=w.rotated(dir,.39*v*sin(a*2.+k))
				for col in cols:
					var x=[-1.,-.76,0.,.76,1.][col] if cols==5 else col-1.
					var roll=(.23*x*x+.07*absf(x)-.126*pow(absf(x),9.))*(1.-smoothstep(.74,.999,v))
					var lift=.116*sin(PI*v)-(.092+.065*sin(a+k)-.083*new_leaf)*v*v*v+width*roll
					put(q+l*(dir*v+across*width*x+normal*lift),c.darkened(.21*(1.-v)),x,v)
					if row and col:
						var b=count-cols-2
						link(b,b+cols,b+cols+1,b+1)

func lower_limbs(index,elbow,bend,fork,x,f,slices=null):
	var side=Vector3(.908,0,.419)*(1. if index%2 else -1.)
	for j in 4:
		var base=elbow.lerp(bend,.18+.26*j)
		if j==2:base=fork
		var out=side.rotated(up,[.21,-1.02,1.31,2.79][j]+.24*sin(index*4.+j))
		var reach=[1.46,1.98,1.16,1.57][j]*(.94+.19*sin(index+j*2.))
		var mid=base+out*reach*.43+up*(.35+.14*j)
		var wrist=mid+out*reach*.37+up*.09+out.cross(up)*.18
		var tip=wrist+out*reach*.2+up*.24
		sweep_limb([base,mid,wrist,tip],[.134,.084,.049,.014])
		for k in 4:
			if slices and slices.batch_due():await slices.next_batch
			var a=2.4*k+index*.75+j
			var anchor=mid if k==1 else (wrist if k%2 else tip)
			var shoot=anchor+out.rotated(up,a)*(.42+.12*cos(j+a))+up*(.21+.27*sin(a))
			stem(anchor,shoot,.029,.009)
			fringe(shoot,.93+.21*sin(a+j),a,1,k==1)
			if k==2 or (k==3 and j%2==0):
				var sweep=out.rotated(up,.76*sin(a))*rnd.randf_range(.27,.53)
				var joint=shoot+sweep*.53-up*.16
				var drop=joint+sweep*.47-up*(.16+.17*sin(a*3.))
				stem(shoot,joint,.018,.011)
				stem(joint,drop,.012,.004)
				fringe(drop,.62+.11*cos(a*2.),a+.8,1,true)
		if j==0 and index in [4,5]:
			var low=base.lerp(elbow,.61)
			var spur=low+out*.46+up*.08
			var twig=spur+out*.31+up*.25
			sweep_limb([low,spur,twig],[.059,.03,.009])
			fringe(twig,.64,index,1,true)

func lean_tree(id,p):
	var y=p.y
	var a=smoothstep(.12,2.32,y)
	var b=smoothstep(1.44,4.15 if id!=5 else 3.55,y)
	var c=smoothstep(3.31,6.2,y)
	var bend=[0.,0.,-.33,.38,-.30,-.078,-.36][id]*a+[0.,0.,.72,-.89,.81,-.44,.84][id]*b+[0.,0.,-.16,.18,-.47,.41,-.28][id]*c
	var spread=1.+[0.,0.,.03,-.08,.17,.23,-.1][id]*smoothstep(.1,.9,y)
	return Vector3(p.x*spread,p.y*[1.,1.,.97,1.06,.91,1.05,.94][id],p.z*spread)+Vector3(.908,0,.419)*bend+Vector3(.419,0,-.908)*.22*sin(id+2.*a+2.*b)*a

# Sweep one continuous limb, flared on the underside where the branch loads the trunk.
func sweep_limb(points,radii):
	var side=(points[1]-points[0]).cross(Vector3(.34,.85,.37)).normalized()
	var cols=[12,8,6][lod]
	var steps=[4,3,2][lod]
	var rings=(points.size()-1)*steps
	for j in rings+1:
		var segment=mini(j/steps,points.size()-2)
		var t=float(j-segment*steps)/steps
		var a=points[segment]
		var b=points[segment+1]
		var prev=points[maxi(0,segment-1)]
		var after=points[mini(points.size()-1,segment+2)]
		var hub=a.cubic_interpolate(b,prev,after,t)
		var tangent=(a.cubic_interpolate(b,prev,after,t+.01)-a.cubic_interpolate(b,prev,after,t-.01)).normalized()
		side=(side-tangent*side.dot(tangent)).normalized()
		var rr=lerpf(radii[segment],radii[segment+1],t)
		var collar=exp(-2.7*float(j)/steps)
		var start=count
		for k in cols:
			var angle=TAU*k/cols
			var radial=side.rotated(tangent,angle)
			var groove=sin(5.*angle+.19*j)+.47*sin(3.*angle-.08*j)
			var radius=rr*(1.+.047*groove+collar*(.49-.46*radial.y))
			var pos=hub+radial*radius
			var bark=Color("#784125").lerp(Color("#b87643"),.43+.18*radial.y+.12*groove)
			put(pos,bark,2.,.5)
		if j:
			for k in cols:
				var u=start+k
				var v=start+(k+1)%cols
				link(u-cols,u,v,v-cols)
