extends RefCounted

## Game-owned `/time` and `/moon` handlers for the session-only presentation clock.

const ResultScript := preload("res://addons/sh_console/types/sh_console_result.gd")
const WorldClockScript := preload("res://features/world_time/world_clock.gd")
const MINUTES_PER_DAY := 1440

var _clock: WorldClockScript


func bind(clock: WorldClockScript) -> void:
	_clock = clock


func execute_time(context: Variant, arguments: PackedStringArray) -> ShConsoleResult:
	var denial := _context_denial(context)
	if not denial.is_empty():
		return ResultScript.failure(denial)
	if not is_instance_valid(_clock):
		return ResultScript.failure("The presentation clock is unavailable.")
	if arguments.is_empty():
		return ResultScript.failure("Usage: /time set HHMM | add HHMM | sub HHMM | get | freeze | resume")

	match String(arguments[0]).to_lower():
		"get":
			if arguments.size() != 1:
				return ResultScript.failure("Usage: /time get")
			return ResultScript.success("Presentation time: %s." % _format_hour(_presentation_hour()))
		"set":
			if arguments.size() != 2:
				return ResultScript.failure("Usage: /time set HHMM (0000–2400).")
			var hour := _parse_set_time(arguments[1])
			if hour < 0.0:
				return ResultScript.failure("Use HHMM from 0000 through 2400; 2400 means midnight.")
			if not _clock.set_presentation_time(hour):
				return _unavailable_failure()
			return ResultScript.success("Presentation time set to %s." % _format_hour(_presentation_hour()))
		"add", "sub":
			if arguments.size() != 2:
				return ResultScript.failure("Usage: /time add HHMM or /time sub HHMM (100 = one hour).")
			var minutes := _parse_duration(arguments[1])
			if minutes < 0:
				return ResultScript.failure("Use a digit-only HHMM duration with minutes from 00 to 59 (100 = one hour).")
			if String(arguments[0]).to_lower() == "sub":
				minutes = -minutes
			if not _clock.adjust_presentation_time_minutes(minutes):
				return _unavailable_failure()
			return ResultScript.success("Presentation time is now %s." % _format_hour(_presentation_hour()))
		"freeze":
			if arguments.size() != 1:
				return ResultScript.failure("Usage: /time freeze")
			if not _clock.freeze_presentation_time():
				return _unavailable_failure()
			return ResultScript.success("Presentation time frozen at %s; simulation time continues." % _format_hour(_presentation_hour()))
		"resume":
			if arguments.size() != 1:
				return ResultScript.failure("Usage: /time resume")
			if not _clock.resume_presentation_time():
				return _unavailable_failure()
			return ResultScript.success("Presentation time resumed from %s; simulation time continues." % _format_hour(_presentation_hour()))
		_:
			return ResultScript.failure("Unknown /time action. Use set, add, sub, get, freeze or resume.")


func execute_moon(context: Variant, arguments: PackedStringArray) -> ShConsoleResult:
	var denial := _context_denial(context)
	if not denial.is_empty():
		return ResultScript.failure(denial)
	if not is_instance_valid(_clock):
		return ResultScript.failure("The presentation clock is unavailable.")
	if arguments.is_empty():
		return ResultScript.failure("Usage: /moon set <phase> | get")

	match String(arguments[0]).to_lower():
		"get":
			if arguments.size() != 1:
				return ResultScript.failure("Usage: /moon get")
			return ResultScript.success("Normalized moon phase: %.3f." % _presentation_phase())
		"set":
			if arguments.size() != 2:
				return ResultScript.failure("Usage: /moon set <phase> (0 through 1).")
			var phase_text := String(arguments[1])
			if not phase_text.is_valid_float():
				return ResultScript.failure("Moon phase must be a number from 0 through 1.")
			var phase := phase_text.to_float()
			if not is_finite(phase) or phase < 0.0 or phase > 1.0:
				return ResultScript.failure("Moon phase must be a number from 0 through 1.")
			if not _clock.set_presentation_moon_phase(phase):
				return _unavailable_failure()
			return ResultScript.success("Normalized moon phase set to %.3f." % _presentation_phase())
		_:
			return ResultScript.failure("Unknown /moon action. Use set or get.")


func _context_denial(context: Variant) -> String:
	if not context is Object:
		return "Developer command context is unavailable."
	var command_context := context as Object
	if not command_context.has_method("developer_command_denial_reason"):
		return "Developer command context is unavailable."
	return String(command_context.call("developer_command_denial_reason"))


func _presentation_hour() -> float:
	return _clock.presentation_time_of_day if is_instance_valid(_clock) else 0.0


func _presentation_phase() -> float:
	return fposmod(_clock.presentation_moon_phase, 1.0) if is_instance_valid(_clock) else 0.0


func _format_hour(hour: float) -> String:
	var total_minutes := posmod(floori(hour * 60.0 + 0.000001), MINUTES_PER_DAY)
	return "%02d:%02d" % [floori(float(total_minutes) / 60.0), total_minutes % 60]


func _parse_set_time(value: String) -> float:
	if value.length() != 4 or not _is_digits(value):
		return -1.0
	var hours := int(value.substr(0, 2))
	var minutes := int(value.substr(2, 2))
	if minutes > 59 or hours > 24 or (hours == 24 and minutes != 0):
		return -1.0
	if hours == 24:
		return 0.0
	return float(hours) + float(minutes) / 60.0


func _parse_duration(value: String) -> int:
	if value.is_empty() or value.length() > 8 or not _is_digits(value):
		return -1
	var hour_digits := value.substr(0, maxi(0, value.length() - 2))
	var minute_digits := value.substr(maxi(0, value.length() - 2))
	var hours := int(hour_digits) if not hour_digits.is_empty() else 0
	var minutes := int(minute_digits)
	if minutes > 59:
		return -1
	return hours * 60 + minutes


func _is_digits(value: String) -> bool:
	for index in value.length():
		var digit := value.unicode_at(index)
		if digit < 48 or digit > 57:
			return false
	return true


func _unavailable_failure() -> ShConsoleResult:
	return ResultScript.failure("Presentation time controls are unavailable in this session.")
