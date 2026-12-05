class_name GuiScriptValidator
extends RefCounted
## Meaning checks on parsed GuiScript: commands, argument types and ranges,
## devices, pages, variables and the safety limits. Values known only when the
## script runs ($value) cannot be range-checked here; the interpreter checks
## them again.

var _ctx: Dictionary
var _diagnostics: Array
var _vars: Dictionary  ## name -> type


func _init(ctx: Dictionary, diagnostics: Array) -> void:
	_ctx = ctx
	_diagnostics = diagnostics
	_vars = ctx.get("variables", {}).duplicate()


func validate(ast: Array) -> void:
	_block(ast, 0)


func _block(body: Array, depth: int) -> void:
	for stmt: Dictionary in body:
		_statement(stmt, depth)


func _statement(stmt: Dictionary, depth: int) -> void:
	match stmt["k"]:
		"command":
			_command(stmt)
		"set":
			_set_statement(stmt)
		"if":
			_nesting(stmt["span"], depth)
			for branch: Dictionary in stmt["branches"]:
				_condition(branch["cond"])
				_block(branch["body"], depth + 1)
			if stmt["else"] != null:
				_block(stmt["else"], depth + 1)
		"repeat":
			_nesting(stmt["span"], depth)
			_repeat_count(stmt["count"])
			_block(stmt["body"], depth + 1)


func _nesting(span: Vector3i, depth: int) -> void:
	if depth + 1 > GuiScript.MAX_NESTING:
		GuiScript.error(_diagnostics, GuiScript.NESTING_TOO_DEEP, span, "Blocks are nested too deeply (limit %d)" % GuiScript.MAX_NESTING)


func _condition(cond: Dictionary) -> void:
	if cond["k"] == "error":
		return
	var t := _infer(cond)
	if t != GuiScript.BOOL and t != GuiScript.ANY:
		GuiScript.error(_diagnostics, GuiScript.TYPE_MISMATCH, cond["span"],
			"A condition must be true or false, got %s. Compare it, e.g. $value > 0" % GuiScript.type_name(t))
	elif not constant(cond).is_empty():
		GuiScript.warning(_diagnostics, GuiScript.CONSTANT_CONDITION, cond["span"], "This condition never changes")


func _repeat_count(count: Dictionary) -> void:
	if count["k"] == "error":
		return
	_infer(count)
	# A fixed count makes sure every script ends.
	var c := constant(count)
	if c.is_empty() or not c[0] is float:
		GuiScript.error(_diagnostics, GuiScript.REPEAT_NOT_CONSTANT, count["span"], "The repeat count must be a fixed number such as 4")
		return
	var n: float = c[0]
	if n != floorf(n) or n < 1 or n > GuiScript.MAX_REPEAT:
		GuiScript.error(_diagnostics, GuiScript.REPEAT_OUT_OF_RANGE, count["span"],
			"The repeat count must be a whole number from 1 to %d, got %s" % [GuiScript.MAX_REPEAT, GuiScript.format_number(n)])


func _set_statement(stmt: Dictionary) -> void:
	var t := _infer(stmt["value"])
	var name: String = stmt["name"]
	if _ctx.get("variables", {}).has(name):
		GuiScript.error(_diagnostics, GuiScript.READ_ONLY_VARIABLE, stmt["span"], "$%s is provided by the player and can't be changed" % name)
		return
	if _vars.has(name):
		var previous: int = _vars[name]
		if previous != GuiScript.ANY and t != GuiScript.ANY and previous != t:
			GuiScript.error(_diagnostics, GuiScript.VARIABLE_TYPE_CHANGED, stmt["span"],
				"$%s holds %s; it can't be set to %s" % [name, GuiScript.type_name(previous), GuiScript.type_name(t)])
			return
	_vars[name] = t


func _command(stmt: Dictionary) -> void:
	var commands: Dictionary = _ctx["commands"]
	var name: String = stmt["name"]
	var args: Array = stmt["args"]
	if not commands.has(name):
		GuiScript.error(_diagnostics, GuiScript.UNKNOWN_COMMAND, stmt["span"],
			"Unknown command '%s'%s" % [name, GuiScript.suggest(name, commands.keys())])
		for arg: Dictionary in args:
			_infer_unless_name(arg)
		return
	var spec: Dictionary = commands[name]
	var params: Array = spec["params"]
	if args.size() != params.size():
		GuiScript.error(_diagnostics, GuiScript.ARGUMENT_COUNT, stmt["span"],
			"'%s' takes %d argument(s) but got %d. Usage: %s" % [name, params.size(), args.size(), GuiScript.usage(spec)])
	for i in args.size():
		if i < params.size():
			_argument(spec, params[i], args[i])
		else:
			_infer_unless_name(args[i])


