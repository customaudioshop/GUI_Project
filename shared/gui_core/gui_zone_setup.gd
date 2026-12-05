class_name GuiZoneSetup
extends RefCounted
## Speaker zone setup on a page: buttons with a "setup" role work together,
## without scripts.
##
##   "mode:out" (also mode:group, mode:area, mode:info)  a setup menu button.
##        One mode is on at a time; pressing the lit one turns it off.
##   "pick:out"  an output colour button. Its number is the group param $ch.
##        Works in mode "out"; one is picked at a time.
##        In 출력설정 a right click on it opens a text field over it for
##        the output's name (GuiSiteData outputs.json, saved at once); a
##        named output's buttons show the name instead of their own text.
##   "zone"      a zone button. Its number is the group param $zone. In mode
##        "out" a press gives the zone the picked output; on a zone that
##        already has that output it clears it. In mode "group" a press puts
##        the zone in the picked group, or takes it out when it is in it.
##   "pick:group"  a group button. Its number is the group param $grp (or $ch). Works
##        in mode "group"; one is picked at a time, and pressing the picked
##        one again picks none. While a group is picked,
##        zones not in it are shown dimmed. On a page with no "mode:"
##        buttons (the main page) a group button is a plain toggle: turned on
##        it selects the zones in its group, turned off it deselects them.
##
##        On a setup page a right click on a zone button (any mode, also a
##        zone on the map) opens a text field over it for the zone's name
##        (GuiSiteData zones.json); a named zone shows the name on every page.
##
##        In 그룹설정 a right click on a group button opens a text field over
##        it for the group's name (GuiSiteData, saved in the data folder at
##        once). A named group's
##        buttons show the name, on every page, instead of their own text.
##
##   "arrange"   자동배열: lays every zone with an output out on the map
##        again (see arrange()).
##
##   "clear"     RESET: takes every zone off the map.
##
##   On a page with no "mode:" buttons (the main page) the setup does not
##   change zones: zone buttons and the map's zones work as plain buttons
##   (their own scripts run), and the map is not edited.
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
## {"out": 1-16, "groups": [group numbers], "map": [{"col", "row"}, ...]
## (its places on the map), ...}.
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
var _item_template := {}                   ## the zone button placed zones copy
var _editing := false                      ## the page has setup menu buttons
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


## A group button's group: its param $grp, else $ch (a block whose buttons count with $ch).
static func _group_of(view: GuiWidgetView) -> int:
	return int(view.params.get("grp", view.params.get("ch", 0)))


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
			# A named output shows its name (outputs.json) instead of its own text.
			var out_name := GuiSiteData.output_name(_number(view, "ch"))
			if out_name.is_empty():
				view.overrides.erase("text")
			else:
				view.overrides["text"] = out_name
		elif role == "pick:group":
			if _editing:
				var on := mode == "group" and int(state.get("group", 0)) == _group_of(view)
				view.set_value_silently(1.0 if on else 0.0)
			var name := GuiSiteData.group_name(_group_of(view))
			if name.is_empty():
				view.overrides.erase("text")
			else:
				view.overrides["text"] = name
		elif role == "zone":
			var out := int(zone(_pkg, _number(view, "zone")).get("out", 0))
			var colors: Dictionary = picks.get(out, output(_pkg, out))
			view.overrides.clear()
			# A named zone shows its name (zones.json) instead of its own text.
			var zone_name := GuiSiteData.zone_name(_number(view, "zone"))
			if not zone_name.is_empty():
				view.overrides["text"] = zone_name
			if colors.has("color"):
				view.overrides["background"] = colors["color"]
			if colors.has("color"):
				# Readable text: the output's "text", else dark on light colours, white on dark.
				var light := GuiTheme.to_color(colors["color"]).get_luminance() > 0.5
				view.overrides["textColor"] = colors.get("text", "#202020" if light else "#FFFFFF")
				# The output number in the corner: OUT 1 and OUT 9 can share a colour.
				view.overrides["badge"] = str(out)
				if not _editing:
					# The main page: a zone is almost black in its output's colour,
					# and lights up in that colour when selected.
					var full := GuiTheme.to_color(colors["color"])
					view.overrides["background"] = "#" + full.darkened(0.75).to_html(false)
					view.overrides["color"] = colors["color"]
					view.overrides["textColor"] = "#" + full.lightened(0.35).darkened(0.25).to_html(false)
					view.overrides["textColorOn"] = colors.get("text", "#202020" if light else "#FFFFFF")
			# 그룹설정 with a group picked: the zones not in it are dimmed. A zone in
			# it with no output (plain grey) is shown lit, so it stands out too.
			var group := int(state.get("group", 0)) if _editing else 0
			var member := mode == "group" and group > 0 \
					and in_group(_pkg, _number(view, "zone"), group)
			var dim := mode == "group" and group > 0 and not member
			if _editing:
				view.set_value_silently(1.0 if member and not colors.has("color") else 0.0)
			view.modulate = Color(1, 1, 1, 0.25) if dim else Color.WHITE
		view.queue_redraw()


