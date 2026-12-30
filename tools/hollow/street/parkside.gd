extends "res://tools/hollow/bank_model.gd"
## Flower drifts and leaf rosettes around the roots in study 018 C. Anchor
## points are on the graded surface so the same plants fit the fence too.
const SUNLIT := preload("res://features/hollow/art/verge.gdshader")
const UP := Vector3.UP
const HONEY := Color("ffd252")
const BLUSH := Color("ffabb9")
const WILD := [Color("ffefd9"),Color("fffaf0"),Color("ff8b9c"),Color("ffdd50"),Color("ffefee")]

func _daisy(base:Vector3, radius:float, height:float, hue:Color) -> void:
	var lean := Vector3(rng.randf_range(-.22,.19),1.,rng.randf_range(-.15,.17))
	var tip := base+lean*height
	var join := base.lerp(tip,.635)+Vector3(.04,.0,.051)*height
	var tint := OLIVE.lerp(STEM,rng.randf())
	stems.path(base-UP*.05,join,tip,radius*.086,radius*.061,tint,5,5)
	var axis := Vector3(rng.randf_range(-.93,-.14),rng.randf_range(.61,1.12),rng.randf_range(-.98,.11)).normalized()
	var frame := Basis(Quaternion(UP,axis))
	var rot := TAU*rng.randf()
	for i in 2:
		var ray := Vector3.RIGHT.rotated(UP,rot+i*2.6)
		var where := base.lerp(join,.44+i*.48)
		_lamina(leaves,where,where+radius*(ray*1.29+UP*.61),radius*.362,.247*radius,tint)
	var count := 6 if rng.randf()<.56 else 7
	var base_color := hue.lerp(PEARL,rng.randf_range(.04,.31))
	for i in count:
		var a := TAU*i/count+rot+rng.randf_range(-.047,.043)
		var b := frame*Basis(UP,a)*Basis(Vector3.BACK,rng.randf_range(.08,.32))
		var length := radius*rng.randf_range(.96,1.14)
		var pos := tip + b.x*length*.568
		petals.oval(pos,Vector3(.48,.146,.291)*length,base_color,b,9,5,-.16,.21)
	petals.oval(tip+axis*.123*radius,Vector3(.342,.236,.342)*radius,Color("ffad19"),frame,10,5,.11)
	for k in 8:
		var point := axis*.289+frame.x.rotated(axis,k*2.4)*sqrt(k/8.)*.28
		petals.oval(tip+point*radius,Vector3(.084,.085,.084)*radius,HONEY,frame,5,3)

func _cushion(centre:Vector3, r:float, height:float) -> void:
	var color := Color("395522").lerp(Color("7a9229"),rng.randf())
	fuzz.oval(centre,Vector3(r,height,r*.88),color,Basis.IDENTITY,10,6,.19,.39)
	for i in 19:
		var f := sqrt(rng.randf())
		var a := i*2.39996
		var d := Vector3(cos(a),0.,sin(a))
		var spot := centre+d*r*.89*f+UP*height*(1.-.817*f*f)
		var radii := Vector3(.245,.17,.274)*r*rng.randf_range(.72,1.25)
		fuzz.oval(spot,radii,color.lerp(Color("97af36"),rng.randf()*.66),Basis(UP,a),7,4,.16,.275)

func _stone(p:Vector3, r:float) -> void:
	var color := Color("9a8374").lerp(Color("857a8a"),rng.randf())
	var frame := Basis(UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-.29,.29))
	var radius := r*Vector3(1.,.88,.841)
	var start := gravel.vertices.size()
	gravel.oval(p,radius,color,frame,24,16,.11,.37)
	for i in range(start,gravel.vertices.size()):
		var f := gravel.vertices[i]-p
		var v := f*2.35/r
		gravel.vertices[i] += gravel.normals[i]*r*.103*noise.get_noise_3dv(v)
	for i in 11:
		var a:= rng.randf()*TAU
		var t:= rng.randf_range(.75,1.25)
		var spot := p+frame*(Vector3(cos(a)*cos(t),sin(t),sin(a)*cos(t))*radius*.91)
		var patch := r*rng.randf_range(.13,.27)
		_cushion(spot,patch,patch*.59)

func _rosette(point:Vector3, size:float) -> void:
	var twist := TAU*rng.randf()
	var garden := Color("577826").lerp(Color("a4bb35"),rng.randf())
	for i in 11:
		var axis := Vector3.RIGHT.rotated(UP,twist+i*2.399)
		var f := float(i)/11.
		var length := size*(.61+rng.randf()*.37)
		var aim := axis*length*(1.-.45*f)+UP*length*(.09+f*.72)
		var c := garden.lerp(Color("cecf43"),f*.31)
		_lamina(leaves,point,point+aim,length*.178,.372*length,c)

func drift(seed_number:int, stones:bool, bouquets:int) -> Node3D:
	rng.seed=seed_number
	noise.seed=seed_number
	noise.frequency=1.22
	if stones:
		_stone(Vector3(-.34,.02,.056),.314)
		_stone(Vector3(.49,.043,.14),.187)
		_stone(Vector3(-.063,.01,-.115),.155)
		_fan(Vector3(.14,-.04,.14),.635,.25)
		_fan(Vector3(-.53,.018,.145),.47,1.93)
	else:
		_fan(Vector3(.16,-.037,.05),.403,rng.randf_range(-PI,PI))
	for j in (13 if stones else 6):
		var p := Vector3(rng.randf_range(-.67,.67),-.03,rng.randf_range(-.215,.183))
		_cushion(p,rng.randf_range(.131,.237),rng.randf_range(.075,.148))
		_rosette(p,rng.randf_range(.175,.336))
	for j in (27 if stones else 12):
		var p := Vector3(rng.randf_range(-.66,.67),-.032,rng.randf_range(-.279,.07))
		_rosette(p,rng.randf_range(.116,.26))
	for i in bouquets:
		var x := rng.randf_range(-.66,.67)
		var z := rng.randf_range(-.25,.05)
		if stones and (absf(x+.34)<.3 or absf(x-.49)<.18):z=-.216
		var c: Color = WILD[rng.randi_range(0,WILD.size()-1)]
		var r := rng.randf_range(.038,.079)
		for j in rng.randi_range(3,5):
			var v := Vector3.RIGHT.rotated(UP,j*TAU/4.)*r*1.35
			var k := rng.randf_range(.66,1.21)
			var a := Vector3(x,-.032,z)+v
			_daisy(a,r*k,r*(2.61+.56*k)+.087+rng.randf_range(-.041,.033),c if j else PEARL)
	var plant := Node3D.new()
	plant.name = "StoneAndBracken" if stones else "HoneyDaisies"
	for row in [[leaves,"Rosette",0],[high,"Fern",0],[stems,"Stems",2],[petals,"Daisies",1],[gravel,"Stones",3],[fuzz,"Lichen",4]]:
		if row[0].vertices.is_empty():continue
		var finish := ShaderMaterial.new()
		finish.shader=SUNLIT
		finish.set_shader_parameter("part",row[2])
		var part: MeshInstance3D = row[0].finish(plant,row[1],finish,row[2] in [1,3,4])
		part.owner=plant
		part.visibility_range_end = 22. if row[2] in [0,2] else 30. if row[2]==1 else 51.
		part.visibility_range_end_margin=2.
		print("Packed ",part.name," ",row[0].vertices.size())
	return plant
