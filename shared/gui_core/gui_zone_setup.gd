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
##   "arrange"   자동배열: lays every zone with an output out on the map
##        again (see arrange()).
##
##   "clear"     RESET: takes every zone off the map.
##
##   "map"       on a scroll area: the 선번장 (zone map). It starts empty. In
##        mode "area" zone buttons are dragged onto it and stay where they are
##        dropped; the zone button they came from stays too, so a zone can be
##        placed any number of times. A placed zone is dragged again to move
##        it, or dropped outside the map to take it off.
##
## A zone button with an output is painted in that output's colours
## (package "outputs"), so the page shows every zone's output at a glance.
##
## Zone data is kept in the package's "zones": zone number (as text) ->
## {"out": 1-8, "map": [{"col", "row"}, ...] (its places on the map), ...}.
## The mode and the pick are kept in [member state], which
## the host shares between page views so they survive page switches.

signal zones_changed

var state: Dictionary
var _pkg: Dictionary
var _view: GuiPageView
var _map: GuiScrollView                    ## the 선번장, or null
var _items: Array[GuiWidgetView] = []      ## the zones placed on it
var _item_size := Vector2i(4, 1)           ## cells a placed zone covers
var _item_style := {}
var _drag := {}                            ## what is being dragged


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
	var picks := _pick_colors()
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
			var out := int(zone(_pkg, _number(view, "zone")).get("out", 0))
			var colors: Dictionary = picks.get(out, output(_pkg, out))
			view.overrides.clear()
			if colors.has("color"):
				view.overrides["background"] = colors["color"]
			if colors.has("color"):
				# Readable text: the output's "text", else dark on light colours, white on dark.
				var light := GuiTheme.to_color(colors["color"]).get_luminance() > 0.5
				view.overrides["textColor"] = colors.get("text", "#202020" if light else "#FFFFFF")
				# The output number in the corner: OUT 1 and OUT 9 can share a colour.
				view.overrides["badge"] = str(out)
			view.set_value_silently(0.0)
		view.queue_redraw()


## Output number -> {"color"} from the page's output colour buttons: a zone
## takes the colour of the button its output was picked with, so OUT 9-16
## work as soon as their buttons are there. Package "outputs" covers outputs
## with no button on the page.
func _pick_colors() -> Dictionary:
	var found := {}
	for view: GuiWidgetView in _view.views():
		if role_of(view) == "pick:out":
			var color: Variant = view.data.get("style", {}).get("color")
			if color != null:
				found[_number(view, "ch")] = {"color": color}
	return found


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
	elif role == "arrange":
		arrange()
	elif role == "clear":
		clear_map()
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


## --- 선번장 (zone map) -----------------------------------------------------------

## Zone [param number]'s places on the map: [{"col", "row"}].
static func places(pkg: Dictionary, number: int) -> Array:
	return zone(pkg, number).get("map", [])


## Finds the map and makes a button for every place on it. Call after the
## page's views are made; layout_map() then puts them in their cells.
func build_map() -> void:
	_map = null
	for view: GuiWidgetView in _view.views():
		if view is GuiScrollView and role_of(view) == "map":
			_map = view
		elif role_of(view) == "zone" and _item_style.is_empty() and not view.has_meta("map_place"):
			_item_style = view.data.get("style", {}).duplicate(true)
			_item_size = Vector2i(int(view.data.get("cw", 4)), int(view.data.get("ch", 1)))
	_make_items()
	if _map == null or not _view.is_interactive():
		return
	for view: GuiWidgetView in _view.views():
		if role_of(view) == "zone":
			_forward(view)
	_forward(_map)
	_forward(_map.window())


func _forward(control: Control) -> void:
	control.set_drag_forwarding(_drag_data.bind(control), _can_drop.bind(control), _drop.bind(control))


