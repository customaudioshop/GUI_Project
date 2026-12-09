class_name GuiScript
extends RefCounted
## GuiScript: the small language in a widget's "on" scripts.
##
##     set $level = round(scale($value, 0, 1, 0, 255))
##     send main "ZONE $dev $zone $value\n"
##     if $value > 0.5
##         gpio relay 3 on
##     end
##
## Pure GDScript, so it runs wherever Godot does (desktop, Android, iOS, web).
## The pieces:
##   GuiScriptLexer       text -> tokens
##   GuiScriptParser      tokens -> statements (Dictionaries, "k" = kind)
##   GuiScriptValidator   commands, devices, types, ranges, limits
##   GuiScriptInterpreter runs a checked script
## [method check] runs the first three; the Builder calls it while the user
## types, the Player again on load, and nothing with an error ever runs.
##
## Values are float (numbers), String (text) and bool. A source position
## ("span") is Vector3i(line, column, length), counted from 1.

## Token kinds.
enum {
	T_IDENT, T_VARIABLE, T_NUMBER, T_STRING, T_NEWLINE, T_EOF,
	T_PLUS, T_MINUS, T_STAR, T_SLASH, T_PERCENT,
	T_EQEQ, T_NOTEQ, T_LESS, T_LESSEQ, T_GREATER, T_GREATEREQ,
	T_ASSIGN, T_LPAREN, T_RPAREN, T_COMMA,
	T_SET, T_IF, T_ELIF, T_ELSE, T_END, T_REPEAT, T_AND, T_OR, T_NOT, T_TRUE, T_FALSE,
}

const KEYWORDS := {
	"set": T_SET, "if": T_IF, "elif": T_ELIF, "else": T_ELSE, "end": T_END,
	"repeat": T_REPEAT, "and": T_AND, "or": T_OR, "not": T_NOT,
	"true": T_TRUE, "false": T_FALSE,
}

## Value types the checker works out.
enum { NUMBER, STRING, BOOL, ANY }

## Kinds of command parameter.
enum {
	P_NUMBER,
	P_STRING,  ## text; numbers are accepted and converted
	P_BOOL,
	P_ANY,
	P_DEVICE,  ## a bare device name; "options" lists the allowed protocols
	P_PAGE,    ## a page name in quotes
	P_CHOICE,  ## one of "options", bare (on) or quoted
	P_HEX,     ## hex bytes as text, "01 A0 FF"
}

## Stable diagnostic codes. Messages may change; codes do not.
const UNEXPECTED_CHAR := "GS101"
const UNTERMINATED_STRING := "GS102"
const INVALID_ESCAPE := "GS103"
const INVALID_NUMBER := "GS104"
const BAD_VARIABLE_NAME := "GS105"
const UNEXPECTED_TOKEN := "GS201"
const MISSING_END := "GS202"
const STRAY_BLOCK_KEYWORD := "GS203"
const EXPECTED_EXPRESSION := "GS204"
const EXPECTED_LINE_END := "GS205"
const EXPECTED_VARIABLE := "GS206"
const EXPECTED_ASSIGN := "GS207"
const EXPECTED_RPAREN := "GS208"
const UNKNOWN_COMMAND := "GS301"
const ARGUMENT_COUNT := "GS302"
const TYPE_MISMATCH := "GS303"
const OUT_OF_RANGE := "GS304"
const UNKNOWN_DEVICE := "GS305"
const DEVICE_PROTOCOL_MISMATCH := "GS306"
const UNDEFINED_VARIABLE := "GS307"
const UNKNOWN_FUNCTION := "GS308"
const READ_ONLY_VARIABLE := "GS309"
const UNKNOWN_PAGE := "GS310"
const INVALID_HEX := "GS311"
const INVALID_CHOICE := "GS312"
const DIVISION_BY_ZERO := "GS313"
const NOT_INTEGER := "GS314"
const VARIABLE_TYPE_CHANGED := "GS315"
const NOT_A_VALUE := "GS316"
const TOO_MANY_LINES := "GS401"
const NESTING_TOO_DEEP := "GS402"
const REPEAT_NOT_CONSTANT := "GS403"
const REPEAT_OUT_OF_RANGE := "GS404"
const CONSTANT_CONDITION := "GS501"

## Safety limits: every script ends, and quickly.
const MAX_LINES := 500
const MAX_NESTING := 8
const MAX_REPEAT := 1000
const MAX_STEPS := 20000  ## statements one run may execute (nested repeats multiply)

## Device protocol ids, as in the package's "devices".
const TCP := "tcp"
const UDP := "udp"
const SERIAL := "serial"
const ARTNET := "artnet"
const SACN := "sacn"
const DMX_USB := "dmx-usb"
const MIDI := "midi"
const GPIO := "gpio"
const IR := "ir"


## --- parameters, commands, functions ----------------------------------------------

static func p_int(name: String, lo: int, hi: int) -> Dictionary:
	return {"name": name, "kind": P_NUMBER, "min": float(lo), "max": float(hi), "integer": true}