## Main page: group button [param button] was turned on or off. Its zones are
## selected, or deselected unless another lit group holds them too.
func _select_group(button: GuiWidgetView) -> void:
	var on := button.get_value() > 0.5
	var lit: Array[int] = []
	for view: GuiWidgetView in _view.views():
		if role_of(view) == "pick:group" and view.get_value() > 0.5:
			lit.append(_group_of(view))
	var group := _group_of(button)
	for view: GuiWidgetView in _view.views():
		if role_of(view) != "zone":
			continue
		var n := _number(view, "zone")
		if not in_group(_pkg, n, group):
			continue
		var keep := on or lit.any(func(g: int) -> bool: return in_group(_pkg, n, g))
		view._set_value(1.0 if keep else 0.0)  # a change event, as a press gives


## Whether zone [param number] is in group [param group].
static func in_group(pkg: Dictionary, number: int, group: int) -> bool:
	for g: Variant in zone(pkg, number).get("groups", []):
		if int(g) == group:
			return true
	return false


## Puts zone [param number] in group [param group], or takes it out when it is in it.
func _toggle_group(number: int, group: int) -> void:
	var zones: Dictionary = _pkg.get_or_add("zones", {})
	var key := str(number)
	var data: Dictionary = zones.get(key, {})
	var groups: Array = data.get("groups", []).map(func(g: Variant) -> int: return int(g))
	if groups.has(group):
		groups.erase(group)
	else:
		groups.append(group)
		groups.sort()
	if groups.is_empty():
		data.erase("groups")
	else:
		data["groups"] = groups
	if data.is_empty():
		zones.erase(key)
	else:
		zones[key] = data
	zones_changed.emit()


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
	if role.is_empty() or (role == "zone" and not _editing):
		return false  # elsewhere (the main page) a zone button is a plain button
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
	elif role == "pick:group" and not _editing:
		# The main page: a group button selects its zones (after its own toggle).
		_select_group.call_deferred(view)
	elif role == "pick:group":
		if mode == "group":
			# One group at a time; pressing the picked one again picks none.
			var grp := _group_of(view)
			state["group"] = 0 if int(state.get("group", 0)) == grp else grp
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
		elif mode == "group" and int(state.get("group", 0)) > 0:
			_toggle_group(int(key), int(state["group"]))
	# After the button's own toggle, which follows the press event.
	paint.call_deferred()
	return true


## A right click on [param widget_id]. In 그룹설정 on a group button: a text
## field opens right over the button for the group's name. Enter or a click
## elsewhere saves it (GuiSiteData), Esc leaves it as it was.
func handle_secondary(widget_id: String) -> void:
	var view := _view.get_view(widget_id)
	if view == null or not _editing:
		return
	if role_of(view) == "zone":
		_rename_zone(view)
		return
	if role_of(view) == "pick:out":
		if str(state.get("mode", "")) == "out":
			_rename_output(view)
		return
	if role_of(view) != "pick:group" or str(state.get("mode", "")) != "group":
		return
	var group := _group_of(view)
	if group <= 0:
		return
	view.open_inline_edit(GuiSiteData.group_name(group), "GRP %d" % group, func(text: String) -> void:
		var err := GuiSiteData.set_group_name(group, text)
		if err != OK:
			push_warning("Group name not saved (%s): %s" % [error_string(err), GuiSiteData.folder()])
		paint())


