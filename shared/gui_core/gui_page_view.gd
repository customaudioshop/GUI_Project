class_name GuiPageView
extends Control
## One page of a package at its base resolution: the background plus one
## GuiWidgetView per widget, in drawing order.
##
## It is always laid out at the package's base size. The Builder scales it to
## fit the canvas; the Player lets Godot's stretch settings scale the window.
##
## Widget rectangles come from the grid (GuiGrid.layout_page). After changing
## cells, grids or the theme, call relayout().

signal widget_event(widget_id: String, event: String, value: float)
## A pressed widget has the action "go to page" / "quit the app" (its "action").
signal page_requested(page_id: String)
signal quit_requested

var page: Dictionary
var layout: Dictionary
var pkg_theme: Dictionary
var _views := {}            ## widget id -> GuiWidgetView
var _rects := {}            ## GuiGrid.layout_page result
var _interactive := false
## Scroll area id -> columns scrolled. It outlives build(), and a host that
## shows several page views can give them all the same Dictionary so the
## position survives page and layout switches.
var scroll_state := {}
## Speaker setup mode and pick (GuiZoneSetup.state); shared like scroll_state.
var setup_state := {}
var zone_setup: GuiZoneSetup
var timer_edit: GuiTimerEdit
var macro_edit: GuiMacroEdit
var remote_edit: GuiRemoteEdit
var account_edit: GuiAccountEdit
var login_form: GuiLoginForm
var network: GuiNetwork


func build(pkg: Dictionary, layout_data: Dictionary, page_data: Dictionary, interactive: bool) -> void:
	# Running, repeat areas with "countFrom" show as many copies as their
	# setting says (e.g. one speaker device per 스피커매트릭스).
	page = GuiPackage.with_counts(pkg, page_data) if interactive else page_data
	layout = layout_data
	pkg_theme = GuiTheme.of(pkg)
	_interactive = interactive
	for child in get_children():
		child.queue_free()
	_views.clear()
	size = Vector2(GuiPackage.screen_size(layout))
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS if interactive else Control.MOUSE_FILTER_IGNORE
	_add_views(self, page.get("widgets", []), interactive, {})
	zone_setup = GuiZoneSetup.new(self, pkg, setup_state)
	timer_edit = GuiTimerEdit.new(self)
	macro_edit = GuiMacroEdit.new(self, setup_state)
	remote_edit = GuiRemoteEdit.new(self, setup_state)
	account_edit = GuiAccountEdit.new(self)
	login_form = GuiLoginForm.new(self, pkg)
	network = GuiNetwork.new(self, pkg)
	relayout()
	zone_setup.build_map()
	zone_setup.layout_map()
	zone_setup.paint()
	refresh_tables(false)
	if interactive:
		macro_edit.start()
		remote_edit.start()
		login_form.start()
		network.start()
	refresh_engaged()


## Container children become child Controls of the container's view, so they
## move with it. Backgrounds are added first so they are drawn behind their
## siblings wherever they are in the list. [param params] are the merged
## params of the groups around [param widgets] ($ch in texts).
func _add_views(parent: Control, widgets: Array, interactive: bool, params: Dictionary) -> void:
	var backs := widgets.filter(func(w: Dictionary) -> bool: return GuiWidgetTypes.is_back(w["type"]))
	var rest := widgets.filter(func(w: Dictionary) -> bool: return not GuiWidgetTypes.is_back(w["type"]))
	for w: Dictionary in backs + rest:
		var view: GuiWidgetView = GuiScrollView.new() if w["type"] == "scroll" else GuiWidgetView.new()
		view.name = w.get("id", "widget")
		view.setup(w, pkg_theme, interactive, params)
		view.widget_event.connect(_on_widget_event)
		view.secondary_pressed.connect(_on_secondary_pressed)
		view.cell_activated.connect(func(id: String, item: int, kind: String, cell: Rect2) -> void:
			if _interactive and account_edit != null:
				account_edit.activate(id, item, kind, cell))
		if w.get("type") == "button":
			# Typed texts outlive the page, like values do in the host. Any
			# button: an editor may make one a text field while running.
			var texts: Dictionary = setup_state.get_or_add("texts", {})
			view.text_value = str(texts.get(w.get("id", ""), ""))
			view.text_changed.connect(func(id: String, text: String) -> void:
				setup_state.get_or_add("texts", {})[id] = text
				if _interactive and macro_edit != null:
					macro_edit.text_changed(id, text)
				if _interactive and login_form != null:
					login_form.text_changed(id, text)
				if _interactive:
					_store_changed(id))
		if interactive and view.has_editable_rows():
			# Rows dragged or switched outlive the page, like values do.
			var rows: Dictionary = setup_state.get_or_add("rows", {})
			var id := str(w.get("id", ""))
			view.table_rows = rows[id].duplicate(true) if rows.has(id) else view.package_rows()
			view.rows_changed.connect(func(changed_id: String) -> void:
				setup_state.get_or_add("rows", {})[changed_id] = view.table_rows.duplicate(true)
				_store_changed(changed_id))
		parent.add_child(view)
		if view is GuiScrollView:
			view.scrolled.connect(_on_scrolled)
		_views[w.get("id", "")] = view
		if w.has("children") and not GuiPackage.is_empty_repeat(w):
			var inner := params.duplicate()
			inner.merge(w.get("params", {}), true)
			var holder: Control = view.content if view is GuiScrollView else view
			_add_views(holder, w["children"], interactive, inner)


