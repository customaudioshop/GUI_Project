class_name GuiReceive
extends RefCounted
## Receive rules: what a message from the device does to a widget's value.
##
## A rule sits in the "receive" list of a widget (or of one of its parts):
##
##   { "net": "\x02VU_I{$ch:03}{$value:03}\x03", "inMin": 0, "inMax": 9 }
##
## "net" is the whole frame as it comes in, written like the text of the
## script command `net` (so STX and ETX are in the rule):
##
##   \xHH            the byte HH (\x02 = STX, \x03 = ETX); \\ is a backslash
##   {$ch:03}        a number of exactly 3 digits that must equal the widget's
##                   param $ch (the channel of its group, or "channelNo"). Any
##                   param name works. Without ":N" it is a run of digits.
##   {$value:03}     the number that becomes the value (exactly one per rule)
##   {$value:1*}     a run of 1-digit values, one per channel, channel 1 first
##                   (the widget takes the one of its $ch); e.g. the frame
##                   \x02VU_I000{$value:1*}\x03 sets all 32 channels at once
##   anything else   must be in the frame exactly as written
##
## "inMin"/"inMax" (both or none): the range the device counts in; it is
## stretched over the part's own min..max. Without them the number is used
## as it is (and kept within min..max).

const MAX_CACHE := 2048

static var _compiled := {}


## The tokens of [param pattern], or {"error": text}. Cached.
static func compile(pattern: String) -> Dictionary:
	if _compiled.has(pattern):
		return _compiled[pattern]
	var out := _compile(pattern)
	if _compiled.size() > 512:
		_compiled.clear()
	_compiled[pattern] = out
	return out


static func _compile(pattern: String) -> Dictionary:
	var tokens: Array = []
	var lit := ""
	var i := 0
	var n := pattern.length()
	var values := 0
	while i < n:
		var c := pattern[i]
		if c == "\\":
			if i + 1 < n and pattern[i + 1] == "\\":
				lit += "\\"
				i += 2
			elif i + 3 < n and pattern[i + 1] == "x" and pattern.substr(i + 2, 2).is_valid_hex_number():
				lit += char(pattern.substr(i + 2, 2).hex_to_int())
				i += 4
			else:
				return {"error": "Bad escape at character %d: use \\xHH or \\\\." % (i + 1)}
		elif c == "{":
			var close := pattern.find("}", i)
			if close < 0:
				return {"error": "Missing } after character %d." % (i + 1)}
			var body := pattern.substr(i + 1, close - i - 1)
			if not body.begins_with("$"):
				return {"error": "{%s}: write {$name} or {$name:3}." % body}
			var name := body.substr(1)
			var width := 0
			var repeat := false
			var colon := name.find(":")
			if colon >= 0:
				var w := name.substr(colon + 1)
				name = name.substr(0, colon)
				if w.ends_with("*"):
					repeat = true
					w = w.trim_suffix("*")
				if not w.is_valid_int() or int(w) < 1 or int(w) > 9:
					return {"error": "{%s}: the width must be 1-9 digits." % body}
				width = int(w)
			if not (name.length() > 0 and name.is_valid_ascii_identifier()):
				return {"error": "{%s}: bad name." % body}
			if repeat and (name != "value" or width < 1):
				return {"error": "{%s}: only {$value:N*} can repeat." % body}
			if not lit.is_empty():
				tokens.append({"lit": lit})
				lit = ""
			if name == "value":
				values += 1
			tokens.append({"var": name, "width": width, "repeat": repeat})
			i = close + 1
		else:
			lit += c
			i += 1
	if not lit.is_empty():
		tokens.append({"lit": lit})
	if values != 1:
		return {"error": "The rule needs exactly one {$value:N}."}
	for k in tokens.size():
		var t: Dictionary = tokens[k]
		if t.has("var") and int(t["width"]) == 0:
			# A run of digits ends where the next literal begins.
			if k + 1 < tokens.size() and not tokens[k + 1].has("lit"):
				return {"error": "{$%s} without a width must be followed by text." % t["var"]}
	return {"tokens": tokens}


## Whether the pattern is usable: "" or the problem.
static func problem(pattern: String) -> String:
	return str(compile(pattern).get("error", ""))