func _argument(spec: Dictionary, param: Dictionary, arg: Dictionary) -> void:
	var kind: int = param["kind"]
	if kind == GuiScript.P_DEVICE:
		_device(spec, param, arg)
		return
	if arg["k"] == "name":
		if kind == GuiScript.P_CHOICE:
			_choice(param, arg["name"], arg["span"])
		elif kind == GuiScript.P_PAGE:
			GuiScript.error(_diagnostics, GuiScript.TYPE_MISMATCH, arg["span"], "Page names are text: write \"%s\"" % arg["name"])
		else:
			GuiScript.error(_diagnostics, GuiScript.NOT_A_VALUE, arg["span"],
				"'%s' is not a value here. Did you mean $%s or \"%s\"?" % [arg["name"], arg["name"], arg["name"]])
		return

	var t := _infer(arg)
	if not _accepts(kind, t):
		GuiScript.error(_diagnostics, GuiScript.TYPE_MISMATCH, arg["span"],
			"<%s> of '%s' needs %s, got %s" % [param["name"], spec["name"], _kind_name(kind), GuiScript.type_name(t)])
		return
	var c := constant(arg)
	if not c.is_empty():
		_constant_argument(param, arg["span"], c[0])


func _constant_argument(param: Dictionary, span: Vector3i, value: Variant) -> void:
	match int(param["kind"]):
		GuiScript.P_NUMBER:
			if not value is float:
				return
			var n: float = value
			if param.get("integer", false) and n != floorf(n):
				GuiScript.error(_diagnostics, GuiScript.NOT_INTEGER, span,
					"<%s> must be a whole number, got %s" % [param["name"], GuiScript.format_number(n)])
			elif (param.has("min") and n < param["min"]) or (param.has("max") and n > param["max"]):
				GuiScript.error(_diagnostics, GuiScript.OUT_OF_RANGE, span,
					"<%s> must be %s, got %s" % [param["name"], GuiScript.range_text(param), GuiScript.format_number(n)])
		GuiScript.P_HEX:
			if value is String and GuiScript.parse_hex(value) == null:
				GuiScript.error(_diagnostics, GuiScript.INVALID_HEX, span,
					"\"%s\" is not valid hex. Write bytes as pairs of 0-9/A-F, e.g. \"01 A0 FF\"" % value)
		GuiScript.P_CHOICE:
			if value is String:
				_choice(param, value, span)
		GuiScript.P_PAGE:
			var pages: Array = _ctx.get("pages", [])
			if value is String and not pages.has(value):
				GuiScript.error(_diagnostics, GuiScript.UNKNOWN_PAGE, span, "There is no page \"%s\"%s" % [value, GuiScript.suggest(value, pages)])


func _choice(param: Dictionary, value: String, span: Vector3i) -> void:
	var options: Array = param["options"]
	if not options.has(value):
		GuiScript.error(_diagnostics, GuiScript.INVALID_CHOICE, span,
			"'%s' is not valid for <%s>. Use one of: %s" % [value, param["name"], ", ".join(PackedStringArray(options))])


func _device(spec: Dictionary, param: Dictionary, arg: Dictionary) -> void:
	if arg["k"] != "name":
		GuiScript.error(_diagnostics, GuiScript.TYPE_MISMATCH, arg["span"], "<%s> must be a device name such as mixer1" % param["name"])
		_infer(arg)
		return
	var devices: Dictionary = _ctx.get("devices", {})
	var name: String = arg["name"]
	if not devices.has(name):
		GuiScript.error(_diagnostics, GuiScript.UNKNOWN_DEVICE, arg["span"], "Unknown device '%s'%s" % [name, GuiScript.suggest(name, devices.keys())])
		return
	var protocol: String = devices[name]
	var options: Array = param.get("options", [])
	if not options.is_empty() and not options.has(protocol):
		GuiScript.error(_diagnostics, GuiScript.DEVICE_PROTOCOL_MISMATCH, arg["span"],
			"'%s' can't use '%s' (%s); it needs a %s device" % [spec["name"], name, protocol, " / ".join(PackedStringArray(options))])


func _infer_unless_name(expr: Dictionary) -> void:
	if expr["k"] != "name":
		_infer(expr)


