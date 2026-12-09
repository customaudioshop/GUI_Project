class_name GuiScriptLexer
extends RefCounted
## GuiScript text -> tokens. A token is {kind, text, span}, plus "num" for a
## number and "parts" for text: [{var: bool, value, span}], where a part with
## var true is a $name to fill in. For a variable token, text is the name
## without "$". Problems go into the diagnostics list; the bad piece is skipped.

var _src: String
var _diagnostics: Array
var _pos := 0
var _line := 1
var _col := 1


func _init(source: String, diagnostics: Array) -> void:
	_src = source
	_diagnostics = diagnostics


func tokenize() -> Array:
	var tokens := []
	while true:
		_skip_space_and_comments()
		if _at_end():
			tokens.append(_token(GuiScript.T_EOF, "", Vector3i(_line, _col, 0)))
			return tokens
		var c := _peek()
		var token: Variant = null
		if c == "\n":
			var start := _here()
			_advance()
			token = _token(GuiScript.T_NEWLINE, "\n", _span_from(start))
		elif c == "\"":
			token = _lex_string()
		elif _is_digit(c):
			token = _lex_number()
		elif _is_ident_start(c):
			token = _lex_identifier()
		elif c == "$":
			token = _lex_variable()
		else:
			token = _lex_operator()
		if token != null:
			tokens.append(token)
	return tokens


func _token(kind: int, text: String, span: Vector3i) -> Dictionary:
	return {"kind": kind, "text": text, "span": span}


func _at_end() -> bool:
	return _pos >= _src.length()


func _peek(offset := 0) -> String:
	return _src[_pos + offset] if _pos + offset < _src.length() else ""


## Where the lexer is: position, line, column.
func _here() -> Vector3i:
	return Vector3i(_pos, _line, _col)


func _span_from(m: Vector3i) -> Vector3i:
	return Vector3i(m.y, m.z, maxi(1, _pos - m.x))


static func _is_digit(c: String) -> bool:
	return c.length() == 1 and c >= "0" and c <= "9"


static func _is_letter(c: String) -> bool:
	return c.length() == 1 and ((c >= "a" and c <= "z") or (c >= "A" and c <= "Z"))


static func _is_hex_digit(c: String) -> bool:
	return _is_digit(c) or (c.length() == 1 and ((c >= "a" and c <= "f") or (c >= "A" and c <= "F")))


static func _is_ident_start(c: String) -> bool:
	return _is_letter(c) or c == "_"


static func _is_ident_part(c: String) -> bool:
	return _is_letter(c) or _is_digit(c) or c == "_"


func _advance() -> String:
	var c := _src[_pos]
	_pos += 1
	if c == "\n":
		_line += 1
		_col = 1
	else:
		_col += 1
	return c


func _match(expected: String) -> bool:
	if _peek() != expected:
		return false
	_advance()
	return true


func _skip_space_and_comments() -> void:
	while not _at_end():
		var c := _peek()
		if c in [" ", "\t", "\r"]:
			_advance()
		elif c == "#":
			while not _at_end() and _peek() != "\n":
				_advance()
		else:
			break


func _lex_identifier() -> Dictionary:
	var start := _here()
	# Dots may join name parts so commands can be grouped: midi.note, dmx.fade
	while _is_ident_part(_peek()) or (_peek() == "." and _is_ident_start(_peek(1))):
		_advance()
	var text := _src.substr(start.x, _pos - start.x)
	return _token(GuiScript.KEYWORDS.get(text, GuiScript.T_IDENT), text, _span_from(start))


func _lex_variable() -> Variant:
	var start := _here()
	_advance()  # $
	if not _is_ident_start(_peek()):
		GuiScript.error(_diagnostics, GuiScript.BAD_VARIABLE_NAME, _span_from(start),
			"'$' must be followed by a variable name, e.g. $value")
		return null
	while _is_ident_part(_peek()):
		_advance()
	return _token(GuiScript.T_VARIABLE, _src.substr(start.x + 1, _pos - start.x - 1), _span_from(start))


func _lex_number() -> Dictionary:
	var start := _here()
	var value := 0.0
	var bad := false
	if _peek() == "0" and _peek(1) in ["x", "X"]:
		_advance()
		_advance()
		var digits_start := _pos
		while _is_hex_digit(_peek()):
			_advance()
		var hex := _src.substr(digits_start, _pos - digits_start)
		if hex.length() > 0 and hex.length() <= 8:
			value = float(hex.hex_to_int())
		else:
			bad = true
	else:
		while _is_digit(_peek()):
			_advance()
		if _peek() == "." and _is_digit(_peek(1)):
			_advance()
			while _is_digit(_peek()):
				_advance()
		value = _src.substr(start.x, _pos - start.x).to_float()

	# "12abc" or "1.2.3" is one bad token, not a number followed by a name.
	if _is_ident_part(_peek()) or _peek() == ".":
		while _is_ident_part(_peek()) or _peek() == ".":
			_advance()
		bad = true

	var text := _src.substr(start.x, _pos - start.x)
	var span := _span_from(start)
	if bad:
		GuiScript.error(_diagnostics, GuiScript.INVALID_NUMBER, span, "'%s' is not a valid number" % text)
		value = 0.0
	var token := _token(GuiScript.T_NUMBER, text, span)
	token["num"] = value
	return token