## Opens a text field over zone button [param view] for the zone's name.
func _rename_zone(view: GuiWidgetView) -> void:
	var number := _number(view, "zone")
	if number <= 0:
		return
	view.open_inline_edit(GuiSiteData.zone_name(number), "ZONE %d" % number, func(text: String) -> void:
		var err := GuiSiteData.set_zone_name(number, text)
		if err != OK:
			push_warning("Zone name not saved (%s): %s" % [error_string(err), GuiSiteData.folder()])
		paint())


## Opens a text field over output button [param view] for the output's name.
func _rename_output(view: GuiWidgetView) -> void:
	var number := _number(view, "ch")
	if number <= 0:
		return
	view.open_inline_edit(GuiSiteData.output_name(number), "OUT %d" % number, func(text: String) -> void:
		var err := GuiSiteData.set_output_name(number, text)
		if err != OK:
			push_warning("Output name not saved (%s): %s" % [error_string(err), GuiSiteData.folder()])
		paint())


## --- 선번장 (zone map) -----------------------------------------------------------

## Zone [param number]'s places on the map: [{"col", "row"}].
static func places(pkg: Dictionary, number: int) -> Array:
	return zone(pkg, number).get("map", [])


## Finds the map and makes a button for every place on it. Call after the
## page's views are made; layout_map() then puts them in their cells.
func build_map() -> void:
	_map = null
	_editing = false
	for view: GuiWidgetView in _view.views():
		if view is GuiScrollView and role_of(view) == "map":
			_map = view
		elif role_of(view).begins_with("mode:"):
			_editing = true
		elif role_of(view) == "zone" and _item_template.is_empty() and not view.has_meta("map_place"):
			_use_template(view.data)
	if _map != null and _item_template.is_empty():
		# A map on a page with no zone buttons (the main page): placed zones
		# look like the zone buttons of the setup page.
		for p: Dictionary in _view.layout.get("pages", []):
			var w := _find_zone(p.get("widgets", []))
			if not w.is_empty():
				_use_template(w)
				break
	_make_items()
	if _map == null or not _view.is_interactive() or not _editing:
		return
	for view: GuiWidgetView in _view.views():
		if role_of(view) == "zone":
			_forward(view)
	_forward(_map)
	_forward(_map.window())


func _use_template(w: Dictionary) -> void:
	_item_template = w.duplicate(true)
	_item_style = w.get("style", {})
	_item_size = Vector2i(int(w.get("cw", 4)), int(w.get("ch", 1)))


static func _find_zone(widgets: Array) -> Dictionary:
	for w: Dictionary in widgets:
		if str(w.get("setup", "")) == "zone":
			return w
		var found := _find_zone(w.get("children", []))
		if not found.is_empty():
			return found
	return {}


func _forward(control: Control) -> void:
	control.set_drag_forwarding(_drag_data.bind(control), _can_drop.bind(control), _drop.bind(control))


## The zones the map shows, by a setting: on the map scroll area
## "countFrom" (a widget id), "countScale", "countAdd" as on a repeat area,
## e.g. countFrom "gen_smx", countScale 16 = 16 zones per 스피커매트릭스.
## Zones past it are not drawn, not arranged and take no room; their places
## stay saved, so raising the setting brings them back. -1: no limit.
func _zone_limit() -> int:
	if _map == null or not _view.is_interactive():
		return -1
	var source := str(_map.data.get("countFrom", "")).strip_edges()
	if source.is_empty():
		return -1
	return maxi(0, int(_map.data.get("countAdd", 0))
			+ int(_map.data.get("countScale", 1)) * roundi(GuiPackage.setting_value(_pkg, source)))