## The type of [param expr], reporting what is wrong inside it.
func _infer(expr: Dictionary) -> int:
	match expr["k"]:
		"number":
			return GuiScript.NUMBER
		"bool":
			return GuiScript.BOOL
		"error":
			return GuiScript.ANY
		"string":
			for part: Dictionary in expr["parts"]:
				if part["var"]:
					_lookup(part["value"], part["span"])
			return GuiScript.STRING
		"var":
			return _lookup(expr["name"], expr["span"])
		"name":
			GuiScript.error(_diagnostics, GuiScript.NOT_A_VALUE, expr["span"],
				"'%s' is not a value. Did you mean $%s or \"%s\"?" % [expr["name"], expr["name"], expr["name"]])
			return GuiScript.ANY
		"unary":
			var operand := _infer(expr["operand"])
			var want := GuiScript.BOOL if expr["op"] == GuiScript.T_NOT else GuiScript.NUMBER
			_require(operand, want, expr["operand"], expr["op"])
			return want
		"binary":
			return _infer_binary(expr)
		"call":
			return _infer_call(expr)
	return GuiScript.ANY


func _infer_binary(b: Dictionary) -> int:
	var left := _infer(b["left"])
	var right := _infer(b["right"])
	var op: int = b["op"]
	match op:
		GuiScript.T_PLUS:
			if left == GuiScript.STRING or right == GuiScript.STRING:
				return GuiScript.STRING
			_require(left, GuiScript.NUMBER, b["left"], op)
			_require(right, GuiScript.NUMBER, b["right"], op)
			return GuiScript.ANY if left == GuiScript.ANY or right == GuiScript.ANY else GuiScript.NUMBER
		GuiScript.T_MINUS, GuiScript.T_STAR, GuiScript.T_SLASH, GuiScript.T_PERCENT:
			_require(left, GuiScript.NUMBER, b["left"], op)
			_require(right, GuiScript.NUMBER, b["right"], op)
			if op in [GuiScript.T_SLASH, GuiScript.T_PERCENT]:
				var divisor := constant(b["right"])
				if not divisor.is_empty() and divisor[0] is float and divisor[0] == 0.0:
					GuiScript.error(_diagnostics, GuiScript.DIVISION_BY_ZERO, b["right"]["span"], "Division by zero")
			return GuiScript.NUMBER
		GuiScript.T_LESS, GuiScript.T_LESSEQ, GuiScript.T_GREATER, GuiScript.T_GREATEREQ:
			_require(left, GuiScript.NUMBER, b["left"], op)
			_require(right, GuiScript.NUMBER, b["right"], op)
			return GuiScript.BOOL
		GuiScript.T_EQEQ, GuiScript.T_NOTEQ:
			if left != GuiScript.ANY and right != GuiScript.ANY and left != right:
				GuiScript.error(_diagnostics, GuiScript.TYPE_MISMATCH, b["span"],
					"Can't compare %s with %s" % [GuiScript.type_name(left), GuiScript.type_name(right)])
			return GuiScript.BOOL
	# and, or
	_require(left, GuiScript.BOOL, b["left"], op)
	_require(right, GuiScript.BOOL, b["right"], op)
	return GuiScript.BOOL


func _infer_call(call_node: Dictionary) -> int:
	var types := []
	for a: Dictionary in call_node["args"]:
		types.append(_infer(a))
	var functions: Dictionary = _ctx["functions"]
	var name: String = call_node["name"]
	if not functions.has(name):
		GuiScript.error(_diagnostics, GuiScript.UNKNOWN_FUNCTION, call_node["span"],
			"Unknown function '%s'%s" % [name, GuiScript.suggest(name, functions.keys())])
		return GuiScript.ANY
	var spec: Dictionary = functions[name]
	var params: Array = spec["params"]
	if types.size() != params.size():
		GuiScript.error(_diagnostics, GuiScript.ARGUMENT_COUNT, call_node["span"],
			"%s() takes %d argument(s) but got %d" % [name, params.size(), types.size()])
		return spec["returns"]
	for i in types.size():
		var want: int = params[i]
		if want != GuiScript.ANY and types[i] != GuiScript.ANY and types[i] != want:
			GuiScript.error(_diagnostics, GuiScript.TYPE_MISMATCH, call_node["args"][i]["span"],
				"Argument %d of %s() must be %s, got %s" % [i + 1, name, GuiScript.type_name(want), GuiScript.type_name(types[i])])
	return spec["returns"]


