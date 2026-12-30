extends "res://tests/sandboxed_test.gd"
## An ordinary orbit near the nest must not show the player the inside of
## a bird. Only the render rig and the props in its grasp can be cut away.
const SIGHT := preload("res://features/hollow/immersion/wren/sight.gd")
const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
const YOUNG := preload("res://features/hollow/immersion/family/young.gd")
const BANK := preload("res://features/hollow/immersion/rise.gd")
const BRANCH := preload("res://features/hollow/immersion/verge/hedgerow.gd")
const EYE := Vector3(18.86182,3.552294,-28.55334)
const LOOK := Vector3(17.44,2.96,-30.29)
var faults := 0
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		faults += 1
		if faults < 5:
			push_error(label)


func _run() -> void:
	var guard := SIGHT.new()
	var twig := BRANCH.new()
	var pair: Array[WREN] = []
	for i in 2:
		var adult := WREN.new()
		root.add_child(adult)
		adult.setup(i)
		adult.position = BANK.MARK+twig.perch(i)
		adult.rotation.y = -.67 if i==0 else .67
		adult.pose(0.,0.,0.,0.,0.,0.,0.,0.,0.)
		pair.append(adult)
	var focus := BANK.MARK + Vector3(0,.80,-3.3)
	var clear := BANK.MARK + Vector3(1.33,1.23,-5.17)
	_check(guard.frame(clear,focus,pair,null)==0,"Both visible at the flowers")
	var left := pair[0]
	var before := left.transform
	var tip := left.beak()
	_check(guard.frame(EYE,LOOK,pair,null)==1,"Workshop orbit crosses only the russet bird")
	_check(left.visible and not left._rig.is_visible_in_tree() and pair[1]._rig.is_visible_in_tree(),"Only the near rig")
	for part in left._rig.find_children("*","GeometryInstance3D",true,false):
		_check(not part.is_visible_in_tree(),"Includes eyes, eyelids, tail and all of the feathers")
	_check(left.transform==before and tip.is_equal_approx(left.beak()),"The eye did not move the actor")
	var wisp := MeshInstance3D.new()
	var bead := MultiMeshInstance3D.new()
	wisp.layers = 17
	bead.layers = 5
	guard.props(wisp,true,bead,0)
	_check(bead.layers==0 and wisp.layers==17 and bead.visible,"Only the held drop is clipped")
	guard.props(wisp,true,bead,-1)
	_check(bead.layers==5,"An airborne drop reappears")
	var right := pair[1]
	var second := right.position+Vector3.UP*.73
	_check(guard.frame(second,focus,pair,null)==2,"Other side of the nest")
	guard.props(wisp,true,bead,-1)
	_check(wisp.layers==0 and bead.layers==5,"Tucked nest fibres go with their carrier")
	guard.props(wisp,false,bead,-1)
	_check(wisp.layers==17,"Restored original draw layers")
	_check(guard.frame(Vector3.INF,focus,pair,null)==0 and right._rig.visible,"An unrelated view clears the mask")
	var young := YOUNG.new()
	root.add_child(young)
	young.setup()
	young.position = BANK.MARK+twig.foothold()
	for i in 11:
		young.pose(.1, i*.1, Vector2.ZERO,.1,.0,.0,.0,.2)
		var center := young.position+Vector3.UP*(.20+i*.015)
		_check((guard.frame(center,focus,pair,young)&4) != 0 and not young._rig.visible,"The smaller visitor has a separate envelope")
		_check(guard.frame(clear,focus,pair,young)==0 and young._rig.visible,"Recover the young rig without touching its pose")
	for side in 2:
		var bird := pair[side]
		for i in 27:
			var phase := TAU*i/27.
			bird.pose(phase,.5*sin(phase),.2*cos(phase),.0,1.,phase,.0,.0,.0)
			for wing in bird._wings:
				var end := bird.transform * bird._body.transform * wing.transform * Vector3(.0,-.12,.79)
				_check((guard.frame(end,focus,pair,young)&(1<<side))!=0, "Moving long primaries stay out of the lens")
			_check(guard.frame(clear,focus,pair,young)==0 and bird.visible and bird._rig.visible,"The pair remains visible from the path")
	left.hide()
	_check(guard.frame(EYE,LOOK,pair,null)==0 and not left.visible,"No resurrected birds")
	guard.frame(clear,focus,pair,null)
	_check(not left.visible,"Returning does not alter a real departure")
	for node in [left,right,young,bead,wisp,twig]:
		node.free()
	print("NEST VIEW ",checks," checks, ",faults," failures")
	quit(int(faults>0))