func _lex_string() -> Dictionary:
	var start := _here()
	_advance()  # opening quote
	var parts := []
	var text := ""
	var text_start := _here()

	while not _at_end() and _peek() != "\"" and _peek() != "\n":
		var c := _peek()
		if c == "\\":
			var esc_start := _here()
			_advance()
			if _at_end() or _peek() == "\n":
				break
			var e := _advance()
			match e:
				"n": text += "\n"
				"t": text += "\t"
				"\"", "\\", "$", "{": text += e
				"x":
					var hex := _src.substr(_pos, 2)
					if hex.length() == 2 and hex.is_valid_hex_number():
						text += char(hex.hex_to_int())
						_advance()
						_advance()
					else:
						GuiScript.error(_diagnostics, GuiScript.INVALID_ESCAPE, _span_from(esc_start),
							"\\x needs two hex digits, e.g. \\x02")
				_:
					GuiScript.error(_diagnostics, GuiScript.INVALID_ESCAPE, _span_from(esc_start),
						"Unknown escape '\\%s'. Use \\n, \\t, \\xHH, \\\", \\\\ or \\$" % e)
					text += e
		elif c == "{" and _src.substr(_pos + 1, 1) == "$":
			# {$name} or {$name:02}: a variable, with its digits (zero padded).
			var var_start := _here()
			_advance()
			_advance()
			var name_start := _pos
			while _is_ident_part(_peek()):
				_advance()
			var name := _src.substr(name_start, _pos - name_start)
			var width := 0
			if _peek() == ":":
				_advance()
				var digits_start := _pos
				while _peek().is_valid_int():
					_advance()
				width = _src.substr(digits_start, _pos - digits_start).to_int()
			if name.is_empty() or _peek() != "}":
				GuiScript.error(_diagnostics, GuiScript.BAD_VARIABLE_NAME, _span_from(var_start),
					"Write {$name} or {$name:02} (digits). Write \\{ for a brace")
				continue
			_advance()
			if not text.is_empty():
				parts.append({"var": false, "value": text, "span": _span_from(text_start)})
				text = ""
			parts.append({"var": true, "value": name, "pad": width, "span": _span_from(var_start)})
			text_start = _here()
		elif c == "$":
			var var_start := _here()
			_advance()
			if not _is_ident_start(_peek()):
				GuiScript.error(_diagnostics, GuiScript.BAD_VARIABLE_NAME, _span_from(var_start),
					"'$' in text must be followed by a variable name. Write \\$ for a dollar sign")
				continue
			while _is_ident_part(_peek()):
				_advance()
			if not text.is_empty():
				parts.append({"var": false, "value": text, "span": _span_from(text_start)})
				text = ""
			parts.append({"var": true, "value": _src.substr(var_start.x + 1, _pos - var_start.x - 1),
				"span": _span_from(var_start)})
			text_start = _here()
		else:
			if text.is_empty():
				text_start = _here()
			text += _advance()
	if not text.is_empty():
		parts.append({"var": false, "value": text, "span": _span_from(text_start)})

	if _peek() == "\"":
		_advance()
	else:
		GuiScript.error(_diagnostics, GuiScript.UNTERMINATED_STRING, _span_from(start), "Text is missing its closing '\"'")

	var token := _token(GuiScript.T_STRING, _src.substr(start.x, _pos - start.x), _span_from(start))
	token["parts"] = parts
	return token


func _lex_operator() -> Variant:
	var start := _here()
	var c := _advance()
	var kind := -1
	match c:
		"+": kind = GuiScript.T_PLUS
		"-": kind = GuiScript.T_MINUS
		"*": kind = GuiScript.T_STAR
		"/": kind = GuiScript.T_SLASH
		"%": kind = GuiScript.T_PERCENT
		"(": kind = GuiScript.T_LPAREN
		")": kind = GuiScript.T_RPAREN
		",": kind = GuiScript.T_COMMA
		"=": kind = GuiScript.T_EQEQ if _match("=") else GuiScript.T_ASSIGN
		"!": kind = GuiScript.T_NOTEQ if _match("=") else -1
		"<": kind = GuiScript.T_LESSEQ if _match("=") else GuiScript.T_LESS
		">": kind = GuiScript.T_GREATEREQ if _match("=") else GuiScript.T_GREATER
	if kind < 0:
		var message := "Use 'not' instead of '!'" if c == "!" else "Unexpected character '%s'" % c
		GuiScript.error(_diagnostics, GuiScript.UNEXPECTED_CHAR, _span_from(start), message)
		return null
	return _token(kind, _src.substr(start.x, _pos - start.x), _span_from(start))