static func p_text(name: String) -> Dictionary:
	return {"name": name, "kind": P_STRING}


static func p_bool(name: String) -> Dictionary:
	return {"name": name, "kind": P_BOOL}


static func p_any(name: String) -> Dictionary:
	return {"name": name, "kind": P_ANY}


static func p_page(name: String) -> Dictionary:
	return {"name": name, "kind": P_PAGE}


static func p_hex(name: String) -> Dictionary:
	return {"name": name, "kind": P_HEX}


static func p_device(name: String, protocols: Array) -> Dictionary:
	return {"name": name, "kind": P_DEVICE, "options": protocols}


static func p_choice(name: String, values: Array) -> Dictionary:
	return {"name": name, "kind": P_CHOICE, "options": values}


## Adds command [param name] to [param commands] (name -> spec).
static func add_command(commands: Dictionary, name: String, description: String, params: Array) -> void:
	assert(not commands.has(name), "Command '%s' is already registered" % name)
	commands[name] = {"name": name, "description": description, "params": params}


## "dmx <device> <channel> <value>"
static func usage(spec: Dictionary) -> String:
	var parts := PackedStringArray([spec["name"]])
	for p: Dictionary in spec["params"]:
		parts.append("<%s>" % p["name"])
	return " ".join(parts)


## The commands every player supports: name -> {name, description, params}.
static func built_in_commands() -> Dictionary:
	var stream := [TCP, UDP, SERIAL]
	var dmx := [ARTNET, SACN, DMX_USB]
	var r := {}
	add_command(r, "send", "Send text to a TCP/UDP/serial device",
		[p_device("device", stream), p_text("data")])
	add_command(r, "sendhex", "Send raw bytes written as hex, e.g. \"01 A0 FF\"",
		[p_device("device", stream), p_hex("bytes")])
	add_command(r, "dmx", "Set one DMX channel",
		[p_device("device", dmx), p_int("channel", 1, 512), p_int("value", 0, 255)])
	add_command(r, "dmx.fade", "Fade one DMX channel to a value over time",
		[p_device("device", dmx), p_int("channel", 1, 512), p_int("value", 0, 255), p_int("ms", 0, 60000)])
	add_command(r, "midi.note", "Send a MIDI note-on (velocity 0 = note-off)",
		[p_device("device", [MIDI]), p_int("channel", 1, 16), p_int("note", 0, 127), p_int("velocity", 0, 127)])
	add_command(r, "midi.cc", "Send a MIDI control change",
		[p_device("device", [MIDI]), p_int("channel", 1, 16), p_int("controller", 0, 127), p_int("value", 0, 127)])
	add_command(r, "midi.pc", "Send a MIDI program change",
		[p_device("device", [MIDI]), p_int("channel", 1, 16), p_int("program", 0, 127)])
	add_command(r, "gpio", "Set a GPIO output pin",
		[p_device("device", [GPIO]), p_int("pin", 0, 63), p_choice("state", ["on", "off"])])
	add_command(r, "ir", "Blast a learned IR code", [p_device("device", [IR]), p_text("code")])
	add_command(r, "net", "Send text over the network connection, exactly as written. \\xHH writes a byte: net \"\\x02INPU{$ch:02}{$value:02}\\x03\"",
		[p_text("data")])
	add_command(r, "wait", "Pause the script (milliseconds)", [p_int("ms", 0, 60000)])
	add_command(r, "page", "Switch to another page", [p_page("name")])
	add_command(r, "log", "Write a message to the player log", [p_any("message")])
	add_command(r, "quit", "Quit the app", [])
	return r


## Pure functions usable in expressions: name -> {name, params (types), returns, description}.
static func built_in_functions() -> Dictionary:
	var r := {}
	var add := func(name: String, returns: int, description: String, params: Array) -> void:
		r[name] = {"name": name, "params": params, "returns": returns, "description": description}
	add.call("clamp", NUMBER, "Limit a value to a range: clamp(value, min, max)", [NUMBER, NUMBER, NUMBER])
	add.call("min", NUMBER, "Smaller of two numbers", [NUMBER, NUMBER])
	add.call("max", NUMBER, "Larger of two numbers", [NUMBER, NUMBER])
	add.call("round", NUMBER, "Round to the nearest whole number", [NUMBER])
	add.call("floor", NUMBER, "Round down", [NUMBER])
	add.call("ceil", NUMBER, "Round up", [NUMBER])
	add.call("abs", NUMBER, "Absolute value", [NUMBER])
	add.call("scale", NUMBER, "Map a value between ranges: scale(value, inMin, inMax, outMin, outMax)",
		[NUMBER, NUMBER, NUMBER, NUMBER, NUMBER])
	add.call("pad", STRING, "A whole number as text with leading zeros: pad(7, 2) is \"07\"", [NUMBER, NUMBER])
	add.call("str", STRING, "Convert to text", [ANY])
	add.call("num", NUMBER, "Convert text to a number", [STRING])
	return r


