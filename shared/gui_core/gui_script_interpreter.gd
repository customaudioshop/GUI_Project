class_name GuiScriptInterpreter
extends RefCounted
## Runs one checked GuiScript. The checker cannot know values such as $value,
## so every command argument is checked again here against its parameter.
## Scripts always end: repeat counts are fixed, there is no while, and the
## number of statements run is capped (GuiScript.MAX_STEPS).
##
## [member execute] gets each command (name, checked arguments: numbers as
## float, text, bool, a device or choice as its name). "wait" pauses on a
## SceneTree timer; [member cancelled] is asked before each statement and
## after each wait, and true ends the run quietly.
##
## A run stops at the first problem; run() then returns
## {"message", "line", "column"}, else {}. GDScript has no exceptions, so a
## problem is kept in _error and every step returns as soon as it is set.

var execute: Callable                    ## func(command: String, args: Array)
var cancelled: Callable = func() -> bool: return false

var _ctx: Dictionary
var _vars := {}
var _steps := 0
var _error := {}
var _stopped := false


func _init(ctx: Dictionary) -> void:
	_ctx = ctx


## Checks [param source] and runs it with [param variables] (name -> value).
## Nothing runs when the check finds an error; that error is returned.
func run_source(source: String, variables: Dictionary) -> Dictionary:
	var result := GuiScript.check(source, _ctx)
	if not result["valid"]:
		for d: Dictionary in result["diagnostics"]:
			if d["severity"] == "error":
				return {"message": "%s: %s" % [d["code"], d["message"]], "line": d["line"], "column": d["column"]}
	return await run(result["ast"], variables)


## Runs parsed statements. A coroutine when the script waits.
func run(ast: Array, variables: Dictionary) -> Dictionary:
	_vars = variables.duplicate()
	for key: String in _vars:
		if _vars[key] is int:
			_vars[key] = float(_vars[key])
	_steps = 0
	_error = {}
	_stopped = false
	await _block(ast)
	return _error


func _done() -> bool:
	return _stopped or not _error.is_empty()


func _fail(span: Vector3i, message: String) -> Variant:
	if _error.is_empty():
		_error = {"message": message, "line": span.x, "column": span.y}
	return null


func _block(body: Array) -> void:
	for stmt: Dictionary in body:
		if _done():
			return
		if cancelled.call():
			_stopped = true
			return
		_steps += 1
		if _steps > GuiScript.MAX_STEPS:
			_fail(stmt["span"], "The script ran more than %d statements and was stopped" % GuiScript.MAX_STEPS)
			return
		await _statement(stmt)


func _statement(stmt: Dictionary) -> void:
	match stmt["k"]:
		"set":
			var v: Variant = _eval(stmt["value"])
			if not _done():
				_vars[stmt["name"]] = v
		"if":
			for branch: Dictionary in stmt["branches"]:
				var c: Variant = _eval(branch["cond"])
				if _done():
					return
				if c is bool and c:
					await _block(branch["body"])
					return
			if stmt["else"] != null:
				await _block(stmt["else"])
		"repeat":
			var n: Variant = _eval(stmt["count"])
			if _done():
				return
			for i in int(n):
				await _block(stmt["body"])
				if _done():
					return
		"command":
			await _command(stmt)


func _command(stmt: Dictionary) -> void:
	var commands: Dictionary = _ctx["commands"]
	var name: String = stmt["name"]
	if not commands.has(name):
		_fail(stmt["span"], "Unknown command '%s'" % name)
		return
	var spec: Dictionary = commands[name]
	var params: Array = spec["params"]
	if stmt["args"].size() != params.size():
		_fail(stmt["span"], "'%s' takes %d argument(s)" % [name, params.size()])
		return
	var args := []
	for i in params.size():
		var a: Variant = _checked_argument(spec, params[i], stmt["args"][i])
		if _done():
			return
		args.append(a)
	if name == "wait":
		var tree := Engine.get_main_loop() as SceneTree
		if tree:
			# A timer counts frame time, so one slow frame would end the wait
			# early: go by the clock and wait again for what is left.
			var until := Time.get_ticks_usec() + int(args[0] * 1000.0)
			var left := until - Time.get_ticks_usec()
			while left > 0 and not cancelled.call():
				await tree.create_timer(left / 1000000.0).timeout
				left = until - Time.get_ticks_usec()
		if cancelled.call():
			_stopped = true
	elif execute.is_valid():
		execute.call(name, args)