func _make_items() -> void:
	for item in _items:
		_view.unregister_view(item.data["id"])
		item.queue_free()
	_items.clear()
	if _map == null:
		return
	var zones: Dictionary = _pkg.get("zones", {})
	for key: String in zones:
		var list: Array = zones[key].get("map", [])
		for k in list.size():
			var w := {"id": "%s~%s~%d" % [_map.data["id"], key, k], "type": "button",
				"mode": "toggle", "setup": "zone", "cw": _item_size.x, "ch": _item_size.y,
				"style": _item_style, "value": {"default": 0, "min": 0, "max": 1, "step": 1}}
			var item := GuiWidgetView.new()
			item.setup(w, _view.pkg_theme, _view.is_interactive(), {"zone": int(key)})
			item.set_meta("map_place", [key, k])
			_map.content.add_child(item)
			_view.register_view(w["id"], item)
			if _view.is_interactive():
				_forward(item)
			_items.append(item)


## Puts the placed zones in their cells; the page view calls it after laying out.
func layout_map() -> void:
	if _map == null:
		return
	var box: Dictionary = _view.rects().get(_map.data["id"], {})
	if not box.has("content"):
		return
	var origin: Vector2 = box["rect"].position - Vector2(box.get("scroll_px", 0.0), 0.0)
	for item in _items:
		var place: Array = item.get_meta("map_place")
		var at: Dictionary = _pkg["zones"][place[0]]["map"][place[1]]
		var r := GuiGrid.cell_rect(box, Rect2i(int(at["col"]), int(at["row"]), _item_size.x, _item_size.y))
		item.position = r.position - origin
		item.size = r.size
		item.queue_redraw()


func _drag_data(at: Vector2, control: Control) -> Variant:
	if str(state.get("mode", "")) != "area" or not control is GuiWidgetView \
			or role_of(control) != "zone":
		return null
	var view := control as GuiWidgetView
	_drag = {"zone": _number(view, "zone"), "grab": at,
		"from": view.get_meta("map_place") if view.has_meta("map_place") else []}
	view.set_drag_preview(_preview(view, at))
	if view.has_meta("map_place"):
		# A placed zone moves: it leaves its cell while it is dragged.
		view.hide.call_deferred()
	return _drag


## A see-through copy of the zone button under the pointer while it is dragged.
func _preview(view: GuiWidgetView, grab: Vector2) -> Control:
	var scale := view.get_global_transform().get_scale()
	var holder := Control.new()
	var box := Panel.new()
	var look := StyleBoxFlat.new()
	look.bg_color = GuiTheme.to_color(view.overrides.get("background",
			_item_style.get("background", "#4A4A4A")))
	look.set_corner_radius_all(4)
	box.add_theme_stylebox_override("panel", look)
	box.size = view.size * scale
	box.position = -grab * scale
	box.modulate.a = 0.75
	var label := Label.new()
	label.text = "ZONE %d" % _number(view, "zone")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = box.size
	box.add_child(label)
	holder.add_child(box)
	return holder


## The free cell a drag would land on, or null (off the map, or on another zone).
func _target(at: Vector2, data: Variant, control: Control) -> Variant:
	if _map == null or not data is Dictionary or not data.has("grab"):
		return null
	var box: Dictionary = _view.rects().get(_map.data["id"], {})
	if not box.has("viewport"):
		return null
	var point: Vector2 = _view.get_global_transform().affine_inverse() * (control.get_global_transform() * at)
	if not box["viewport"].has_point(point):
		return null
	var half := GuiGrid.pitch(box) * 0.5
	var cell := GuiGrid.cell_at(box, point - data["grab"] + half)
	# Columns snap to the zone width, like the buttons in spk_zone (every 4 cells).
	var w := maxi(1, _item_size.x)
	var last := maxi(0, (int(box["cols"]) - w) / w * w)
	cell.x = clampi(roundi(float(cell.x) / w) * w, 0, last)
	cell.y = clampi(cell.y, 0, maxi(0, int(box["rows"]) - _item_size.y))
	var want := Rect2i(cell, _item_size)
	var zones: Dictionary = _pkg.get("zones", {})
	for key: String in zones:
		var list: Array = zones[key].get("map", [])
		for k in list.size():
			if data["from"] == [key, k]:
				continue
			if want.intersects(Rect2i(int(list[k]["col"]), int(list[k]["row"]), _item_size.x, _item_size.y)):
				return null
	return cell


