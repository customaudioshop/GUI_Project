class_name GuiZoneSetup
extends RefCounted
## Speaker zone setup on a page: buttons with a "setup" role work together,
## without scripts.
##
##   "mode:out" (also mode:group, mode:area, mode:info)  a setup menu button.
##        One mode is on at a time; pressing the lit one turns it off.
##   "pick:out"  an output colour button. Its number is the group param $ch.
##        Works in mode "out"; one is picked at a time.
##   "zone"      a zone button. Its number is the group param $zone. In mode
##        "out" a press gives the zone the picked output; on a zone that
##        already has that output it clears it.
##
## A zone button with an output is painted in that output's colours
## (package "outputs"), so the page shows every zone's output at a glance.
##
## Zone data is kept in the package's "zones": zone number (as text) ->
## {"out": 1-8, ...}. The mode and the pick are kept in [member state], which
## the host shares between page views so they survive page switches.

signal zones_changed

var state: Dictionary
var _pkg: Dictionary
var _view: GuiPageView


func _init(page_view: GuiPageView, pkg: Dictionary, shared_state: Dictionary) -> void:
	_view = page_view
	_pkg = pkg
	state = shared_state


## Zone [param number]'s data, {} when it has none.
static func zone(pkg: Dictionary, number: int) -> Dictionary:
	return pkg.get("zones", {}).get(str(number), {})


## Output [param out]'s {"name", "color", "text" (optional)} (1-based), {} when there is none.
static func output(pkg: Dictionary, out: int) -> Dictionary:
	var outputs: Array = pkg.get("outputs", [])
	return outputs[out - 1] if out >= 1 and out <= outputs.size() else {}


static func role_of(view: GuiWidgetView) -> String:
	var role := str(view.data.get("setup", ""))
	return "" if role == "none" else role


static func _number(view: GuiWidgetView, param: String) -> int:
	return int(view.params.get(param, 0))


## Lights the setup buttons from [member state] and paints the zone buttons.
func paint() -> void:
	var mode := str(state.get("mode", ""))
	for view: GuiWidgetView in _view.views():
		var role := role_of(view)
		if role.is_empty():
			continue
		if role.begins_with("mode:"):
			view.set_value_silently(1.0 if role.substr(5) == mode else 0.0)
		elif role == "pick:out":
			var on := mode == "out" and int(state.get("out", 0)) == _number(view, "ch")
			view.set_value_silently(1.0 if on else 0.0)
		elif role == "zone":
			var colors := output(_pkg, int(zone(_pkg, _number(view, "zone")).get("out", 0)))
			view.overrides.clear()
			if colors.has("color"):
				view.overrides["background"] = colors["color"]
			if colors.has("color"):
				# Readable text: the output's "text", else dark on light colours, white on dark.
				var light := GuiTheme.to_color(colors["color"]).get_luminance() > 0.5
				view.overrides["textColor"] = colors.get("text", "#202020" if light else "#FFFFFF")
			view.set_value_silently(0.0)
		view.queue_redraw()


## A press on [param widget_id]. Returns true when it was a setup button.
func handle(widget_id: String, event: String) -> bool:
	var view := _view.get_view(widget_id)
	if view == null or event != "press":
		return false
	var role := role_of(view)
	if role.is_empty():
		return false
	var mode := str(state.get("mode", ""))
	if role.begins_with("mode:"):
		state["mode"] = "" if role.substr(5) == mode else role.substr(5)
	elif role == "pick:out":
		if mode == "out":
			state["out"] = _number(view, "ch")
	elif role == "zone":
		var out := int(state.get("out", 0))
		var zones: Dictionary = _pkg.get_or_add("zones", {})
		var key := str(_number(view, "zone"))
		var data: Dictionary = zones.get(key, {})
		if mode == "out" and out > 0 and int(data.get("out", 0)) == out:
			# The zone already has the picked output: press again to clear.
			data.erase("out")
			if data.is_empty():
				zones.erase(key)
			zones_changed.emit()
		elif mode == "out" and out > 0:
			data["out"] = out
			zones[key] = data
			zones_changed.emit()
	# After the button's own toggle, which follows the press event.
	paint.call_deferred()
	return true
