extends "res://tests/sandboxed_test.gd"
## Regression rays measured in the actual 1.27 s frame in BankSlope metres.
## Use the freshly loaded packed mesh, including the thin stalks. The four
## lines previously crossed a fern before reaching Chibi's shoe and knee.
const GARDEN := preload("res://features/hollow/bank/sorrel.scn")
const LENS := Vector3(-1.551594,1.464401,1.72192)
const SCREEN := [
	Vector3(-1.730614,1.223834,.982471),Vector3(-1.735111,1.168170,.982391),
	Vector3(-1.805859,1.274705,.897591),Vector3(-1.940636,1.15847,1.019894)]
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var garden := GARDEN.instantiate()
	var checked := 0
	var retained := 0
	for which in ["Bracken","Filaments"]:
		var part: MeshInstance3D = garden.get_node(which)
		var geometry := part.mesh.get_faces()
		for i in range(0,geometry.size(),3):
			var a := geometry[i]
			var b := geometry[i+1]
			var c := geometry[i+2]
			if a.x < -1.45 and a.z < -.34 and a.y > -a.x / 3. + .30:
				retained += 1
			if maxf(a.z,maxf(b.z,c.z))<.11 or minf(a.z,minf(b.z,c.z))>1.75:
				continue
			if maxf(a.x,maxf(b.x,c.x)) < -2.65 or minf(a.x,minf(b.x,c.x)) > -1.47:
				continue
			checked += 1
			for p: Vector3 in SCREEN:
				var end := LENS + (p-LENS)*2.08
				var hit = Geometry3D.segment_intersects_triangle(LENS,end,a,b,c)
				if hit is Vector3:
					if failures<4:
						print(which," obscures ",p," at ",hit)
					failures+=1
	garden.free()
	if checked<100 or retained<100 or failures:
		push_error("Bracken in silhouette or missing upland bank")
		quit(1)
		return
	print("HOLLOW BRACKEN PASS. Near triangles ",checked,". High uphill triangles ",retained)
	quit(0)