func _checked_argument(spec: Dictionary, param: Dictionary, arg: Dictionary) -> Variant:
	# A bare name is a device or a choice; anything else is a value.
	var value: Variant = arg["name"] if arg["k"] == "name" else _eval(arg)
	if _done():
		return null
	var pname: String = param["name"]
	match int(param["kind"]):
		GuiScript.P_NUMBER:
			if not value is float:
				return _fail(arg["span"], "<%s> needs a number" % pname)
			var n: float = value
			if param.get("integer", false) and n != floorf(n):
				return _fail(arg["span"], "<%s> must be a whole number, got %s. Round it, e.g. round(...)" % [pname, GuiScript.format_number(n)])
			if (param.has("min") and n < param["min"]) or (param.has("max") and n > param["max"]):
				return _fail(arg["span"], "<%s> of '%s' must be %s, got %s" % [pname, spec["name"], GuiScript.range_text(param), GuiScript.format_number(n)])
			return n
		GuiScript.P_BOOL:
			return value if value is bool else _fail(arg["span"], "<%s> needs true/false" % pname)
		GuiScript.P_STRING:
			return GuiScript.text_of(value) if value is String or value is float else _fail(arg["span"], "<%s> needs text" % pname)
		GuiScript.P_ANY:
			return value
		GuiScript.P_DEVICE:
			var devices: Dictionary = _ctx.get("devices", {})
			if not value is String or not devices.has(value):
				return _fail(arg["span"], "Unknown device '%s'" % GuiScript.text_of(value))
			var options: Array = param.get("options", [])
			if not options.is_empty() and not options.has(devices[value]):
				return _fail(arg["span"], "'%s' can't use '%s' (%s)" % [spec["name"], value, devices[value]])
			return value
		GuiScript.P_PAGE:
			if not value is String or not _ctx.get("pages", []).has(value):
				return _fail(arg["span"], "There is no page \"%s\"" % GuiScript.text_of(value))
			return value
		GuiScript.P_CHOICE:
			var options: Array = param["options"]
			if not value is String or not options.has(value):
				return _fail(arg["span"], "'%s' is not valid for <%s>. Use one of: %s" % [
					GuiScript.text_of(value), pname, ", ".join(PackedStringArray(options))])
			return value
		GuiScript.P_HEX:
			if not value is String or GuiScript.parse_hex(value) == null:
				return _fail(arg["span"], "\"%s\" is not valid hex" % GuiScript.text_of(value))
			return value
	return value


func _eval(expr: Dictionary) -> Variant:
	match expr["k"]:
		"number", "bool":
			return expr["value"]
		"string":
			var text := ""
			for part: Dictionary in expr["parts"]:
				if part["var"]:
					var v: Variant = _lookup(part["value"], part["span"])
					if _done():
						return null
					if v is float and int(part.get("pad", 0)) > 0:
						var n := int(v)
						text += ("-" if n < 0 else "") + str(absi(n)).pad_zeros(int(part["pad"]))
					else:
						text += GuiScript.text_of(v)
				else:
					text += part["value"]
			return text
		"var":
			return _lookup(expr["name"], expr["span"])
		"unary":
			var o: Variant = _eval(expr["operand"])
			if _done():
				return null
			if expr["op"] == GuiScript.T_NOT:
				return not o if o is bool else _fail(expr["span"], "'not' needs true/false")
			return -o if o is float else _fail(expr["span"], "'-' needs a number")
		"binary":
			return _binary(expr)
		"call":
			return _call(expr)
	return _fail(expr["span"], "This cannot be evaluated")