func _on_secondary_pressed(widget_id: String) -> void:
	if _interactive:
		var view := get_view(widget_id)
		if view != null and view.data.get("type") == "channel":
			view.channel_secondary()
			return
		zone_setup.handle_secondary(widget_id)


func _on_widget_event(widget_id: String, event: String, value: float) -> void:
	if _interactive:
		zone_setup.handle(widget_id, event)
		if event == "press":
			_radio_pressed(widget_id)
			timer_edit.handle(widget_id, event, value)
			macro_edit.handle(widget_id, value)
			remote_edit.handle(widget_id)
			login_form.handle(widget_id)
			network.handle(widget_id)
			_store_pressed(widget_id)
		elif event == "change":
			timer_edit.changed(widget_id)
			macro_edit.changed(widget_id)
			remote_edit.changed(widget_id)
	if event == "change":
		_engage(widget_id, value)
		if _interactive:
			_store_changed(widget_id)
	widget_event.emit(widget_id, event, value)
	if event != "press" or not _interactive:
		return
	var found := GuiPackage.locate(page, widget_id)
	var action: Dictionary = found["widget"].get("action", {}) if not found.is_empty() else {}
	match action.get("type", ""):
		"page":
			page_requested.emit(str(action.get("page", "")))
		"quit":
			quit_requested.emit()


## Puts back values a host kept across page switches (widget id or
## "id.part" -> value), then lights the buttons that go to this page, like
## the current tab.
##
## A momentary button is never put back pressed: a press that switches pages
## replaces the page before its release arrives, so the kept 1 is stale. It
## is set back to 0 in [param values] too.
func restore_values(values: Dictionary) -> void:
	for key: String in values:
		var id_part := key.split(".")
		var view := get_view(id_part[0])
		if view == null:
			continue
		if view.data.get("type") == "button" and view.data.get("mode", "momentary") == "momentary" \
				and not view.keeps_value():
			values[key] = 0.0
		view.set_value_silently(values[key], id_part[1] if id_part.size() > 1 else "")
	for id: String in _views:
		var view: GuiWidgetView = _views[id]
		if view.data.get("type") == "button" and target_page(view.data) == page.get("id"):
			view.set_value_silently(float(view.data.get("value", {}).get("max", 1)))
	if _interactive:
		_start_weekdays(values)
		_store_start()
	refresh_tables(false)
	zone_setup.paint()
	if _interactive:
		macro_edit.start()
		remote_edit.refresh()
	refresh_engaged()


## --- stored settings ("store") ------------------------------------------------
##
## Widgets with a "store" name keep their settings in the site data
## (GuiSiteData, data/<store>.json): values, typed texts and, for "colorFrom"
## buttons, which one-of button they belong to. A button with "storeAction"
## "save" or "load" and the same "store" name writes or reads them; it is not
## stored itself. The first showing after the program starts reads them too.
## With "storeAuto" on any widget of a store, every change saves it at once.

var _store_loading := false  ## store_load() is putting values back


## The page's widgets stored as [param store_name] (not the action buttons).
func _stored(store_name: String) -> Array[GuiWidgetView]:
	var out: Array[GuiWidgetView] = []
	for id: String in _views:
		var view: GuiWidgetView = _views[id]
		if str(view.data.get("store", "")).strip_edges() == store_name \
				and str(view.data.get("storeAction", "none")) in ["", "none"]:
			out.append(view)
	return out


