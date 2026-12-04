class_name GuiScriptParser
extends RefCounted
## GuiScript tokens -> statements. Each node is a Dictionary with "k" (its
## kind) and "span":
##
##   statements  {k: "command", name, args}        dmx light1 1 255
##               {k: "set", name, value}           set $level = $value * 2
##               {k: "if", branches: [{cond, body}], else (Array or null)}
##               {k: "repeat", count, body}
##   values      {k: "number", value}  {k: "string", parts}  {k: "bool", value}
##               {k: "var", name}      {k: "name", name} (a bare word: device, choice)
##               {k: "unary", op, operand}  {k: "binary", op, left, right}
##               {k: "call", name, args}    {k: "error"} (did not parse; reported)
##
## On a syntax error the rest of the line is skipped and parsing goes on, so
## every line's problems are reported at once. (GDScript has no exceptions: a
## function that hits an error sets _failed and returns null, and every caller
## returns at once until a line or block boundary clears it.)

var _tokens: Array
var _diagnostics: Array
var _i := 0
var _failed := false


func _init(tokens: Array, diagnostics: Array) -> void:
	_tokens = tokens
	_diagnostics = diagnostics


func parse_script() -> Array:
	var body := []
	while true:
		_statements_into(body)
		if _check(GuiScript.T_EOF):
			break
		# elif / else / end with no open block
		var stray := _advance()
		GuiScript.error(_diagnostics, GuiScript.STRAY_BLOCK_KEYWORD, stray["span"],
			"'%s' has no matching 'if' or 'repeat'" % stray["text"])
		_skip_line()
	return body


func _current() -> Dictionary:
	return _tokens[_i]


func _next() -> Dictionary:
	return _tokens[mini(_i + 1, _tokens.size() - 1)]


func _check(kind: int) -> bool:
	return _current()["kind"] == kind


func _at_line_end() -> bool:
	return _current()["kind"] in [GuiScript.T_NEWLINE, GuiScript.T_EOF]


func _advance() -> Dictionary:
	var token := _current()
	if token["kind"] != GuiScript.T_EOF:
		_i += 1
	return token


func _skip_line() -> void:
	while not _at_line_end():
		_advance()


## Reports a syntax error and starts unwinding to the end of the line.
func _fail(code: String, span: Vector3i, message: String) -> Variant:
	GuiScript.error(_diagnostics, code, span, message)
	_failed = true
	return null


## Statements until the end of the script or a block word (elif / else / end).
func _statements_into(list: Array) -> void:
	while true:
		while _check(GuiScript.T_NEWLINE):
			_advance()
		if _current()["kind"] in [GuiScript.T_EOF, GuiScript.T_ELIF, GuiScript.T_ELSE, GuiScript.T_END]:
			return
		var stmt: Variant = _statement()
		if _failed:
			_failed = false
			_skip_line()
		else:
			list.append(stmt)


func _block() -> Array:
	var list := []
	_statements_into(list)
	return list


func _statement() -> Variant:
	var t := _current()
	match t["kind"]:
		GuiScript.T_SET: return _parse_set()
		GuiScript.T_IF: return _parse_if()
		GuiScript.T_REPEAT: return _parse_repeat()
		GuiScript.T_IDENT: return _parse_command()
		GuiScript.T_VARIABLE:
			return _fail(GuiScript.UNEXPECTED_TOKEN, t["span"], "To change a variable write: set $%s = ..." % t["text"])
	return _fail(GuiScript.UNEXPECTED_TOKEN, t["span"], "Expected a command, got " + _describe(t))


func _parse_set() -> Variant:
	var keyword := _advance()
	if not _check(GuiScript.T_VARIABLE):
		return _fail(GuiScript.EXPECTED_VARIABLE, _current()["span"], "Expected a variable after 'set', e.g. set $level = 10")
	var variable := _advance()
	if not _check(GuiScript.T_ASSIGN):
		return _fail(GuiScript.EXPECTED_ASSIGN, _current()["span"], "Expected '=' after $" + variable["text"])
	_advance()
	var value: Variant = _expression()
	if _failed:
		return null
	_expect_line_end()
	if _failed:
		return null
	return {"k": "set", "name": variable["text"], "value": value, "span": GuiScript.span_to(keyword["span"], value["span"])}


