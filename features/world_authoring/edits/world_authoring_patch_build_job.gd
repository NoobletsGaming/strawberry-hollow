class_name WorldAuthoringPatchBuildJob
extends RefCounted
## Runs one pure typed feature-plan builder on a worker thread and publishes
## its plan back to the owning adapter only after the job has completed.

var _adapter: WorldAuthoringFeatureAdapter
var _intent: Variant
var _snapshot: Dictionary
var _plan: WorldAuthoringEdits.PatchPlan


static func build_async(adapter: WorldAuthoringFeatureAdapter, intent: Variant,
		snapshot: Dictionary, owning_adapter: WorldAuthoringFeatureAdapter
		) -> WorldAuthoringEdits.PatchPlan:
	if adapter == null or owning_adapter == null:
		return null
	var job := WorldAuthoringPatchBuildJob.new()
	job._adapter = adapter
	job._intent = intent
	job._snapshot = snapshot
	var task_id := WorkerThreadPool.add_task(Callable(job, "_run"), false,
		"world authoring patch plan")
	if task_id < 0:
		var synchronous := adapter.build_patch_plan(intent, snapshot)
		if synchronous != null:
			synchronous._bind_adapter(owning_adapter)
		return synchronous
	var main_loop := Engine.get_main_loop() as SceneTree
	while not WorkerThreadPool.is_task_completed(task_id):
		if main_loop != null:
			await main_loop.process_frame
		else:
			break
	WorkerThreadPool.wait_for_task_completion(task_id)
	if job._plan != null:
		job._plan._bind_adapter(owning_adapter)
	return job._plan


func _run() -> void:
	_plan = _adapter.build_patch_plan(_intent, _snapshot)