## What a script is checked against. [param devices]: name -> protocol id;
## [param pages]: names a script may write; [param variables]: read-only
## variables the player provides, name (without $) -> type.
static func context(devices := {}, pages: Array = [], variables := {}) -> Dictionary:
	return {
		"commands": built_in_commands(),
		"functions": built_in_functions(),
		"devices": devices,
		"pages": pages,
		"variables": variables,
	}


## --- checking ---------------------------------------------------------------------

## Checks [param source] against [param ctx] (see [method context]). Returns
## {"ast": statements, "diagnostics": [...], "valid": no errors}. Each
## diagnostic is {severity ("error" / "warning"), code, message, line, column,
## length}, in source order.
static func check(source: String, ctx: Dictionary) -> Dictionary:
	var diagnostics := []
	var lines := source.count("\n") + 1
	if lines > MAX_LINES:
		error(diagnostics, TOO_MANY_LINES, Vector3i(1, 1, 0),
			"Script has %d lines; the limit is %d" % [lines, MAX_LINES])
		return {"ast": [], "diagnostics": diagnostics, "valid": false}
	var tokens := GuiScriptLexer.new(source, diagnostics).tokenize()
	var ast := GuiScriptParser.new(tokens, diagnostics).parse_script()
	GuiScriptValidator.new(ctx, diagnostics).validate(ast)
	diagnostics = sorted(diagnostics)
	return {"ast": ast, "diagnostics": diagnostics, "valid": is_valid(diagnostics)}


static func is_valid(diagnostics: Array) -> bool:
	return diagnostics.all(func(d: Dictionary) -> bool: return d["severity"] != "error")


static func error(into: Array, code: String, span: Vector3i, message: String) -> void:
	into.append(_diagnostic("error", code, span, message, into.size()))


static func warning(into: Array, code: String, span: Vector3i, message: String) -> void:
	into.append(_diagnostic("warning", code, span, message, into.size()))


static func _diagnostic(severity: String, code: String, span: Vector3i, message: String, order: int) -> Dictionary:
	return {"severity": severity, "code": code, "message": message,
		"line": span.x, "column": span.y, "length": span.z, "_order": order}


## By line, then column; reports at the same place keep the order they were made in.
static func sorted(diagnostics: Array) -> Array:
	var out := diagnostics.duplicate()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["line"] != b["line"]:
			return a["line"] < b["line"]
		if a["column"] != b["column"]:
			return a["column"] < b["column"]
		return a["_order"] < b["_order"])
	for d: Dictionary in out:
		d.erase("_order")
	return out


## --- helpers ------------------------------------------------------------------------

## From the start of [param a] to the end of [param b] (same line only).
static func span_to(a: Vector3i, b: Vector3i) -> Vector3i:
	return Vector3i(a.x, a.y, b.y + b.z - a.y) if a.x == b.x else a


## A number as a script writes it: 128, 2.5, -0.25.
static func format_number(n: float) -> String:
	if is_equal_approx(n, roundf(n)) and absf(n) < 1e15:
		return str(int(roundf(n)))
	return str(n)


## Any value as text: numbers as above, true/false.
static func text_of(v: Variant) -> String:
	if v is float or v is int:
		return format_number(float(v))
	if v is bool:
		return "true" if v else "false"
	return str(v)


static func type_name(t: int) -> String:
	match t:
		NUMBER: return "a number"
		STRING: return "text"
		BOOL: return "true/false"
	return "a value"


## "from 0 to 255", "at least 1" …
static func range_text(p: Dictionary) -> String:
	if p.has("min") and p.has("max"):
		return "from %s to %s" % [format_number(p["min"]), format_number(p["max"])]
	if p.has("min"):
		return "at least " + format_number(p["min"])
	if p.has("max"):
		return "at most " + format_number(p["max"])
	return "any number"


## "01 A0 FF" or "01A0FF" as bytes; null when it is not valid hex (each byte two digits).
static func parse_hex(text: String) -> Variant:
	var digits := text.replace(" ", "")
	if digits.is_empty() or digits.length() % 2 != 0 or not digits.is_valid_hex_number(false):
		return null
	return digits.hex_decode()


## ". Did you mean 'send'?" for the candidate closest to [param name], or "".
static func suggest(name: String, candidates: Array, prefix := "") -> String:
	var best := ""
	var best_distance := 1 << 30
	for c: String in candidates:
		var d := _levenshtein(name.to_lower(), c.to_lower())
		if d < best_distance:
			best = c
			best_distance = d
	if not best.is_empty() and best_distance <= mini(2, name.length() - 1):
		return ". Did you mean '%s%s'?" % [prefix, best]
	return ""


static func _levenshtein(a: String, b: String) -> int:
	var row := PackedInt32Array()
	for j in b.length() + 1:
		row.append(j)
	for i in range(1, a.length() + 1):
		var diagonal := row[0]
		row[0] = i
		for j in range(1, b.length() + 1):
			var above := row[j]
			var cost := 0 if a[i - 1] == b[j - 1] else 1
			row[j] = mini(mini(row[j] + 1, row[j - 1] + 1), diagonal + cost)
			diagonal = above
	return row[b.length()]