func _parse_if() -> Dictionary:
	var keyword := _advance()
	var branches := []
	var condition := _header_expression()
	branches.append({"cond": condition, "body": _block()})
	while _check(GuiScript.T_ELIF):
		_advance()
		var elif_condition := _header_expression()
		branches.append({"cond": elif_condition, "body": _block()})
	var else_body: Variant = null
	if _check(GuiScript.T_ELSE):
		_advance()
		_expect_line_end_or_skip()
		else_body = _block()
	_close_block(keyword)
	return {"k": "if", "branches": branches, "else": else_body, "span": keyword["span"]}


func _parse_repeat() -> Dictionary:
	var keyword := _advance()
	var count := _header_expression()
	var body := _block()
	_close_block(keyword)
	return {"k": "repeat", "count": count, "body": body, "span": keyword["span"]}


func _parse_command() -> Variant:
	var name := _advance()
	var args := []
	while not _at_line_end():
		var arg: Variant = _argument()
		if _failed:
			return null
		args.append(arg)
	return {"k": "command", "name": name["text"], "args": args, "span": name["span"]}


## Command arguments are single values separated by spaces, so calculations
## go in parentheses: dmx light1 1 ($value * 2). A "-" before a number is fine.
func _argument() -> Variant:
	if _check(GuiScript.T_MINUS) and _next()["kind"] == GuiScript.T_NUMBER:
		var minus := _advance()
		var number := _advance()
		return {"k": "number", "value": -number["num"], "span": GuiScript.span_to(minus["span"], number["span"])}
	if _is_binary_operator(_current()["kind"]):
		return _fail(GuiScript.UNEXPECTED_TOKEN, _current()["span"],
			"Unexpected '%s'. Put calculations in parentheses, e.g. dmx light1 1 ($value * 2)" % _current()["text"])
	return _primary()


## The condition after if / elif or the count after repeat. A problem here
## is dealt with on the spot, so the block below still gets checked.
func _header_expression() -> Dictionary:
	var expr: Variant = _expression()
	if not _failed:
		_expect_line_end()
	if _failed:
		_failed = false
		var span: Vector3i = _current()["span"]
		_skip_line()
		return {"k": "error", "span": span}
	return expr


func _close_block(opener: Dictionary) -> void:
	if _check(GuiScript.T_END):
		_advance()
		_expect_line_end_or_skip()
		return
	GuiScript.error(_diagnostics, GuiScript.MISSING_END, opener["span"],
		"'%s' on line %d is missing its 'end'" % [opener["text"], opener["span"].x])


func _expect_line_end() -> void:
	if not _at_line_end():
		_fail(GuiScript.EXPECTED_LINE_END, _current()["span"], "Unexpected %s; expected end of line" % _describe(_current()))


func _expect_line_end_or_skip() -> void:
	_expect_line_end()
	if _failed:
		_failed = false
		_skip_line()


## --- expressions ---------------------------------------------------------------
## Lowest first: or, and, not, comparison, + -, * / %, unary -, primary.

func _expression() -> Variant:
	return _binary_chain(0)


## Levels of left-to-right binary operators; comparison does not chain.
const _LEVELS := [
	[GuiScript.T_OR],
	[GuiScript.T_AND],
	"not",
	[GuiScript.T_EQEQ, GuiScript.T_NOTEQ, GuiScript.T_LESS, GuiScript.T_LESSEQ,
		GuiScript.T_GREATER, GuiScript.T_GREATEREQ],
	[GuiScript.T_PLUS, GuiScript.T_MINUS],
	[GuiScript.T_STAR, GuiScript.T_SLASH, GuiScript.T_PERCENT],
	"unary",
]
const _COMPARISON_LEVEL := 3


