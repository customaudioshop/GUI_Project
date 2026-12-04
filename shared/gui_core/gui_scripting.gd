class_name GuiScripting
extends RefCounted
## Runs the GuiScript of a package's widgets, for the Player and Play mode.
##
## GuiScript itself is the C# library in shared/GuiScript. The Godot side of it is
## GuiScriptRunner.cs, which needs the .NET build of Godot. Without it
## [method available] is false and scripts are skipped (everything else still works).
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

var _runner: Object
var _runner_widget := {}    ## runner call in flight: widget id and event, for failed()


## True when GuiScript can run here (the .NET build of Godot, project built).
static func available() -> bool:
	return _load_runner() != null


static func _load_runner() -> Object:
	if not ResourceLoader.exists("res://gui_core/GuiScriptRunner.cs"):
		return null
	var script: Script = load("res://gui_core/GuiScriptRunner.cs")
	if script == null or not script.can_instantiate():
		return null
	return script.new()


## Makes the runner for [param pkg]: its devices and the pages scripts may name
## (by the name shown in the editor, or by id).
func setup(pkg: Dictionary) -> bool:
	_runner = _load_runner()
	if _runner == null:
		return false
	var pages := []
	for page: Dictionary in pkg["layouts"][0]["pages"]:
		pages.append({"id": page["id"], "name": page["name"]})
	_runner.Setup(pkg.get("devices", {}), pages)
	_runner.connect("CommandRequested", func(command: String, args: Array) -> void:
		command_requested.emit(command, args))
	_runner.connect("PageRequested", func(id: String) -> void: page_requested.emit(id))
	_runner.connect("QuitRequested", func() -> void: quit_requested.emit())
	_runner.connect("Logged", func(message: String) -> void: logged.emit(message))
	_runner.connect("Failed", func(message: String, line: int, _column: int) -> void:
		failed.emit(_runner_widget.get("id", ""), _runner_widget.get("event", ""), message, line))
	return true


## Stops scripts that are waiting, e.g. before another package is opened.
func stop_all() -> void:
	if _runner:
		_runner.StopAll()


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
	if _runner == null:
		return
	var source: String = holder_of(page, widget_id).get("on", {}).get(event, "")
	if source.strip_edges().is_empty():
		return
	var variables := {"value": value, "delta": 0.0}
	var params := GuiPackage.params_for(page, widget_id.get_slice(".", 0))
	for key: String in params:
		if params[key] is int or params[key] is float:
			variables[key] = float(params[key])
	_runner_widget = {"id": widget_id, "event": event}
	_runner.Run(source, variables)


## Problems in [param source] for a widget with these variables: Dictionaries
## with severity ("error" / "warning"), code, message, line and column.
func check(source: String, variables: Array) -> Array:
	if _runner == null:
		return []
	return _runner.Check(source, variables)


## Every script in [param pkg] that has errors, as Dictionaries with the widget
## id, the event and the first problem. The Player skips these on load.
func problems(pkg: Dictionary) -> Array:
	var found := []
	if _runner == null:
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
