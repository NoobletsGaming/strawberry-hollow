class_name ShConsoleParser
extends RefCounted
## Parses one command line. It never evaluates shell syntax or expressions.

const _COMMAND_PATTERN := "^[a-z][a-z0-9_-]*$"


static func parse_line(line: String) -> ShConsoleParseResult:
	var source := line.strip_edges()
	if source.begins_with("/"):
		source = source.substr(1).strip_edges()
	if source.is_empty():
		return _invalid("Command is empty.")

	var tokens := PackedStringArray()
	var token := ""
	var token_started := false
	var quote := ""
	var escaping := false
	for index in source.length():
		var character := source.substr(index, 1)
		if escaping:
			token += character
			token_started = true
			escaping = false
			continue
		if character == "\\":
			escaping = true
			token_started = true
			continue
		if not quote.is_empty():
			if character == quote:
				quote = ""
			else:
				token += character
			token_started = true
			continue
		if character == "\"" or character == "'":
			quote = character
			token_started = true
		elif character == " " or character == "\t" or character == "\n" or character == "\r":
			if token_started:
				tokens.append(token)
				token = ""
				token_started = false
		else:
			token += character
			token_started = true

	if escaping:
		return _invalid("Command ends with an escape character.")
	if not quote.is_empty():
		return _invalid("Command contains an unclosed quote.")
	if token_started:
		tokens.append(token)
	if tokens.is_empty() or tokens[0].is_empty():
		return _invalid("Command is empty.")

	var command_text := tokens[0].to_lower()
	var pattern := RegEx.create_from_string(_COMMAND_PATTERN)
	if pattern.search(command_text) == null:
		return _invalid("Command names must start with a letter and use only letters, digits, '_' or '-'.")
	var arguments := PackedStringArray()
	for index in range(1, tokens.size()):
		arguments.append(tokens[index])
	return ShConsoleParseResult.new(true, StringName(command_text), arguments)


static func _invalid(message: String) -> ShConsoleParseResult:
	return ShConsoleParseResult.new(false, &"", PackedStringArray(), message)
