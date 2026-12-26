extends Node
# Distances are measured to the crown centre, in metres.
var tiers=[]
var centre=Vector3.ZERO
var current=-1
var limits=[6.5,12.5]
var margin=.45
func choose(d,previous):
	var n=previous
	if n<0:return int(d>=limits[0])+int(d>=limits[1])
	while n<2 and d>limits[n]+margin:n+=1
	while n>0 and d<limits[n-1]-margin:n-=1
	return n
func _process(_delta):
	var camera=get_viewport().get_camera_3d()
	if not camera or tiers.is_empty():return
	var obj=get_parent()
	var d=camera.global_position.distance_to(obj.to_global(centre))
	var level=choose(d,current)
	if current!=level:
		obj.mesh=tiers[level]
		current=level