func _store_pressed(widget_id: String) -> void:
	var view := get_view(widget_id)
	if view == null:
		return
	var store_name := str(view.data.get("store", "")).strip_edges()
	if store_name.is_empty():
		return
	match str(view.data.get("storeAction", "none")):
		"save":
			var err := store_save(store_name)
			if err != OK:
				push_warning("%s not saved (%s): %s" % [store_name, error_string(err), GuiSiteData.folder()])
		"load":
			store_load(store_name)


## A stored widget changed: its store saves itself when it is "storeAuto".
func _store_changed(widget_id: String) -> void:
	var view := get_view(widget_id)
	if view == null or _store_loading:
		return
	var store_name := str(view.data.get("store", "")).strip_edges()
	if store_name.is_empty() or not str(view.data.get("storeAction", "none")) in ["", "none"]:
		return
	if not _stored_all().any(func(v: GuiWidgetView) -> bool:
			return str(v.data.get("store", "")).strip_edges() == store_name and bool(v.data.get("storeAuto", false))):
		return
	var err := store_save(store_name)
	if err != OK:
		push_warning("%s not saved (%s): %s" % [store_name, error_string(err), GuiSiteData.folder()])


## Saves the page's widgets stored as [param store_name].
func store_save(store_name: String) -> Error:
	var values := {}
	var texts := {}
	var engaged := {}
	var rows := {}
	for view in _stored(store_name):
		var id := str(view.data.get("id", ""))
		values[id] = view.get_value()
		if view.is_text_input():
			texts[id] = view.text_value
		if not engaged_to(id).is_empty():
			engaged[id] = engaged_to(id)
		if view.has_editable_rows() and not view.table_rows.is_empty():
			rows[id] = view.table_rows.duplicate(true)
	var content := {"values": values, "texts": texts, "engaged": engaged}
	if not rows.is_empty():
		content["rows"] = rows
	return GuiSiteData.store_write(store_name, content)


## Puts back what was saved as [param store_name]. Hosts are told of each
## value (a "change" event), so they keep it across page switches.
func store_load(store_name: String) -> void:
	var saved := GuiSiteData.store_read(store_name)
	var values: Dictionary = saved.get("values", {})
	var texts: Dictionary = saved.get("texts", {})
	var saved_engaged: Dictionary = saved.get("engaged", {})
	var saved_rows: Dictionary = saved.get("rows", {}) if saved.get("rows") is Dictionary else {}
	var engaged: Dictionary = setup_state.get_or_add("engaged", {})
	_store_loading = true
	for view in _stored(store_name):
		var id := str(view.data.get("id", ""))
		if view.has_editable_rows() and saved_rows.get(id) is Array:
			# Fitted to the package's items now: some may be new or gone.
			view.table_rows = view.merge_rows(saved_rows[id])
			setup_state.get_or_add("rows", {})[id] = view.table_rows.duplicate(true)
		if values.has(id) and (values[id] is float or values[id] is int):
			view.set_value_silently(float(values[id]))
			widget_event.emit(id, "change", view.get_value())
		if view.is_text_input() and texts.has(id):
			view.set_text_value(str(texts[id]))
		engaged.erase(id)
		if saved_engaged.has(id) and get_view(str(saved_engaged[id])) != null:
			engaged[id] = str(saved_engaged[id])
		view.queue_redraw()
	_store_loading = false
	refresh_engaged()


## On the first showing since the program started, each store of the page
## that has been saved is read.
func _store_start() -> void:
	var started: Dictionary = setup_state.get_or_add("stores_read", {})
	var names := {}
	for view in _stored_all():
		names[str(view.data.get("store", "")).strip_edges()] = true
	for store_name: String in names:
		if not started.has(store_name):
			started[store_name] = true
			if GuiSiteData.store_exists(store_name):
				store_load(store_name)


func _stored_all() -> Array[GuiWidgetView]:
	var out: Array[GuiWidgetView] = []
	for id: String in _views:
		var view: GuiWidgetView = _views[id]
		if not str(view.data.get("store", "")).strip_edges().is_empty():
			out.append(view)
	return out


const WEEKDAYS := ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]