func _lookup(name: String, span: Vector3i) -> int:
	if _vars.has(name):
		return _vars[name]
	GuiScript.error(_diagnostics, GuiScript.UNDEFINED_VARIABLE, span,
		"$%s is not defined%s. Set it first: set $%s = ..." % [name, GuiScript.suggest(name, _vars.keys(), "$"), name])
	_vars[name] = GuiScript.ANY  # report each missing variable once
	return GuiScript.ANY


func _require(actual: int, wanted: int, operand: Dictionary, op: int) -> void:
	if actual != wanted and actual != GuiScript.ANY:
		GuiScript.error(_diagnostics, GuiScript.TYPE_MISMATCH, operand["span"],
			"'%s' needs %s, got %s" % [operator_text(op), GuiScript.type_name(wanted), GuiScript.type_name(actual)])


static func _accepts(kind: int, t: int) -> bool:
	if t == GuiScript.ANY:
		return true
	match kind:
		GuiScript.P_NUMBER: return t == GuiScript.NUMBER
		GuiScript.P_STRING: return t == GuiScript.STRING or t == GuiScript.NUMBER
		GuiScript.P_BOOL: return t == GuiScript.BOOL
		GuiScript.P_PAGE, GuiScript.P_HEX, GuiScript.P_CHOICE: return t == GuiScript.STRING
	return true


static func _kind_name(kind: int) -> String:
	match kind:
		GuiScript.P_NUMBER: return "a number"
		GuiScript.P_BOOL: return "true/false"
		GuiScript.P_STRING, GuiScript.P_PAGE, GuiScript.P_HEX, GuiScript.P_CHOICE: return "text"
	return "a value"


static func operator_text(op: int) -> String:
	match op:
		GuiScript.T_PLUS: return "+"
		GuiScript.T_MINUS: return "-"
		GuiScript.T_STAR: return "*"
		GuiScript.T_SLASH: return "/"
		GuiScript.T_PERCENT: return "%"
		GuiScript.T_LESS: return "<"
		GuiScript.T_LESSEQ: return "<="
		GuiScript.T_GREATER: return ">"
		GuiScript.T_GREATEREQ: return ">="
		GuiScript.T_AND: return "and"
		GuiScript.T_OR: return "or"
		GuiScript.T_NOT: return "not"
	return str(op)


## [param expr]'s value when it is made of literals only, as [value]; [] when
## it involves variables or calls.
static func constant(expr: Dictionary) -> Array:
	match expr["k"]:
		"number", "bool":
			return [expr["value"]]
		"string":
			var text := ""
			for part: Dictionary in expr["parts"]:
				if part["var"]:
					return []
				text += part["value"]
			return [text]
		"unary":
			var o := constant(expr["operand"])
			if o.is_empty():
				return []
			if expr["op"] == GuiScript.T_MINUS and o[0] is float:
				return [-o[0]]
			if expr["op"] == GuiScript.T_NOT and o[0] is bool:
				return [not o[0]]
			return []
		"binary":
			var l := constant(expr["left"])
			if l.is_empty():
				return []
			var r := constant(expr["right"])
			if r.is_empty():
				return []
			return _fold(expr["op"], l[0], r[0])
	return []


static func _fold(op: int, left: Variant, right: Variant) -> Array:
	if op == GuiScript.T_PLUS and (left is String or right is String):
		return [GuiScript.text_of(left) + GuiScript.text_of(right)]
	if left is float and right is float:
		var l: float = left
		var r: float = right
		match op:
			GuiScript.T_PLUS: return [l + r]
			GuiScript.T_MINUS: return [l - r]
			GuiScript.T_STAR: return [l * r]
			GuiScript.T_SLASH: return [l / r] if r != 0.0 else []
			GuiScript.T_PERCENT: return [fmod(l, r)] if r != 0.0 else []
			GuiScript.T_LESS: return [l < r]
			GuiScript.T_LESSEQ: return [l <= r]
			GuiScript.T_GREATER: return [l > r]
			GuiScript.T_GREATEREQ: return [l >= r]
			GuiScript.T_EQEQ: return [l == r]
			GuiScript.T_NOTEQ: return [l != r]
		return []
	if left is bool and right is bool:
		match op:
			GuiScript.T_AND: return [left and right]
			GuiScript.T_OR: return [left or right]
			GuiScript.T_EQEQ: return [left == right]
			GuiScript.T_NOTEQ: return [left != right]
	return []
