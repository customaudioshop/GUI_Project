class_name GuiScripting
extends RefCounted
## Runs the GuiScript of a package's widgets, for the Player and Play mode.
##
## GuiScript itself is in gui_script*.gd (GuiScript, its lexer, parser,
## validator and interpreter): plain GDScript, so it runs on every platform.
##
## A script is stored in a widget's "on" under the event's name; a part of a
## widget (a dual encoder's "inner") has its own "on". While a script runs it can
## read $value and the params of the groups around the widget ($ch).

## A command that reaches a device (send, dmx, midi.cc …): its name and checked arguments.
signal command_requested(command: String, args: Array)
signal page_requested(page_id: String)
signal quit_requested
signal logged(message: String)
## A script stopped on a problem while running.
signal failed(widget_id: String, event: String, message: String, line: int)

## Variables a widget may provide to its scripts, besides its group params.
const WIDGET_VARIABLES := ["value", "delta"]

var _set_up := false
var _devices := {}          ## device name -> protocol
var _page_ids := {}         ## what a script may write (page name or id) -> page id
var _commands := GuiScript.built_in_commands()
var _functions := GuiScript.built_in_functions()
var _generation := 0        ## goes up on stop_all(); older runs end at their next step


## Always true: GuiScript is GDScript now. Kept for callers that ask.
static func available() -> bool:
	return true


## Gets ready for [param pkg]: its devices and the pages scripts may name (by
## the name shown in the editor, or by id; a name wins when it is also
## another page's id).
func setup(pkg: Dictionary) -> bool:
	_devices.clear()
	var devices: Dictionary = pkg.get("devices", {})
	for name: String in devices:
		var device: Variant = devices[name]
		_devices[name] = str(device.get("protocol", "")) if device is Dictionary else ""
	_page_ids.clear()
	var pages: Array = pkg["layouts"][0]["pages"] if not pkg.get("layouts", []).is_empty() else []
	for page: Dictionary in pages:
		if not _page_ids.has(page["name"]):
			_page_ids[page["name"]] = page["id"]
	for page: Dictionary in pages:
		if not _page_ids.has(page["id"]):
			_page_ids[page["id"]] = page["id"]
	_set_up = true
	return true


## Stops scripts that are waiting, e.g. before another package is opened.
func stop_all() -> void:
	_generation += 1


## What scripts are checked against, with these read-only number variables.
func _context(variables: Array) -> Dictionary:
	var vars := {}
	for name: String in variables:
		vars[name] = GuiScript.NUMBER
	return {"commands": _commands, "functions": _functions, "devices": _devices,
		"pages": _page_ids.keys(), "variables": vars}


## The widget (or part) holding the scripts for [param widget_id] ("id" or "id.part").
static func holder_of(page: Dictionary, widget_id: String) -> Dictionary:
	var at := GuiPackage.locate(page, widget_id.get_slice(".", 0))
	if at.is_empty():
		return {}
	var widget: Dictionary = at["widget"]
	if "." in widget_id:
		return widget.get(widget_id.get_slice(".", 1), {})
	return widget


## The variable names a widget's scripts may read.
static func variable_names(page: Dictionary, widget_id: String) -> Array:
	var names := WIDGET_VARIABLES.duplicate()
	var params := GuiPackage.params_for(page, widget_id.get_slice(".", 0))
	for key: String in params:
		if params[key] is int or params[key] is float:  # texts ($zoneName) are for texts only
			names.append(key)
	return names


## Runs the script for [param event] of [param widget_id], if there is one.
func run_event(page: Dictionary, widget_id: String, event: String, value: float) -> void:
	if not _set_up:
		return
	var source: String = holder_of(page, widget_id).get("on", {}).get(event, "")
	if source.strip_edges().is_empty():
		return
	var variables := {"value": value, "delta": 0.0}
	var params := GuiPackage.params_for(page, widget_id.get_slice(".", 0))
	for key: String in params:
		if params[key] is int or params[key] is float:
			variables[key] = float(params[key])
	_run(source, variables, widget_id, event)


## Runs one script; returns at its first wait, and the rest follows on its own.
func _run(source: String, variables: Dictionary, widget_id: String, event: String) -> void:
	var interpreter := GuiScriptInterpreter.new(_context(variables.keys()))
	var generation := _generation
	interpreter.cancelled = func() -> bool: return generation != _generation
	interpreter.execute = _execute
	var error: Dictionary = await interpreter.run_source(source, variables)
	if not error.is_empty() and generation == _generation:
		failed.emit(widget_id, event, error["message"], error["line"])


func _execute(command: String, args: Array) -> void:
	match command:
		"page":
			page_requested.emit(_page_ids.get(args[0], args[0]))
		"log":
			logged.emit(GuiScript.text_of(args[0]))
		"quit":
			quit_requested.emit()
		"net":
			GuiNetwork.send_text(GuiScript.text_of(args[0]))
		_:
			command_requested.emit(command, args)


## Problems in [param source] for a widget with these variables: Dictionaries
## with severity ("error" / "warning"), code, message, line and column.
func check(source: String, variables: Array) -> Array:
	if not _set_up:
		return []
	return GuiScript.check(source, _context(variables))["diagnostics"]


## Every script in [param pkg] that has errors, as Dictionaries with the widget
## id, the event and the first problem. The Player skips these on load.
func problems(pkg: Dictionary) -> Array:
	var found := []
	if not _set_up:
		return found
	for layout: Dictionary in pkg["layouts"]:
		for page: Dictionary in layout["pages"]:
			_collect(page, page["widgets"], found)
	return found


func _collect(page: Dictionary, widgets: Array, found: Array) -> void:
	for w: Dictionary in widgets:
		var holders := [[w["id"], w]]
		for part: String in GuiWidgetTypes.parts(w["type"]):
			holders.append(["%s.%s" % [w["id"], part], w.get(part, {})])
		for pair: Array in holders:
			var on: Dictionary = pair[1].get("on", {})
			for event: String in on:
				for d: Dictionary in check(on[event], variable_names(page, pair[0])):
					if d["severity"] == "error":
						found.append({"widget": pair[0], "event": event, "problem": d})
						break
		# A repeat area's copies have their template's scripts: check those once.
		_collect(page, GuiPackage.editable_children(w), found)
