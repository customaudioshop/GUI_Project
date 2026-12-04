extends SceneTree
## GuiScript tests (checker and interpreter). From the repo root:
##
##   godot --headless --path gui-builder --script ../shared/tests/test_guiscript.gd
##
## (Windows: the same, with the path to Godot_v4.x.exe.) Ends with
## "N failed" and exit code 1 when anything fails.

var _failed := 0
var _passed := 0


func _init() -> void:
	# The main loop is set once _init returns; "wait" needs it.
	await process_frame
	_checker_tests()
	await _interpreter_tests()
	print("\n%d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _ok(cond: bool, what: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL  ", what)


## --- checker ------------------------------------------------------------------------

func _ctx() -> Dictionary:
	return GuiScript.context(
		{"mixer1": GuiScript.TCP, "light1": GuiScript.ARTNET, "synth": GuiScript.MIDI, "relay": GuiScript.GPIO, "tv": GuiScript.IR},
		["main", "scene2"],
		{"value": GuiScript.NUMBER})


func _check(source: String, ctx := {}) -> Dictionary:
	return GuiScript.check(source, ctx if not ctx.is_empty() else _ctx())


func _valid(source: String, what: String) -> void:
	var r := _check(source)
	_ok(r["valid"], "%s: %s" % [what, r["diagnostics"]])


## The one diagnostic [param source] gives must have [param code]; returns it.
func _single(source: String, code: String, what := "") -> Dictionary:
	var d: Array = _check(source)["diagnostics"]
	var label := what if not what.is_empty() else source.replace("\n", "\\n")
	if d.size() != 1 or d[0]["code"] != code:
		_ok(false, "%s: expected one %s, got %s" % [label, code, d])
		return {"message": "", "line": 0, "column": 0, "length": 0}
	_ok(true, label)
	return d[0]