## A 선번장 [param map] (a page copy's scroll area) with "countFrom" gets
## only the pages its zones need: room for every zone the setting allows,
## laid out as 자동배열 does, and every page a shown zone is placed on.
## Never more than the design's "grid.cols".
static func fit_map_pages(pkg: Dictionary, map: Dictionary) -> void:
	var limit := maxi(0, int(map.get("countAdd", 0))
			+ int(map.get("countScale", 1)) * roundi(GuiPackage.setting_value(pkg, str(map["countFrom"]))))
	var item := Vector2i(4, 1)
	for layout: Dictionary in pkg.get("layouts", []):
		for p: Dictionary in layout.get("pages", []):
			var w := _find_zone(p.get("widgets", []))
			if not w.is_empty():
				item = Vector2i(maxi(1, int(w.get("cw", 4))), maxi(1, int(w.get("ch", 1))))
				break
	var page_cols := maxi(1, int(map.get("cw", 1)))
	var rows := maxi(1, int(map.get("ch", 1)) - (0 if str(map.get("bar", "top")) == "none" else 1))
	var per_page := maxi(1, floori(page_cols / float(item.x)) * floori(rows / float(item.y)))
	var pages := maxi(1, ceili(limit / float(per_page)))
	var zones: Dictionary = pkg.get("zones", {})
	for key: String in zones:
		if int(key) > limit:
			continue
		for place: Dictionary in zones[key].get("map", []):
			pages = maxi(pages, floori(int(place.get("col", 0)) / float(page_cols)) + 1)
	var grid: Dictionary = map.get_or_add("grid", {})
	grid["cols"] = mini(int(grid.get("cols", pages * page_cols)), pages * page_cols)


func _zone_shown(number: int) -> bool:
	var limit := _zone_limit()
	return limit < 0 or number <= limit


func _make_items() -> void:
	for item in _items:
		_view.unregister_view(item.data["id"])
		item.queue_free()
	_items.clear()
	if _map == null:
		return
	var zones: Dictionary = _pkg.get("zones", {})
	for key: String in zones:
		if not _zone_shown(int(key)):
			continue
		var list: Array = zones[key].get("map", [])
		for k in list.size():
			var w := {"type": "button", "mode": "toggle",
				"value": {"default": 0, "min": 0, "max": 1, "step": 1}}
			w.merge(_item_template.duplicate(true), true)
			w.merge({"id": "%s~%s~%d" % [_map.data["id"], key, k], "setup": "zone",
				"col": 0, "row": 0, "cw": _item_size.x, "ch": _item_size.y}, true)
			# $zone is the zone number, $dev its device (16 zones each).
			var n := int(key)
			var item := GuiWidgetView.new()
			item.setup(w, _view.pkg_theme, _view.is_interactive(), {"zone": n, "dev": floori((n - 1) / 16.0) + 1})
			item.set_meta("map_place", [key, k])
			_map.content.add_child(item)
			_view.register_view(w["id"], item)
			if _view.is_interactive() and _editing:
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
	label.text = view._button_text()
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
	var last := maxi(0, floori(float(int(box["cols"]) - w) / w) * w)
	cell.x = clampi(roundi(float(cell.x) / w) * w, 0, last)
	cell.y = clampi(cell.y, 0, maxi(0, int(box["rows"]) - _item_size.y))
	var want := Rect2i(cell, _item_size)
	var zones: Dictionary = _pkg.get("zones", {})
	for key: String in zones:
		if not _zone_shown(int(key)):
			continue  # a zone past the setting's count is not there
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
	var rows := maxi(1, floori(int(box["rows"]) / float(h)))
	var page_cols := maxi(w, int(box.get("view_cols", box["cols"])))
	var per_row := maxi(1, floori(page_cols / float(w)))        # zones in one row of a page
	var pages := maxi(1, floori(int(box["cols"]) / float(page_cols)))
	var zones: Dictionary = _pkg.get_or_add("zones", {})
	var numbers: Array[int] = []
	for key: String in zones:
		zones[key].erase("map")
		if int(zones[key].get("out", 0)) > 0 and _zone_shown(int(key)):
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
		var page := floori(line / float(rows))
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