## Matches [param frame] against [param pattern]. [param vars] holds the
## widget's params ({"ch": 3}). Returns {} when it does not match, otherwise
## {"value": the number}.
static func match_frame(pattern: String, frame: String, vars: Dictionary) -> Dictionary:
	var c := compile(pattern)
	if c.has("error"):
		return {}
	var tokens: Array = c["tokens"]
	var at := 0
	var value := 0.0
	for t: Dictionary in tokens:
		if t.has("lit"):
			var text: String = t["lit"]
			if frame.substr(at, text.length()) != text:
				return {}
			at += text.length()
			continue
		var name: String = t["var"]
		var width: int = t["width"]
		if t["repeat"]:
			var start := at
			while at < frame.length() and _is_digit(frame[at]):
				at += 1
			var run := at - start
			if run == 0 or run % width != 0 or not vars.has("ch"):
				return {}
			var index := int(vars["ch"]) - 1
			if index < 0 or (index + 1) * width > run:
				return {}
			value = float(int(frame.substr(start + index * width, width)))
			continue
		var digits := width
		if width == 0:
			digits = 0
			while at + digits < frame.length() and _is_digit(frame[at + digits]):
				digits += 1
			if digits == 0:
				return {}
		var part := frame.substr(at, digits)
		if part.length() != digits or not _all_digits(part):
			return {}
		at += digits
		if name == "value":
			value = float(int(part))
		else:
			if not vars.has(name) or not (vars[name] is int or vars[name] is float):
				return {}
			if int(part) != int(vars[name]):
				return {}
	if at != frame.length():
		return {}
	return {"value": value}


## [param raw] mapped onto [param lo]..[param hi] by the rule's "inMin"/"inMax".
static func scale(rule: Dictionary, raw: float, lo: float, hi: float) -> float:
	if rule.has("inMin") and rule.has("inMax"):
		var a := float(rule["inMin"])
		var b := float(rule["inMax"])
		if not is_equal_approx(a, b):
			return lo + clampf((raw - a) / (b - a), 0.0, 1.0) * (hi - lo)
	return clampf(raw, minf(lo, hi), maxf(lo, hi))


## A frame the rule would match, for showing what to expect: $ch and the
## other names from [param vars], the value as [param value].
static func example(pattern: String, vars: Dictionary, value: int) -> String:
	var c := compile(pattern)
	if c.has("error"):
		return ""
	var out := ""
	for t: Dictionary in c["tokens"]:
		if t.has("lit"):
			out += t["lit"]
			continue
		var width: int = maxi(1, t["width"])
		var number := value if t["var"] == "value" else int(vars.get(t["var"], 1))
		if t["repeat"]:
			var ch := maxi(1, int(vars.get("ch", 1)))
			for k in ch:
				out += str(value if k == ch - 1 else 0).pad_zeros(width)
		else:
			out += str(number).pad_zeros(width)
	return out


## The frame with the control bytes shown as ␂ ␃ (or \xHH) for reading.
static func visible(frame: String) -> String:
	var out := ""
	for i in frame.length():
		var code := frame.unicode_at(i)
		if code == 2:
			out += "<STX>"
		elif code == 3:
			out += "<ETX>"
		elif code < 32 or code > 126:
			out += "\\x%02X" % code
		else:
			out += frame[i]
	return out


## The text the user typed in a test box (\xHH escapes) as a frame.
static func unescape(text: String) -> String:
	var out := ""
	var i := 0
	while i < text.length():
		if text[i] == "\\" and i + 1 < text.length() and text[i + 1] == "\\":
			out += "\\"
			i += 2
		elif text[i] == "\\" and i + 3 < text.length() and text[i + 1] == "x" \
				and text.substr(i + 2, 2).is_valid_hex_number():
			out += char(text.substr(i + 2, 2).hex_to_int())
			i += 4
		else:
			out += text[i]
			i += 1
	return out


static func _is_digit(c: String) -> bool:
	return c >= "0" and c <= "9"


static func _all_digits(s: String) -> bool:
	for i in s.length():
		if not _is_digit(s[i]):
			return false
	return true