func _binary_chain(level: int) -> Variant:
	var ops: Variant = _LEVELS[level]
	if ops is String:
		var prefix: int = GuiScript.T_NOT if ops == "not" else GuiScript.T_MINUS
		if not _check(prefix):
			return _binary_chain(level + 1) if level + 1 < _LEVELS.size() else _primary()
		var op := _advance()
		var operand: Variant = _binary_chain(level)
		if _failed:
			return null
		return {"k": "unary", "op": op["kind"], "operand": operand, "span": GuiScript.span_to(op["span"], operand["span"])}

	var left: Variant = _binary_chain(level + 1)
	if _failed:
		return null
	while _current()["kind"] in ops:
		var op := _advance()
		var right: Variant = _binary_chain(level + 1)
		if _failed:
			return null
		left = {"k": "binary", "op": op["kind"], "left": left, "right": right,
			"span": GuiScript.span_to(left["span"], right["span"])}
		if level == _COMPARISON_LEVEL:
			break
	return left


func _primary() -> Variant:
	var token := _current()
	match token["kind"]:
		GuiScript.T_NUMBER:
			_advance()
			return {"k": "number", "value": token["num"], "span": token["span"]}
		GuiScript.T_STRING:
			_advance()
			return {"k": "string", "parts": token["parts"], "span": token["span"]}
		GuiScript.T_TRUE, GuiScript.T_FALSE:
			_advance()
			return {"k": "bool", "value": token["kind"] == GuiScript.T_TRUE, "span": token["span"]}
		GuiScript.T_VARIABLE:
			_advance()
			return {"k": "var", "name": token["text"], "span": token["span"]}
		GuiScript.T_IDENT:
			_advance()
			# "clamp(" is a call; "light1 (" is a name, then a value in parentheses.
			if _check(GuiScript.T_LPAREN) and _adjacent(token, _current()):
				return _call(token)
			return {"k": "name", "name": token["text"], "span": token["span"]}
		GuiScript.T_LPAREN:
			_advance()
			var inner: Variant = _expression()
			if _failed:
				return null
			if not _check(GuiScript.T_RPAREN):
				return _fail(GuiScript.EXPECTED_RPAREN, _current()["span"], "Expected ')'")
			_advance()
			return inner
	return _fail(GuiScript.EXPECTED_EXPRESSION, token["span"], "Expected a value, got " + _describe(token))


func _call(name: Dictionary) -> Variant:
	_advance()  # (
	var args := []
	if not _check(GuiScript.T_RPAREN):
		while true:
			var arg: Variant = _expression()
			if _failed:
				return null
			args.append(arg)
			if not _check(GuiScript.T_COMMA):
				break
			_advance()
	if not _check(GuiScript.T_RPAREN):
		return _fail(GuiScript.EXPECTED_RPAREN, _current()["span"], "Expected ')' to close %s(" % name["text"])
	var close := _advance()
	return {"k": "call", "name": name["text"], "args": args, "span": GuiScript.span_to(name["span"], close["span"])}


static func _adjacent(a: Dictionary, b: Dictionary) -> bool:
	var sa: Vector3i = a["span"]
	var sb: Vector3i = b["span"]
	return sa.x == sb.x and sa.y + sa.z == sb.y


static func _is_binary_operator(kind: int) -> bool:
	return kind in [GuiScript.T_PLUS, GuiScript.T_MINUS, GuiScript.T_STAR, GuiScript.T_SLASH, GuiScript.T_PERCENT, GuiScript.T_EQEQ, GuiScript.T_NOTEQ,
		GuiScript.T_LESS, GuiScript.T_LESSEQ, GuiScript.T_GREATER, GuiScript.T_GREATEREQ, GuiScript.T_AND, GuiScript.T_OR, GuiScript.T_ASSIGN]


static func _describe(token: Dictionary) -> String:
	match token["kind"]:
		GuiScript.T_NEWLINE: return "end of line"
		GuiScript.T_EOF: return "end of script"
		GuiScript.T_VARIABLE: return "'$%s'" % token["text"]
	return "'%s'" % token["text"]