## One-of groups ("radio") that the host has kept no value for yet, i.e. on
## their first showing since the program started: the button whose
## "weekday" is today goes on and the rest of its group off. Done with
## set_value so the host keeps the choice and later visits keep it.
func _start_weekdays(values: Dictionary) -> void:
	var today: String = WEEKDAYS[Time.get_datetime_dict_from_system()["weekday"]]
	var groups := {}
	for id: String in _views:
		var view: GuiWidgetView = _views[id]
		if view.is_radio():
			groups.get_or_add(str(view.data["radio"]).strip_edges(), []).append(view)
	for members: Array in groups.values():
		if members.any(func(v: GuiWidgetView) -> bool: return values.has(v.data.get("id", ""))):
			continue
		if not members.any(func(v: GuiWidgetView) -> bool: return v.data.get("weekday", "") == today):
			continue
		for v: GuiWidgetView in members:
			v.set_value(1.0 if v.data.get("weekday", "") == today else 0.0)


## A button of a one-of group was pressed: every other button of the group
## goes off. They fire "change" so hosts keep the new values.
func _radio_pressed(widget_id: String) -> void:
	var pressed := get_view(widget_id)
	if pressed == null or not pressed.is_radio():
		return
	var group := str(pressed.data["radio"]).strip_edges()
	for id: String in _views:
		var view: GuiWidgetView = _views[id]
		if view != pressed and view.is_radio() and str(view.data["radio"]).strip_edges() == group:
			view.set_value(0.0)
	# After the pressed button's own toggle, which follows the press event.
	refresh_tables.call_deferred(true)


## A "colorFrom" button turned on is engaged to the button then lit in its
## one-of group (e.g. GPI 1 pressed while 재난설정 is on belongs to 재난) and
## keeps that button's colour when the group changes later. Pressed again
## while another button of the group is lit, it does not go off but is
## engaged to that one instead; pressed while its own is lit, it goes off
## and is free again. Kept in setup_state, so it outlives page switches.
func _engage(widget_id: String, value: float) -> void:
	var view := get_view(widget_id)
	if view == null:
		return
	var group := str(view.data.get("colorFrom", "")).strip_edges()
	if group.is_empty():
		refresh_engaged()
		return
	var engaged: Dictionary = setup_state.get_or_add("engaged", {})
	var lit := lit_in_group(group)
	if value < 0.5 and engaged.has(widget_id) and not lit.is_empty() and engaged[widget_id] != lit:
		# Turned off by a press, but it belonged to another button: it moves
		# to the lit one instead (after hosts have seen this change).
		view.set_value.call_deferred(1.0)
		return
	engaged.erase(widget_id)
	if value > 0.5 and not lit.is_empty():
		engaged[widget_id] = lit
	view.queue_redraw()
	refresh_engaged()


func _apply_text_when(view: GuiWidgetView) -> void:
	var lines: Variant = view.data.get("textWhen", [])
	if not lines is Array or (lines as Array).is_empty():
		return
	var text: Variant = null
	for line: Variant in lines:
		var parts := str(line).split(":", true, 1)
		if parts.size() == 2 and _all_lit(parts[0], view):
			text = parts[1].strip_edges()
			break
	var had: Variant = view.overrides.get("text")
	if text == null:
		view.overrides.erase("text")
	else:
		view.overrides["text"] = text
	if had != view.overrides.get("text"):
		view.queue_redraw()


## Whether every button of [param ids] ("a, b") is lit. Ids are read as in
## ref_id(), seen from [param from].
func _all_lit(ids: String, from: GuiWidgetView = null) -> bool:
	for w in ids.split(",", false):
		var v := get_view(ref_id(from, w))
		if v == null or v.get_value() <= 0.5:
			return false
	return true


## The widget id meant by [param ref] in a property of [param from]. "@name"
## is a widget of the same group: in a repeat copy, the copy's own one, so
## each GPI's 건물번호 can point at "@gpi", its own GPI button (fire_gpis_7_gpi
## from fire_gpis_7_bld). Anything else is the id itself.
func ref_id(from: GuiWidgetView, ref: String) -> String:
	ref = ref.strip_edges()
	if not ref.begins_with("@") or from == null:
		return ref
	var n := from.get_parent()
	while n != null and not (n is GuiWidgetView and (n as GuiWidgetView).data.get("type") == "group"):
		n = n.get_parent()
	if n == null:
		return ref.substr(1)
	return str((n as GuiWidgetView).data.get("id", "")) + "_" + ref.substr(1)


## The id of the lit button of one-of group [param group], or "".
func lit_in_group(group: String) -> String:
	for id: String in _views:
		var v: GuiWidgetView = _views[id]
		if v.is_radio() and str(v.data["radio"]).strip_edges() == group and v.get_value() > 0.5:
			return id
	return ""