func _can_drop(at: Vector2, data: Variant, control: Control) -> bool:
	return _target(at, data, control) != null


func _drop(at: Vector2, data: Variant, control: Control) -> void:
	var cell: Variant = _target(at, data, control)
	if cell == null:
		return
	if not data["from"].is_empty():
		_take_off(data["from"])
	var zones: Dictionary = _pkg.get_or_add("zones", {})
	var entry: Dictionary = zones.get_or_add(str(data["zone"]), {})
	entry.get_or_add("map", []).append({"col": cell.x, "row": cell.y})
	_drag["dropped"] = true
	_refresh_map()


## A drag ended. A placed zone dropped outside the map comes off it.
func drag_ended() -> void:
	var was := _drag
	_drag = {}
	if was.is_empty() or was.get("dropped", false) or was["from"].is_empty():
		return
	_take_off(was["from"])
	_refresh_map()


func _take_off(place: Array) -> void:
	var zones: Dictionary = _pkg.get("zones", {})
	var entry: Dictionary = zones.get(place[0], {})
	var list: Array = entry.get("map", [])
	if place[1] < list.size():
		list.remove_at(place[1])
	if list.is_empty():
		entry.erase("map")
	if entry.is_empty():
		zones.erase(place[0])


## 자동배열: lays every zone that has an output out on the map again, from
## zone 1 up. Zones go left to right (one zone wide), then on the next row
## down. A new output starts a new row; past the last row of a page they go
## on to the next page. Zones without an output are left off.
func arrange() -> void:
	if _map == null:
		return
	var box: Dictionary = _view.rects().get(_map.data["id"], {})
	if not box.has("rows"):
		return
	var w := maxi(1, _item_size.x)
	var h := maxi(1, _item_size.y)
	var rows := maxi(1, int(box["rows"]) / h)
	var page_cols := maxi(w, int(box.get("view_cols", box["cols"])))
	var per_row := maxi(1, page_cols / w)        # zones in one row of a page
	var pages := maxi(1, int(box["cols"]) / page_cols)
	var zones: Dictionary = _pkg.get_or_add("zones", {})
	var numbers: Array[int] = []
	for key: String in zones:
		zones[key].erase("map")
		if int(zones[key].get("out", 0)) > 0:
			numbers.append(int(key))
	numbers.sort()
	var line := 0                                 # rows from the first page's top
	var slot := 0
	var last_out := 0
	for n in numbers:
		var out := int(zones[str(n)]["out"])
		if last_out != 0 and out != last_out and slot > 0:
			line += 1
			slot = 0
		last_out = out
		var page := line / rows
		if page >= pages:
			break                                 # the map is full
		zones[str(n)]["map"] = [{"col": page * page_cols + slot * w, "row": line % rows * h}]
		slot += 1
		if slot >= per_row:
			line += 1
			slot = 0
	for key: String in zones.keys():
		if zones[key].is_empty():
			zones.erase(key)
	_refresh_map()


## RESET: takes every zone off the map. Outputs and other zone data stay.
func clear_map() -> void:
	var zones: Dictionary = _pkg.get("zones", {})
	for key: String in zones.keys():
		zones[key].erase("map")
		if zones[key].is_empty():
			zones.erase(key)
	_refresh_map()


func _refresh_map() -> void:
	(func() -> void:
		_make_items()
		layout_map()
		paint()).call_deferred()
	zones_changed.emit()
