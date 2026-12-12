class_name ShFsmHooks
extends RefCounted

## Synchronous callbacks supplied by the owner of one ShFsmMachine.
##
## Override `check` for each guard key used by the definition. Returning null
## means the guard is missing and the transition is refused. Guard checks must
## be repeatable and side-effect free. Exit and entry callbacks are
## non-vetoing effects and must not await or write to the machine recursively.


## Evaluate one guard against a detached view of the state before dispatch.
## Return ShFsmDecision.allow(), ShFsmDecision.reject(reason), or null when the
## guard is not implemented.
func check(
	_guard: StringName,
	_before: ShFsmSnapshot,
	_event: ShFsmEvent
) -> ShFsmDecision:
	return null


## Called after guards pass and before the accepted state is committed.
## Initial entry does not call this method.
func exit_state(_change: ShFsmResult, _event: ShFsmEvent) -> void:
	pass


## Called after the accepted state is committed. For start(), event is null.
func enter_state(_change: ShFsmResult, _event: ShFsmEvent) -> void:
	pass