## The id of the one-of button [param widget_id] is engaged to, or "".
func engaged_to(widget_id: String) -> String:
	return str(setup_state.get("engaged", {}).get(widget_id, ""))


## Shows and hides the widgets that depend on other buttons:
##   "showWith": button ids, comma separated: shown only while all are lit,
##       e.g. 유형선택 and the 언어 boxes only while 화재설정 is on.
##   "hideWith": button ids, comma separated: hidden while all are lit,
##       e.g. the GPI buttons while 화재설정 and R형 are both on.
##   "showEngaged": the id of a "colorFrom" button: shown only while that
##       button is engaged to the button lit now in its group, e.g. a GPI's
##       건물번호 only while that GPI belongs to the lit 화재설정.
##   "textWhen": lines "button id: text": while that button is lit the
##       widget shows that text instead of its own (the first lit line wins),
##       e.g. the 건물 label reads 입력 while 재난설정 is on and ON while
##       MACRO 설정 is.
## Ids may be "@name" (see ref_id).
func refresh_engaged() -> void:
	for id: String in _views:
		var view: GuiWidgetView = _views[id]
		_apply_text_when(view)
		if not _interactive:
			# Editing (Builder canvas): every widget shows, whatever it waits
			# for, so it can be selected and changed. Blocks never overlap,
			# so they all fit. Play and the Player show and hide them.
			view.visible = true
			continue
		var with := str(view.data.get("showWith", "")).strip_edges()
		var without := str(view.data.get("hideWith", "")).strip_edges()
		var target_id := str(view.data.get("showEngaged", "")).strip_edges()
		if with.is_empty() and without.is_empty() and target_id.is_empty():
			view.visible = not view.role_hidden
			continue
		var shown := (with.is_empty() or _all_lit(with, view)) \
				and (without.is_empty() or not _all_lit(without, view)) and not view.role_hidden
		if target_id.is_empty():
			view.visible = shown
			continue
		target_id = ref_id(view, target_id)
		var target := get_view(target_id)
		var group := str(target.data.get("colorFrom", "")).strip_edges() if target != null else ""
		view.visible = shown and not group.is_empty() and target.get_value() > 0.5 \
				and engaged_to(target_id) == lit_in_group(group) and not engaged_to(target_id).is_empty()


## The weekday ("sun" …) of the lit weekday button, else today's.
func picked_weekday() -> String:
	for id: String in _views:
		var view: GuiWidgetView = _views[id]
		if view.is_radio() and view.get_value() > 0.5 and view.data.get("weekday", "") in WEEKDAYS:
			return view.data["weekday"]
	return WEEKDAYS[Time.get_datetime_dict_from_system()["weekday"]]


## Timer [param number] of the picked weekday was added or changed: the
## timer tables redraw, scroll it into view and pick it.
func show_timer(number: int) -> void:
	for id: String in _views:
		var view: GuiWidgetView = _views[id]
		if view.data.get("type") == "table" and str(view.data.get("source", "")) == "timers":
			view.table_show(number)


## Points the timer tables ("source": "timers") at the picked weekday's
## list. With [param reset] a table whose weekday changed starts at its top
## with nothing picked.
func refresh_tables(reset: bool) -> void:
	var day := picked_weekday()
	for id: String in _views:
		var view: GuiWidgetView = _views[id]
		if view.data.get("type") != "table" or str(view.data.get("source", "")) != "timers":
			continue
		var changed := view.table_day != day
		view.table_day = day
		if changed and reset:
			view.table_reset()
		view.queue_redraw()


## The id of the page widget [param w] goes to when pressed, or "": its
## "go to page" action, else a `page "…"` line in its press script (a page
## name or id; a name wins, as in GuiScript).
func target_page(w: Dictionary) -> String:
	var action: Dictionary = w.get("action", {})
	if action.get("type", "") == "page":
		return str(action.get("page", ""))
	var script: String = w.get("on", {}).get("press", "")
	var m := RegEx.create_from_string("(?m)^\\s*page\\s+\"([^\"]+)\"").search(script)
	if m == null:
		return ""
	var named := m.get_string(1)
	for p: Dictionary in layout.get("pages", []):
		if p.get("name") == named:
			return p["id"]
	return named


## Works out every rectangle again from the cells and moves the views.
func relayout() -> void:
	_update_rects()
	_update_params(page.get("widgets", []), {})
	for id: String in _views:
		var view: GuiWidgetView = _views[id]
		var entry: Dictionary = _rects.get(id, {})
		if entry.is_empty():
			continue
		view.position = entry["local"].position
		view.size = entry["local"].size
		if view is GuiScrollView:
			view.set_metrics(entry)
		view.queue_redraw()
	if zone_setup:
		zone_setup.layout_map()
	queue_redraw()


