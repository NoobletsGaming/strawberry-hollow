extends "res://tools/hollow/street/joinery.gd"
## The low block of pastel flats above the creek and the lane of six
## cottages. Their street-facing elevations use real recesses, paned sash
## windows, balconies, vents, rendered chimney stacks and clay capping.
const PALETTE := ["f6b08f","ffe2a3","d2afdf","b6d497","f4bacd","ffcc93","f9dac8","a8cabb"]
const SHUTTER := ["688979","9c625d","7694a2","68917f","82748c","7a9e7b"]
const WALL := ["ffe3b0","ffe4c3","fbccaa","fff0c8","f9cebb","ffdeb0"]
const CREAM := Color("#ffe9c3")
const TIMBER := Color("#9d5d33")
var rng := RandomNumberGenerator.new()

func apartment(site: Vector3, yaw: float, floors: int, width: float, code: int, near := false) -> void:
	at(site,yaw)
	var color := Color(PALETTE[code%PALETTE.size()])
	var band := color.lerp(Color("#fff3c5"),.55)
	var full := floors*2.9+.76
	var depth := 6.4
	var r := .112 if near else .0
	timber(UP*(full*.5-2.4),Vector3(width,full+4.8,depth),color,Basis.IDENTITY,r)
	timber(UP*(full-.18),Vector3(width+.08,.17,depth+.11),color.darkened(.19))
	timber(UP*full,Vector3(width+.37,.22,depth+.37),band,Basis.IDENTITY,r*.55)
	timber(Vector3(0,.24,0),Vector3(width+.12,.51,depth+.14),color.darkened(.28))
	var head := UP*(full+.62)+RIGHT*width*(.13 if code%2 else -.12)
	timber(head,Vector3(width*.47,1.26,3.7),color.lightened(.063),Basis.IDENTITY,r)
	timber(head+UP*.7,Vector3(width*.47+.28,.2,3.96),band,Basis.IDENTITY,r*.6)
	timber(head+Vector3(-.29*width,-.246,.44),Vector3(.95,.85,.9),Color("#b67859"))
	timber(head+Vector3(-.29*width,.22,.44),Vector3(1.13,.14,1.04),Color("#edb780"))
	if code%3==1:
		post(head+UP*.6,head+UP*1.87,.032,Color("#795962"))
		post(head+UP*1.6+RIGHT*.48,head+UP*1.6-RIGHT*.48,.024,Color("#645964"))
	for side in 4:
		var basis := Basis(UP,side*PI*.5)
		var along := width if side%2==0 else depth
		var front := (depth if side%2==0 else width)*.5
		var columns := maxi(2,roundi(along/2.8))
		var across := along/columns
		for level in floors:
			for x in columns:
				var mid := across*(x-(columns-1)*.5)
				var p := Vector3(mid,1.95+2.9*level,front+.019)
				var glass := Color("#4b6b7e").lerp(Color("#98b2c3"),rng.randf()*.55)
				if x==0 and level==0 and side==0:
					rect(basis*(p+Vector3.DOWN*.6),1.29,2.64,TIMBER,0.)
					rect(basis*(p+Vector3(0,-.11,.012)),.98,.81,glass)
					continue
				var angle := side*PI*.5
				rect(basis*p,1.19,1.57,band,angle,.12)
				rect(basis*(p+SOUTH*.024),1.039,1.39,glass,angle,.18)
				if not near:
					rect(basis*(p+SOUTH*.046),.083,1.41,band,angle)
					continue
				timber(basis*(p+SOUTH*.054),Vector3(.067,1.4,.076),CREAM,basis)
				timber(basis*(p+Vector3(.0,.1,.056)),Vector3(1.08,.066,.08),CREAM,basis)
				timber(basis*(p+Vector3(0,-.793,.066)),Vector3(1.39,.141,.216),band,basis)
				if side==0 and x==1 and level>0 and level<4 and code%3==1:
					_balcony(p,color,band,level==mini(floors-1,3))

