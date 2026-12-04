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


func build(pkg: Dictionary, layout_data: Dictionary, page_data: Dictionary, interactive: bool) -> void:
	page = page_data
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
	relayout()
	zone_setup.build_map()
	zone_setup.layout_map()
	zone_setup.paint()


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
		parent.add_child(view)
		if view is GuiScrollView:
			view.scrolled.connect(_on_scrolled)
		_views[w.get("id", "")] = view
		if w.has("children"):
			var inner := params.duplicate()
			inner.merge(w.get("params", {}), true)
			var holder: Control = view.content if view is GuiScrollView else view
			_add_views(holder, w["children"], interactive, inner)


func _on_widget_event(widget_id: String, event: String, value: float) -> void:
	if _interactive:
		zone_setup.handle(widget_id, event)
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
		if view.data.get("type") == "button" and view.data.get("mode", "momentary") == "momentary":
			values[key] = 0.0
		view.set_value_silently(values[key], id_part[1] if id_part.size() > 1 else "")
	for id: String in _views:
		var view: GuiWidgetView = _views[id]
		if view.data.get("type") == "button" and target_page(view.data) == page.get("id"):
			view.set_value_silently(float(view.data.get("value", {}).get("max", 1)))
	zone_setup.paint()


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


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and zone_setup:
		zone_setup.drag_ended()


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