func _checker_tests() -> void:
	_valid("""# Fader moved: set mixer volume and light level
set $level = round(scale($value, 0, 1, 0, 255))
send mixer1 "SET CH1 VOL $level\\n"
dmx light1 1 ($level)
sendhex mixer1 "01 A0 FF"

if $value > 0.5
	gpio relay 3 on
elif $value > 0.2
	midi.cc synth 1 7 (round($value * 127))
else
	gpio relay 3 off
end

repeat 3
	ir tv "power"
	wait 200
end
page "scene2"
""", "full example")
	_valid("", "empty script")

	var d := _single("sned mixer1 \"hi\"", GuiScript.UNKNOWN_COMMAND)
	_ok("'send'" in d["message"], "unknown command suggests send")
	_ok(d["line"] == 1 and d["column"] == 1 and d["length"] == 4, "unknown command span %s" % d)

	d = _single("dmx light1 1", GuiScript.ARGUMENT_COUNT)
	_ok("dmx <device> <channel> <value>" in d["message"], "argument count shows usage")

	for s in ["dmx light1 0 255", "dmx light1 513 255", "dmx light1 1 256", "dmx light1 1 (200 + 100)",
			"midi.note synth 17 60 100"]:
		_single(s, GuiScript.OUT_OF_RANGE)
	_single("dmx light1 1.5 255", GuiScript.NOT_INTEGER)

	d = _single("send mixr1 \"hi\"", GuiScript.UNKNOWN_DEVICE)
	_ok("'mixer1'" in d["message"], "unknown device suggests mixer1")
	d = _single("dmx mixer1 1 255", GuiScript.DEVICE_PROTOCOL_MISMATCH)
	_ok("tcp" in d["message"], "protocol mismatch names tcp")
	_single("send \"mixer1\" \"hi\"", GuiScript.TYPE_MISMATCH)

	d = _single("send mixer1 \"$levl\"\nsend mixer1 \"$levl\"", GuiScript.UNDEFINED_VARIABLE)
	_ok(d["line"] == 1, "undefined variable reported once, line 1")
	d = _single("set $level = 1\ndmx light1 1 ($levl)", GuiScript.UNDEFINED_VARIABLE)
	_ok("'$level'" in d["message"], "undefined variable suggests $level")

	_single("set $value = 1", GuiScript.READ_ONLY_VARIABLE)
	_single("set $a = 1\nset $a = \"x\"", GuiScript.VARIABLE_TYPE_CHANGED)
	_single("set $a = \"x\" * 2", GuiScript.TYPE_MISMATCH)
	_valid("set $a = \"CH\" + 1\nsend mixer1 $a", "string concatenation")
	_single("if $value\nend", GuiScript.TYPE_MISMATCH)

	var r := _check("if 1 > 2\nend")
	_ok(r["valid"] and r["diagnostics"].size() == 1 and r["diagnostics"][0]["code"] == GuiScript.CONSTANT_CONDITION,
		"constant condition warns %s" % r["diagnostics"])

	_single("sendhex mixer1 \"01 G0\"", GuiScript.INVALID_HEX)
	d = _single("gpio relay 3 high", GuiScript.INVALID_CHOICE)
	_ok("on, off" in d["message"], "invalid choice lists on, off")
	_valid("gpio relay 3 \"on\"", "quoted choice")
	_single("page \"scene3\"", GuiScript.UNKNOWN_PAGE)
	_single("page main", GuiScript.TYPE_MISMATCH)
	_single("send mixer1 hello", GuiScript.NOT_A_VALUE)
	_single("set $a = clmp(1, 0, 2)", GuiScript.UNKNOWN_FUNCTION)
	_single("set $a = clamp(1, 2)", GuiScript.ARGUMENT_COUNT)
	_single("set $a = $value / 0", GuiScript.DIVISION_BY_ZERO)
	_single("repeat $value\nend", GuiScript.REPEAT_NOT_CONSTANT)
	for s in ["repeat 0\nend", "repeat 1001\nend", "repeat 2.5\nend"]:
		_single(s, GuiScript.REPEAT_OUT_OF_RANGE)
	_single("repeat 2\n".repeat(9) + "end\n".repeat(9), GuiScript.NESTING_TOO_DEEP, "nesting limit")
	_single("\n".join(_lines("wait 1", 501)), GuiScript.TOO_MANY_LINES, "line limit")

	d = _single("wait 1\nif $value > 0\n  wait 1", GuiScript.MISSING_END)
	_ok(d["line"] == 2, "missing end points at the if")
	_single("wait 1\nend", GuiScript.STRAY_BLOCK_KEYWORD)
	d = _single("dmx light1 1 $value * 2", GuiScript.UNEXPECTED_TOKEN)
	_ok("parentheses" in d["message"], "calculation hint")
	d = _single("$a = 1", GuiScript.UNEXPECTED_TOKEN)
	_ok("set $a" in d["message"], "assignment hint")
	_single("dmx light1 -1 0", GuiScript.OUT_OF_RANGE)
	_single("send mixer1 \"hi", GuiScript.UNTERMINATED_STRING)
	_single("send mixer1 \"a\\qb\"", GuiScript.INVALID_ESCAPE)
	_single("send mixer1 \"cost $5\"", GuiScript.BAD_VARIABLE_NAME)
	_valid("send mixer1 \"cost \\$5\"", "escaped dollar")
	_single("wait 12abc", GuiScript.INVALID_NUMBER)
	_valid("dmx light1 0x10 0xFF", "hex number literal")
	_single("wait 1 ;", GuiScript.UNEXPECTED_CHAR)

	var lines := (_check("sned mixer1 \"a\"\ndmx light1 999 0\nsend mixr1 \"b\"")["diagnostics"] as Array).map(
		func(x: Dictionary) -> int: return x["line"])
	_ok(lines == [1, 2, 3], "errors on several lines, in order: %s" % [lines])

	var codes := (_check("if $value >\n  dmx light1 999 0\nend")["diagnostics"] as Array).map(
		func(x: Dictionary) -> String: return x["code"])
	_ok(codes == [GuiScript.EXPECTED_EXPRESSION, GuiScript.OUT_OF_RANGE], "broken if still checks its body: %s" % [codes])

	var ctx := _ctx()
	GuiScript.add_command(ctx["commands"], "mixer.mute", "Mute a mixer channel",
		[GuiScript.p_device("device", [GuiScript.TCP]), GuiScript.p_int("channel", 1, 32), GuiScript.p_bool("muted")])
	_ok(_check("mixer.mute mixer1 4 true", ctx)["valid"], "custom command valid")
	var dd: Array = _check("mixer.mute mixer1 40 true", ctx)["diagnostics"]
	_ok(dd.size() == 1 and dd[0]["code"] == GuiScript.OUT_OF_RANGE, "custom command range %s" % [dd])

	# Things the C# version did that are easy to get wrong in GDScript.
	_single("set $a = 1\nif $a == \"1\"\nend", GuiScript.TYPE_MISMATCH, "number == text is a type error")
	_valid("set $s = \"한글 $value\"\nsend mixer1 $s", "Korean text")


func _lines(line: String, n: int) -> PackedStringArray:
	var out := PackedStringArray()
	for i in n:
		out.append(line)
	return out


## --- interpreter ----------------------------------------------------------------------