func _balcony(p: Vector3,col: Color,trim: Color,shade: bool) -> void:
	timber(p+Vector3(0,-.975,.487),Vector3(2.268,.23,1.05),trim)
	timber(p+Vector3(0,-.726,.894),Vector3(2.24,.37,.13),col)
	for post_id in 12:
		var x := (post_id-5.5)*.186
		timber(p+Vector3(x,-.32,.94),Vector3(.044,.6,.044),Color("#675350"))
	timber(p+Vector3(.0,-.03,.94),Vector3(2.26,.085,.093),Color("#8e674e"))
	if shade:
		for j in 9:
			timber(p+Vector3((j-4)*.266,1.06,.5),Vector3(.266,.061,1.18),CREAM if j%2 else Color("#ffbd9d"),Basis(RIGHT,.34))

func cottage(site: Vector3, code: int) -> void:
	at(site)
	var paint := Color(WALL[code])
	var green := Color(SHUTTER[code])
	var roof := Color("#bb5834") if code%3!=1 else Color("#555281")
	var peak := 5.29
	var eave := 3.17
	timber(Vector3(0,1.32,0),Vector3(5.98,3.91,5.98),paint,Basis.IDENTITY,.056)
	timber(Vector3(0,.12,0),Vector3(6.09,.42,6.09),Color("#a26d50"),Basis.IDENTITY,.054)
	for side in [-1.,1.]:
		face(Vector3(-3.,3.23,3.*side),Vector3(3.,3.23,3.*side),
			Vector3(.0,peak-.03,3.*side),Vector3(-3.,3.23,3.*side)+UP*.05,paint,.06)
		for i in 8:
			timber(Vector3((i-3.5)*.75,.27,3.03*side),Vector3(.743,.35,.145),Color("#c9906a").lightened(.045*(i%3)),Basis.IDENTITY,.028)
		var run := 3.374
		var ridge := Vector3(.0,peak,.0)
		var foot := Vector3(side*run,eave,.0)
		var reach := foot.distance_to(ridge)
		var wood := Basis(SOUTH,-side*atan2(peak-eave,run))
		timber(foot.lerp(ridge,.5),Vector3(reach+.06,.166,6.61),roof.darkened(.39),wood,.033)
		timber(foot.lerp(ridge,.5)+Vector3(0,-.145,3.21),Vector3(reach+.03,.194,.148),TIMBER,wood,.032)
		# Scalloped pantiles on individual laps, with projecting lower lips.
		for row in 9:
			for col in 22:
				var mid := (col-10.5)*.298
				var tone := roof.lightened(rng.randf()*.156)
				var a := 1.-(row-.04)/9.
				var b := 1.-(row+1.136)/9.
				var origin := ridge.lerp(foot,a)+Vector3(0,.126,mid)
				var end := ridge.lerp(foot,b)+Vector3(0,.161,mid)
				for q in 4:
					var t := q/4.
					var w := (q+1)/4.
					var start := Vector3(.0,.062*sin(t*PI),(t-.5)*.304)
					var stop := Vector3(.0,.062*sin(w*PI),(w-.5)*.304)
					face(origin+start,end+start,end+stop,origin+stop,tone,.115)
				post(origin-SOUTH*.15-UP*.022,origin+SOUTH*.15-UP*.022,.035,tone.darkened(.16),1.,5)
		post(foot+Vector3(0,-.04,-3.34),foot+Vector3(0,-.04,3.34),.079,Color("#664238"))
		post(foot+Vector3(0,-.05,2.89),Vector3(side*3.066,.19,2.89),.059,Color("#624038"))
		if side<0.:
			_pane(Vector3(-1.41,1.75,3.03),green,1.68,1.46)
		_pane(Vector3(-1.41*side,1.75,-3.01),green,1.36,1.41,PI)
	post(Vector3(0,peak+.121,-3.33),Vector3(0,peak+.121,3.33),.159,roof.lightened(.21),1.,10)
	var vent := Vector3(.9,5.05,-.78)
	timber(vent,Vector3(.78,2.08,.74),paint.darkened(.04),Basis.IDENTITY,.052)
	timber(vent+UP*1.02,Vector3(.938,.162,.923),Color("#d48d65"),Basis.IDENTITY,.044)
	timber(vent+UP*1.218,Vector3(.57,.29,.52),Color("#81412a"))
	timber(vent+UP*1.376,Vector3(.751,.11,.695),Color("#b9573a"))
	var top := Vector3(0,3.86,3.035)
	post(top-SOUTH*.093,top+SOUTH*.065,.495,CREAM,1.,24)
	post(top+SOUTH*.06,top+SOUTH*.09,.442,TIMBER,1.,24)
	bead(top+SOUTH*.083,Vector3(.407,.407,.029),Color("#48687b"),Basis.IDENTITY,20)
	for j in 2:
		timber(top+SOUTH*.115,Vector3(.054,.814,.046),TIMBER,Basis(SOUTH,j*PI*.5))
	_door(Vector3(1.23,.06,3.032),green)
	_pane(Vector3(.12,1.82,3.026),green,.78,1.125)
	for j in 2:
		_pane(Vector3(-3.018,1.77,(j*2.-1.)*1.34),green,1.28,1.49,-PI*.5)

