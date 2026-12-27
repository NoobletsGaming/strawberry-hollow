extends RefCounted
## What a saved controller setup is: which button the player chose for each
## standard gamepad output. The rules live here; `GameSettings` stores a setup
## and applies it.
##
## Outputs use Godot's mapping names ("a", "leftstick", "righttrigger"). Inputs
## say what the controller sends without a setup: "b1" is button 1, "+a5" is a
## trigger on axis 5, and "a1" or "a1~" is a stick axis, reversed with "~".

## Every output a setup covers, with the input it has on a standard controller.
const STANDARD := {
	"leftx": "a0", "lefty": "a1", "rightx": "a2", "righty": "a3",
	"lefttrigger": "+a4", "righttrigger": "+a5",
	"a": "b0", "b": "b1", "x": "b2", "y": "b3",
	"back": "b4", "start": "b6", "leftstick": "b7", "rightstick": "b8",
	"leftshoulder": "b9", "rightshoulder": "b10",
	"dpup": "b11", "dpdown": "b12", "dpleft": "b13", "dpright": "b14",
}
const STICKS: Array[String] = ["leftx", "lefty", "rightx", "righty"]
## Menus need these to confirm, go back and pause, so a setup always has them.
const REQUIRED: Array[String] = ["a", "b", "start"]
const NOT_SET := "Not set"

const _BUTTON_NAMES: Array[String] = [
	"South", "East", "West", "North", "View", "Guide", "Start",
	"Left Stick Click", "Right Stick Click", "Left Shoulder", "Right Shoulder",
	"D-pad Up", "D-pad Down", "D-pad Left", "D-pad Right",
]
const _AXIS_NAMES: Array[String] = [
	"Left Stick", "Left Stick", "Right Stick", "Right Stick", "Left Trigger", "Right Trigger",
]
## The D-pad of a controller without a known layout arrives as a hat, which
## Godot reports as these buttons.
const _HAT_INPUTS := {"b11": "h0.1", "b14": "h0.2", "b12": "h0.4", "b13": "h0.8"}
const _LABELS := {
	"South": "a", "East": "b", "West": "x", "North": "y", "Start": "start",
	"Left Stick Click": "leftstick", "Left stick click": "leftstick",
	"Right stick click": "rightstick", "Right Trigger": "righttrigger",
	"D-pad Up": "dpup", "D-pad Down": "dpdown",
}

static var _label_pattern: RegEx


## The usable part of a saved setup, or nothing when it would leave the
## controller without a needed button or use one input twice.
static func clean(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var result := {}
	var used := {}
	for output: String in STANDARD:
		var input: Variant = (value as Dictionary).get(output)
		if input == null:
			continue
		if not input is String or not _fits(output, input) or used.has(source(input)):
			return {}
		used[source(input)] = true
		result[output] = input
	for output in REQUIRED:
		if not result.has(output):
			return {}
	return result


## The physical control behind an input, whichever way round it is read.
static func source(input: String) -> String:
	return input.trim_prefix("+").trim_suffix("~")


## Skipped outputs keep their standard input unless another action took it.
static func complete(binds: Dictionary) -> Dictionary:
	var used := {}
	for input: String in binds.values():
		used[source(input)] = true
	var result := {}
	for output: String in STANDARD:
		if binds.has(output):
			result[output] = binds[output]
		elif not used.has(source(STANDARD[output])):
			result[output] = STANDARD[output]
	return result


## The line `Input.add_joy_mapping` takes.
static func to_mapping(guid: String, controller_name: String, binds: Dictionary) -> String:
	var parts := PackedStringArray([guid, controller_name.replace(",", " ")])
	var inputs := complete(binds)
	for output: String in inputs:
		parts.append("%s:%s" % [output, inputs[output]])
		if _HAT_INPUTS.has(inputs[output]):
			parts.append("%s:%s" % [output, _HAT_INPUTS[inputs[output]]])
	return ",".join(parts) + ","


static func input_name(input: String) -> String:
	var index := source(input).substr(1).to_int()
	var names := _AXIS_NAMES if input.contains("a") else _BUTTON_NAMES
	return names[index] if index < names.size() else "Button %d" % (index + 1)


## `text` with the standard button names in it replaced by the ones this
## controller uses. Without a setup the text is unchanged.
static func relabel(text: String, binds: Dictionary) -> String:
	if binds.is_empty():
		return text
	if _label_pattern == null:
		_label_pattern = RegEx.create_from_string("\\b(%s)\\b" % "|".join(PackedStringArray(_LABELS.keys())))
	var inputs := complete(binds)
	var result := ""
	var from := 0
	for found in _label_pattern.search_all(text):
		var output: String = _LABELS[found.get_string()]
		result += text.substr(from, found.get_start() - from)
		from = found.get_end()
		if inputs.get(output, "") == STANDARD[output]:
			result += found.get_string()
		else:
			result += input_name(inputs[output]) if inputs.has(output) else NOT_SET
	return (result + text.substr(from)).replace("Gamepad D-pad", "D-pad").replace("Gamepad " + NOT_SET, NOT_SET)


static func _fits(output: String, input: String) -> bool:
	var index := source(input).substr(1)
	if not index.is_valid_int() or index.to_int() < 0 or index != str(index.to_int()):
		return false
	if STICKS.has(output):
		return input in ["a" + index, "a" + index + "~"] and index.to_int() < JOY_AXIS_MAX
	return (input == "b" + index and index.to_int() < JOY_BUTTON_MAX) \
		or (input == "+a" + index and index.to_int() < JOY_AXIS_MAX)