func _update_rects() -> void:
	_rects = GuiGrid.layout_page(pkg_theme, layout, page, scroll_state, not _interactive)


## A scroll area moved itself (arrows, swipe, wheel).
func _on_scrolled(widget_id: String, cols: float) -> void:
	scroll_state[widget_id] = cols
	_update_rects()


## Scrolls area [param widget_id] to [param cols] columns, within its limits.
func set_scroll(widget_id: String, cols: float) -> void:
	var view := get_view(widget_id) as GuiScrollView
	if view:
		view.scroll_to(cols)


## Scrolls every area around widget [param widget_id] far enough to show it.
func reveal(widget_id: String) -> void:
	var id := widget_id
	while _rects.has(id) and not id.is_empty():
		var parent: String = _rects[id]["parent"]
		var box: Dictionary = _rects.get(parent, {})
		if box.has("viewport"):
			var r: Rect2 = _rects[widget_id]["rect"]
			var view: Rect2 = box["viewport"]
			var pitch: float = GuiGrid.pitch(box).x
			var move := 0.0
			if r.position.x < view.position.x:
				move = r.position.x - view.position.x
			elif r.end.x > view.end.x:
				move = minf(r.end.x - view.end.x, r.position.x - view.position.x)
			if not is_zero_approx(move):
				set_scroll(parent, box["scroll_cols"] + move / pitch)
		id = parent


## The part of widget [param widget_id] that shows: its rect cut down to the
## viewport of every scroll area around it. Empty when scrolled out of sight.
func visible_rect(widget_id: String) -> Rect2:
	var entry: Dictionary = _rects.get(widget_id, {})
	return clip_to_viewports(entry.get("rect", Rect2()), entry.get("parent", ""))


## [param r] (page coordinates) cut down to what shows inside container
## [param container_id].
func clip_to_viewports(r: Rect2, container_id: String) -> Rect2:
	var id := container_id
	while not id.is_empty() and _rects.has(id):
		if _rects[id].has("viewport"):
			r = r.intersection(_rects[id]["viewport"])
		id = _rects[id]["parent"]
	return r


## Gives every view the merged params of the groups around it again, so a
## group param edited in the Builder shows in the texts ($ch) at once.
func _update_params(widgets: Array, params: Dictionary) -> void:
	for w: Dictionary in widgets:
		var view: GuiWidgetView = _views.get(w.get("id", ""))
		if view:
			view.params = params
		if w.has("children"):
			var inner := params.duplicate()
			inner.merge(w.get("params", {}), true)
			_update_params(w["children"], inner)


## Every rectangle and grid on the page; see GuiGrid.layout_page.
func rects() -> Dictionary:
	return _rects


func views() -> Array:
	return _views.values()


func is_interactive() -> bool:
	return _interactive


## A view made while running (a zone placed on the 선번장), not from page data.
func register_view(widget_id: String, view: GuiWidgetView) -> void:
	_views[widget_id] = view
	view.widget_event.connect(_on_widget_event)


func unregister_view(widget_id: String) -> void:
	_views.erase(widget_id)


func _process(_delta: float) -> void:
	if _interactive and network:
		network.tick()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and zone_setup:
		zone_setup.drag_ended()
	if what == NOTIFICATION_DRAG_END and remote_edit:
		remote_edit.drag_ended()


func get_view(widget_id: String) -> GuiWidgetView:
	return _views.get(widget_id)


## The topmost widget under [param point] (page coordinates) in
## [param widgets] (the page's top level by default), or {}.
func widget_at(point: Vector2, widgets: Variant = null) -> Dictionary:
	if widgets == null:
		widgets = page.get("widgets", [])
	for i in range(widgets.size() - 1, -1, -1):
		var w: Dictionary = widgets[i]
		if GuiWidgetTypes.is_back(w["type"]):
			continue  # backgrounds are picked in the hierarchy, not by clicking
		if visible_rect(w["id"]).has_point(point):
			return w
	return {}


func _draw() -> void:
	var bg: Variant = page.get("background", pkg_theme.get("background", "#202020"))
	draw_rect(Rect2(Vector2.ZERO, size), GuiTheme.to_color(bg, Color(0.125, 0.125, 0.125)))