func _door(base: Vector3, tone: Color) -> void:
	timber(base+UP*1.252,Vector3(1.496,2.62,.206),Color("#a96f41"),Basis.IDENTITY,.053)
	timber(base+UP*1.205+SOUTH*.104,Vector3(1.186,2.392,.117),tone,Basis.IDENTITY,.036)
	for i in 2:
		for j in 2:
			var p := base+Vector3((i-.5)*.519,.733+j*1.025,.178)
			timber(p,Vector3(.464,.872,.05),tone.darkened(.23),Basis.IDENTITY,.014)
			timber(p+SOUTH*.032,Vector3(.408,.815,.041),tone.lightened(.046) if j==0 else Color("#5d7b7f"),Basis.IDENTITY,.011)
			if j==1:
				timber(p+SOUTH*.067,Vector3(.417,.063,.046),tone)
	bead(base+Vector3(.463,1.125,.279),Vector3(.069,.069,.1),Color("#f7b341"))
	timber(base+Vector3(0,.016,.206),Vector3(1.66,.196,.596),Color("#d4986d"),Basis.IDENTITY,.045)
	timber(base+Vector3(0,2.655,.362),Vector3(2.035,.152,.921),Color("#a45235"),Basis(RIGHT,.15),.042)
	for s in [-1.,1.]:
		post(base+Vector3(s*.864,2.11,.033),base+Vector3(s*.864,2.506,.64),.055,TIMBER)

func _pane(p: Vector3, col: Color,w: float, tall: float, angle := 0.) -> void:
	var d := Basis(UP,angle)
	timber(p,Vector3(w+.171,tall+.16,.134),Color("#b76d36"),d,.027)
	timber(p+d.z*.068,Vector3(w,tall,.077),Color("#344f5b"),d,.021)
	for j in 2:
		for k in 2:
			var glass := Color("#66818b") if j==1 else Color("#425965")
			rect(p+d*Vector3((k-.5)*w*.5,(j-.5)*tall*.5,.11),w*.5-.073,tall*.5-.071,glass,angle,.27)
	timber(p+d.z*.129,Vector3(.067,tall,.059),Color("#f4bb72"),d,.012)
	timber(p+d.z*.129,Vector3(w,.065,.059),Color("#f4bb72"),d,.012)
	timber(p+d*Vector3(0,-tall*.5-.067,.042),Vector3(w+.383,.142,.337),Color("#db9256"),d,.033)
	if w<1.:return
	for side in [-1.,1.]:
		var anchor: Vector3 = p+d.x*side*(w*.5+.257)
		timber(anchor,Vector3(.319,tall+.053,.107),col,d,.018)
		for m in 8:
			timber(anchor+d*Vector3(0,(m-3.5)*tall*.109,.068),Vector3(.25,tall*.091,.046),col.darkened(.16),d*Basis(RIGHT,.175))