func _run(source: String, value := 0.5) -> Dictionary:
	var ctx := GuiScript.context({"mixer1": GuiScript.TCP, "light1": GuiScript.ARTNET, "relay": GuiScript.GPIO}, ["main", "scene2"],
		{"value": GuiScript.NUMBER, "ch": GuiScript.NUMBER})
	var interpreter := GuiScriptInterpreter.new(ctx)
	var calls := []
	interpreter.execute = func(command: String, args: Array) -> void:
		calls.append(command + " " + "|".join(PackedStringArray(args.map(func(a: Variant) -> String: return GuiScript.text_of(a)))))
	var t := Time.get_ticks_msec()
	var error: Dictionary = await interpreter.run_source(source, {"value": value, "ch": 3})
	return {"calls": calls, "error": error, "ms": Time.get_ticks_msec() - t}


func _interpreter_tests() -> void:
	var r := await _run("set $level = round(scale($value, 0, 1, 0, 255))\nsend mixer1 \"VOL CH$ch $level\\n\"", 0.5)
	_ok(r["calls"] == ["send mixer1|VOL CH3 128\n"], "sets variables and sends text: %s %s" % [r["calls"], r["error"]])

	var script := "if $value > 0.8\n log \"high\"\nelif $value > 0.2\n log \"mid\"\nelse\n log \"low\"\nend"
	_ok((await _run(script, 0.9))["calls"] == ["log high"], "if: high")
	_ok((await _run(script, 0.5))["calls"] == ["log mid"], "elif: mid")
	_ok((await _run(script, 0.0))["calls"] == ["log low"], "else: low")

	r = await _run("repeat 3\n gpio relay 1 on\n wait 20\nend")
	_ok(r["calls"].size() == 3 and r["error"].is_empty(), "repeat and wait: %s" % [r])
	_ok(r["ms"] >= 30, "wait really waits (%d ms)" % r["ms"])

	r = await _run("page \"scene2\"\nquit")
	_ok(r["calls"] == ["page scene2", "quit "], "page and quit reach the host: %s" % [r["calls"]])

	r = await _run("dmx light1 1 ($value * 300)", 1.0)
	_ok("must be from 0 to 255" in r["error"].get("message", ""), "value out of range stops: %s" % [r["error"]])
	_ok(r["calls"].is_empty(), "nothing sent after a range error")

	r = await _run("dmx light1 1 ($value * 10)", 0.55)
	_ok(not r["error"].is_empty(), "fraction for a whole number is refused")

	r = await _run("set $x = 1 / ($value - 0.5)\nlog $x")
	_ok("Division by zero" in r["error"].get("message", ""), "division by zero when run")

	r = await _run("sned mixer1 \"x\"")
	_ok(not r["error"].is_empty() and r["calls"].is_empty(), "a script with errors is not run")

	r = await _run("repeat 1000\n repeat 1000\n  log 1\n end\nend")
	_ok("statements" in r["error"].get("message", ""), "nested repeats are capped: %s" % [r["error"]])

	r = await _run("if $value > 0.1 and not ($value > 0.9)\n log (\"CH\" + $ch)\nend\nlog (str(num(\"1.5\") + 1))")
	_ok(r["calls"] == ["log CH3", "log 2.5"], "and / or / not and text: %s %s" % [r["calls"], r["error"]])

	r = await _run("log round(2.5)\nlog round(-2.5)\nlog (7 % 3)\nlog clamp(5, 10, 0)")
	_ok(r["calls"] == ["log 3", "log -3", "log 1", "log 5"], "functions: %s %s" % [r["calls"], r["error"]])

	# stop_all: a waiting script ends without running the rest.
	var scripting := GuiScripting.new()
	scripting.setup({"devices": {"mixer1": {"protocol": "tcp"}}, "layouts": [{"pages": [
		{"id": "p1", "name": "Main", "widgets": [{"id": "b", "type": "button", "col": 0, "row": 0, "cw": 1, "ch": 1,
			"on": {"press": "send mixer1 \"a\"\nwait 30\nsend mixer1 \"b\""}}]}]}]})
	var sent := []
	scripting.command_requested.connect(func(c: String, a: Array) -> void: sent.append(a[1]))
	var page: Dictionary = {"id": "p1", "widgets": [{"id": "b", "type": "button", "on": {"press": "send mixer1 \"a\"\nwait 30\nsend mixer1 \"b\""}}]}
	scripting.run_event(page, "b", "press", 1.0)
	_ok(sent == ["a"], "runs up to the first wait at once: %s" % [sent])
	scripting.stop_all()
	await create_timer(0.08).timeout
	_ok(sent == ["a"], "stop_all ends a waiting script: %s" % [sent])
	scripting.run_event(page, "b", "press", 1.0)
	await create_timer(0.08).timeout
	_ok(sent == ["a", "a", "b"], "and a new run goes to the end: %s" % [sent])
	_ok(scripting.check("sned x", ["value"]).size() > 0, "GuiScripting.check reports problems")