func _lookup(name: String, span: Vector3i) -> Variant:
	if _vars.has(name):
		return _vars[name]
	return _fail(span, "$%s has no value" % name)


func _binary(b: Dictionary) -> Variant:
	var op: int = b["op"]
	# and / or stop early: the right side is not worked out when it can't matter.
	if op == GuiScript.T_AND or op == GuiScript.T_OR:
		var lv: Variant = _eval(b["left"])
		if _done():
			return null
		var l_true: bool = lv is bool and lv
		if op == GuiScript.T_AND and not l_true:
			return false
		if op == GuiScript.T_OR and l_true:
			return true
		var rv: Variant = _eval(b["right"])
		if _done():
			return null
		return rv is bool and rv

	var left: Variant = _eval(b["left"])
	if _done():
		return null
	var right: Variant = _eval(b["right"])
	if _done():
		return null
	if op == GuiScript.T_PLUS and (left is String or right is String):
		return GuiScript.text_of(left) + GuiScript.text_of(right)
	if op == GuiScript.T_EQEQ:
		return _same(left, right)
	if op == GuiScript.T_NOTEQ:
		return not _same(left, right)
	if not (left is float and right is float):
		return _fail(b["span"], "That calculation needs numbers")
	var l: float = left
	var r: float = right
	match op:
		GuiScript.T_PLUS: return l + r
		GuiScript.T_MINUS: return l - r
		GuiScript.T_STAR: return l * r
		GuiScript.T_SLASH:
			return l / r if r != 0.0 else _fail(b["right"]["span"], "Division by zero")
		GuiScript.T_PERCENT:
			return fmod(l, r) if r != 0.0 else _fail(b["right"]["span"], "Division by zero")
		GuiScript.T_LESS: return l < r
		GuiScript.T_LESSEQ: return l <= r
		GuiScript.T_GREATER: return l > r
		GuiScript.T_GREATEREQ: return l >= r
	return _fail(b["span"], "Unknown operator")


## Equal values of the same type (text is never equal to a number).
static func _same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b


func _call(call_node: Dictionary) -> Variant:
	var a := []
	for arg: Dictionary in call_node["args"]:
		var v: Variant = _eval(arg)
		if _done():
			return null
		a.append(v)
	var name: String = call_node["name"]
	match name:
		"str":
			return GuiScript.text_of(a[0])
		"num":
			if a[0] is String and (a[0] as String).strip_edges().is_valid_float():
				return (a[0] as String).strip_edges().to_float()
			return _fail(call_node["args"][0]["span"], "\"%s\" is not a number" % GuiScript.text_of(a[0]))
	for i in a.size():
		if not a[i] is float:
			return _fail(call_node["args"][i]["span"], "%s() needs a number" % name)
	match name:
		"clamp": return clampf(a[0], minf(a[1], a[2]), maxf(a[1], a[2]))
		"min": return minf(a[0], a[1])
		"max": return maxf(a[0], a[1])
		"round": return float(roundf(a[0]))  # halves away from zero, as C#'s AwayFromZero
		"floor": return floorf(a[0])
		"ceil": return ceilf(a[0])
		"abs": return absf(a[0])
		"pad":
			var digits := clampi(int(a[1]), 1, 16)
			var n := int(a[0])
			return ("-" if n < 0 else "") + str(absi(n)).pad_zeros(digits)
		"scale":
			if a[1] == a[2]:
				return _fail(call_node["span"], "scale() needs inMin and inMax to differ")
			return a[3] + (a[0] - a[1]) * (a[4] - a[3]) / (a[2] - a[1])
	return _fail(call_node["span"], "Unknown function '%s'" % name)
