class_name GuiWidgetView
extends Control
## Draws one widget from its package Dictionary and, in the Player, lets the
## user move it.
##
## The Builder and the Player use this same class so the editor shows exactly
## what the device will show. In the Builder [member interactive] is false and
## the canvas handles the mouse instead.
##
## Its position and size are set by GuiPageView from the grid. Colours and
## sizes come from the package theme unless the widget's style overrides them
## (GuiTheme.style).
##
## Rough frame: shapes are drawn with plain lines and rectangles. Skins
## (style.image, fonts) come later.

## The user changed a value. [param event] is the package event name:
## "change", "press", "release" or "touch". For a widget with parts (a dual
## encoder) [param widget_id] names the part: "eq1.inner".
signal widget_event(widget_id: String, event: String, value: float)

## A right click (secondary press) on the widget, e.g. to rename a group.
## Not a package event: no script runs and nothing is sent.
signal secondary_pressed(widget_id: String)

## A text button's typed text changed ("input": "text").
signal text_changed(widget_id: String, text: String)

## A table's own rows changed: dragged to a new place ("order") or a
## switch cell turned on or off. The rows are in [member table_rows].
signal rows_changed(widget_id: String)
## A table cell double-clicked (running): [param item] is the row (0-based
## in the whole list), [param kind] its column's kind ("account_id" …) and
## [param cell] the cell's rect in the widget. An editor may edit it.
signal cell_activated(widget_id: String, item: int, kind: String, cell: Rect2)

## Share of a dual encoder's radius that belongs to the inner knob. A touch
## inside it turns the inner knob, on the ring around it the outer one.
const INNER_RATIO := 0.58

var data: Dictionary
var pkg_theme: Dictionary
var interactive := false
## Params of the groups around this widget, inner groups winning
## ({"ch": 1}). "$ch" in its text shows as the value.
var params := {}

## part -> value in that part's own range (value.min..value.max). A widget
## with one value uses the part "".
## Style keys set while the app runs, over the widget's own style (a zone
## button painted in its output's colour). Never saved. An editor may also
## set "options", "input" and "value" here (the macro editor's fields take
## each function's kind and range).
var overrides := {}
## Hidden while the app runs by an editor (a macro field the function does
## not use), whatever its showWith / hideWith say.
var role_hidden := false
var _values := {}
var _part := ""             ## The part being touched.
var _dragging := false
var _drag_start_pos := Vector2.ZERO
var _drag_start_norm := 0.0
## List table: the item shown in the first body row (0-based), and whether
## the touch going on has scrolled (then its release picks nothing).
var _table_top := 0
var _table_scrolled := false
## The touch going on moves the scroll bar's thumb, grabbed this far below
## its top (px); -1 when it is not on the bar.
var _table_bar_grab := -1.0
## A table with "source": "timers" shows this weekday's timers ("sun" …);
## the page view sets it from the picked weekday button.
var table_day := ""
## A text button's typed text ("input": "text"); "" shows its own text.
## Kept by the page view across page switches (setup_state "texts").
var text_value := ""
## A table with editable rows (has_editable_rows()): its rows as they are
## now, each an Array of its cells' texts (number columns have no cell).
## Empty: the package's "items". Set and kept by the page view.
var table_rows: Array = []
## The row being dragged to a new place (0-based), -1 when none.
var _table_moving := -1
var _table_moved := false
const VU_FRAME_MSEC := 100  ## Step of the moving VU icon.
var _vu_frame := 0


func setup(widget: Dictionary, package_theme: Dictionary, is_interactive: bool,
		group_params := {}) -> void:
	data = widget
	params = group_params
	pkg_theme = package_theme
	interactive = is_interactive
	mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	if data.has("children") or GuiWidgetTypes.is_back(data.get("type", "")):
		mouse_filter = Control.MOUSE_FILTER_IGNORE  # children / widgets in front take the touches
	elif data.get("type", "") in ["label", "led", "meter"] or bool(data.get("displayOnly", false)):
		# They only show things, so a swipe on them scrolls the area behind.
		# A "displayOnly" button too (e.g. the macro editor's FUNCTION).
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	for part in _parts():
		_values[part] = float(_range(part).get("default", 0))


## Sets a value without firing any event. Received values go through here
## so they never echo back to the device (docs/Package-format.md 7.1).
func set_value_silently(v: float, part := "") -> void:
	if _dragging and part == _part:
		return  # TODO(receive): keep the last value and apply it on release
	if not _values.has(part):
		return
	_values[part] = _snap(v, part)
	queue_redraw()


## A value from a receive rule (GuiReceive): [param raw] is the number the
## device sent; the rule's "inMin"/"inMax" stretch it over the part's range.
## No event fires, so nothing echoes back.
func set_received(raw: float, rule: Dictionary, part: String) -> void:
	var r := _range(part)
	set_value_silently(GuiReceive.scale(rule, raw, float(r.get("min", 0)), float(r.get("max", 1))), part)


## The part names a rule can be on: "" for a widget with one value.
func parts() -> Array:
	return _parts()


## The receive rules of [param part].
func receive_rules(part: String) -> Array:
	var rules: Variant = _part_data(part).get("receive", [])
	return rules if rules is Array else []


func get_value(part := "") -> float:
	return _values.get(part, 0.0)


## A button that steps through "options" (e.g. 타이머 → 매크로 → 타이머 …):
## each press shows the next one; its value is the option's index (0 = first).
func options() -> Array:
	var o: Variant = overrides.get("options", data.get("options", [])) if data.get("type") == "button" else []
	return o if o is Array else []


func is_cycle() -> bool:
	return not options().is_empty()


## A button you type a number into ("input": "number", e.g. hours 0-23):
## a press opens a text field over it, the mouse wheel steps it. Its value
## is the number, kept within value.min … value.max, and its text shows it.
func is_number_input() -> bool:
	return data.get("type") == "button" and str(overrides.get("input", data.get("input", ""))) == "number"


## Buttons whose value is data, not a pressed/lit state: they are never
## drawn "on", never put back to 0 on release or a page switch.
func keeps_value() -> bool:
	return is_cycle() or is_number_input() or is_text_input()


## A button you type text into ("input": "text", e.g. 예약이름): a press
## opens a text field over it; the text typed shows on it. Cleared, it shows
## its own text again.
func is_text_input() -> bool:
	return data.get("type") == "button" and str(overrides.get("input", data.get("input", ""))) == "text"


## Sets a text button's typed text and tells the page ("text_changed").
func set_text_value(text: String) -> void:
	text = text.strip_edges()
	if text == text_value:
		return
	text_value = text
	queue_redraw()
	text_changed.emit(data.get("id", ""), text)


## Opens a text field right over the widget, in its own lettering. Enter or
## a click elsewhere calls [param done] with the text; Esc closes it and
## calls nothing. Does nothing while one is already open.
##
## The field takes exactly the button's face (a 3D button's face, above its
## 5 px lip), drawn in the button's colours with an accent border. A LineEdit
## cannot be narrower than about four letters, so it sits centred in a box of
## the face's size that clips it: short text (hours, minutes) shows in the
## middle as on the button.
func open_inline_edit(text: String, placeholder: String, done: Callable,
		area := Rect2(), secret := false) -> void:
	if has_node("InlineBox"):
		return
	# [param area]: where in the widget (a table cell), else the face.
	# [param secret]: a password; the letters show as dots.
	var face := Rect2(Vector2.ZERO, size) if not area.has_area() else area
	if not area.has_area() and data.get("type") == "button" and str(_style("look", "buttonLook")) == "3D":
		face.size.y -= 5.0
	var radius := minf(float(_style("radius", "radius")), minf(face.size.x, face.size.y) / 2.0)
	var box := Panel.new()
	box.name = "InlineBox"
	box.clip_contents = true
	box.position = face.position
	box.size = face.size
	var look := StyleBoxFlat.new()
	look.bg_color = _color("background", "surface").lightened(0.15)
	look.border_color = _color("color", "primary")
	look.set_border_width_all(2)
	look.set_corner_radius_all(int(radius))
	box.add_theme_stylebox_override("panel", look)

	var edit := LineEdit.new()
	edit.name = "InlineEdit"
	edit.text = text
	edit.secret = secret
	edit.placeholder_text = placeholder
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.select_all_on_focus = true
	edit.flat = true
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "focus", "read_only"]:
		edit.add_theme_stylebox_override(state, empty)
	var font_size := int(_style("fontSize", "fontSize"))
	edit.add_theme_font_override("font", GuiFonts.of(str(_style("fontWeight", "fontWeight"))))
	edit.add_theme_font_size_override("font_size", font_size)
	var ink := _color("textColor", "text")
	edit.add_theme_color_override("font_color", ink)
	edit.add_theme_color_override("caret_color", ink)
	edit.add_theme_color_override("font_placeholder_color", Color(ink, 0.45))
	edit.add_theme_color_override("selection_color", Color(_color("color", "primary"), 0.45))
	box.add_child(edit)
	# Centred in the box; as wide as the box, or wider (then clipped evenly).
	var want := edit.get_combined_minimum_size()
	var w := maxf(face.size.x, want.x)
	edit.position = Vector2((face.size.x - w) / 2.0, 0.0)
	edit.size = Vector2(w, face.size.y)

	if secret:
		edit.select_all_on_focus = false
	var finished := [false]  # one finish only: Enter is followed by focus loss
	var finish := func(keep: bool) -> void:
		if finished[0]:
			return
		finished[0] = true
		box.queue_free()
		if keep:
			done.call(edit.text)
		queue_redraw()
	edit.text_submitted.connect(func(_t: String) -> void: finish.call(true))
	edit.focus_exited.connect(func() -> void: finish.call(true))
	edit.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			edit.accept_event()
			finish.call(false))
	add_child(box)
	edit.grab_focus()


## The open inline text field, or null.
func inline_edit() -> LineEdit:
	return get_node_or_null("InlineBox/InlineEdit") as LineEdit


## An options button that shows its options as a list to pick from
## ("optionsPick": "list") instead of stepping through them.
func is_option_list() -> bool:
	return is_cycle() and str(data.get("optionsPick", "")) == "list"


## The option the button shows, "" when none is picked (value -1).
func picked_option() -> String:
	var opts := options()
	var index := roundi(get_value())
	return str(opts[index]) if index >= 0 and index < opts.size() else ""


## Opens the options as a list on the page, right under the button (above it
## when there is no room below), each option as tall and wide as the button's
## face. A click on one picks it (its index becomes the value, a "change");
## a click anywhere else or Esc closes the list and keeps the value.
##
## With [param list] the list shows those texts instead of the options,
## [param picked] marks one (-1 = none), and a click calls [param on_pick]
## with the index instead of setting the value (e.g. 요일복사 → a weekday).
func open_option_list(list: Array = [], picked: int = -2, on_pick := Callable()) -> void:
	var page := _page_view()
	if page == null or page.has_node("OptionCatcher"):
		return
	var opts := list if not list.is_empty() else options()
	if picked == -2:
		picked = roundi(get_value())
	var row_h := size.y - (5.0 if str(_style("look", "buttonLook")) == "3D" else 0.0)
	var at := page.get_global_transform().affine_inverse() * get_global_transform()
	var top_left: Vector2 = at * Vector2.ZERO
	var scale_y: float = at.get_scale().y
	var item_size := Vector2(size.x, row_h) * at.get_scale()
	var list_h: float = item_size.y * opts.size()
	var y: float = top_left.y + size.y * scale_y
	if y + list_h > page.size.y:
		y = maxf(0.0, top_left.y - list_h)

	# Covers the page: a click outside the list lands here and closes it.
	var catcher := Control.new()
	catcher.name = "OptionCatcher"
	catcher.size = page.size
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	page.add_child(catcher)
	var close := func() -> void:
		catcher.queue_free()
		queue_redraw()
	catcher.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			catcher.accept_event()
			close.call())

	var panel := Panel.new()
	panel.position = Vector2(top_left.x, y)
	panel.size = Vector2(item_size.x, list_h)
	var frame := StyleBoxFlat.new()
	frame.bg_color = _color("background", "surface").darkened(0.35)
	frame.border_color = _color("color", "primary")
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(4)
	frame.shadow_color = Color(0, 0, 0, 0.5)
	frame.shadow_size = 8
	panel.add_theme_stylebox_override("panel", frame)
	catcher.add_child(panel)
	var font := GuiFonts.of(str(_style("fontWeight", "fontWeight")))
	var font_size := int(int(_style("fontSize", "fontSize")) * scale_y)
	var ink := _color("textColor", "text")
	for i in opts.size():
		var item := Button.new()
		item.text = expand(str(opts[i]))
		item.position = Vector2(0, item_size.y * i)
		item.size = item_size
		item.focus_mode = Control.FOCUS_ALL
		item.add_theme_font_override("font", font)
		item.add_theme_font_size_override("font_size", font_size)
		for state in ["normal", "hover", "pressed", "focus"]:
			var box := StyleBoxFlat.new()
			box.bg_color = _color("background", "surface")
			if i == picked:
				box.bg_color = _color("color", "primary")
			if state in ["hover", "pressed"]:
				box.bg_color = box.bg_color.lightened(0.2)
			if state == "focus":
				box.draw_center = false
				box.border_color = _color("color", "primary").lightened(0.3)
				box.set_border_width_all(2)
			box.set_corner_radius_all(3)
			box.set_content_margin_all(2)
			item.add_theme_stylebox_override(state, box)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			item.add_theme_color_override(c, ink)
		item.pressed.connect(func() -> void:
			close.call()
			if on_pick.is_valid():
				on_pick.call(i)
			else:
				_set_value(float(i)))
		item.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
				item.accept_event()
				close.call())
		panel.add_child(item)
	var first: Button = panel.get_child(clampi(picked, 0, opts.size() - 1))
	first.grab_focus()


## The page view this widget is on, or null.
func _page_view() -> GuiPageView:
	var n := get_parent()
	while n != null and not n is GuiPageView:
		n = n.get_parent()
	return n as GuiPageView


## Text typed into a text button. With "inputPattern" (a regular
## expression, e.g. an IP address) text that does not match it as a whole
## is refused and the old text stays; empty text is always allowed.
func _enter_text(text: String) -> void:
	var pattern := str(data.get("inputPattern", "")).strip_edges()
	var t := text.strip_edges()
	if not pattern.is_empty() and not t.is_empty():
		var re := RegEx.create_from_string("^(?:" + pattern + ")$")
		if re != null and re.is_valid() and re.search(t) == null:
			return
	set_text_value(t)


## A number typed into a number button: whole numbers only, kept in range.
func _enter_number(text: String) -> void:
	var t := text.strip_edges()
	if not t.is_valid_int():
		return
	var r := _range()
	_set_value(clampf(float(t.to_int()), float(r.get("min", 0)), float(r.get("max", 1))))


## A button in a one-of group ("radio"): pressing it turns it on and the
## page turns the others of the group off (GuiPageView).
func is_radio() -> bool:
	return data.get("type") == "button" and not str(data.get("radio", "")).strip_edges().is_empty()


## Sets the value as if the user had: fires "change" when it differs.
func set_value(v: float, part := "") -> void:
	_set_value(v, part)


## [param text] with every $name of a group param replaced by its value:
## "CH$ch" -> "CH1". Unknown names stay as written.
func expand(text: String) -> String:
	return GuiPackage.expand_params(text, params)


## The widget's parts: [""] for a widget with one value, otherwise the
## names from GuiWidgetTypes ("outer", "inner").
func _parts() -> Array:
	var parts: Array = GuiWidgetTypes.info(data.get("type", "")).get("parts", [])
	return parts if not parts.is_empty() else [""]


## --- value helpers -----------------------------------------------------------

## Where a part keeps its value, motion, scripts and receive rules: the
## widget itself, or its sub-Dictionary for a named part.
func _part_data(part: String) -> Dictionary:
	return data if part.is_empty() else data.get(part, {})


func _range(part := "") -> Dictionary:
	if part.is_empty() and overrides.get("value") is Dictionary:
		return overrides["value"]
	return _part_data(part).get("value", {"min": 0, "max": 1, "step": 0, "default": 0})


## The widget's motion with the part's own motion over it.
func _motion(part := "") -> Dictionary:
	var m: Dictionary = data.get("motion", {}).duplicate()
	if not part.is_empty():
		m.merge(_part_data(part).get("motion", {}), true)
	return m


func _norm(part := "") -> float:
	var r := _range(part)
	var lo := float(r.get("min", 0))
	var hi := float(r.get("max", 1))
	var v: float = _values.get(part, lo)
	return 0.0 if is_equal_approx(lo, hi) else clampf((v - lo) / (hi - lo), 0.0, 1.0)


func _set_norm(n: float, part := "") -> void:
	var r := _range(part)
	_set_value(lerpf(float(r.get("min", 0)), float(r.get("max", 1)), clampf(n, 0.0, 1.0)), part)


func _set_value(v: float, part := "") -> void:
	v = _snap(v, part)
	if is_equal_approx(v, _values.get(part, NAN)):
		return
	_values[part] = v
	queue_redraw()
	# TODO(motion): throttle with motion.sendInterval
	widget_event.emit(_event_id(part), "change", v)


func _snap(v: float, part := "") -> float:
	var step := float(_range(part).get("step", 0))
	return snappedf(v, step) if step > 0.0 else v


func _event_id(part: String) -> String:
	var id: String = data.get("id", "")
	return id if part.is_empty() else "%s.%s" % [id, part]


## Style [param key], or the theme value at [param theme_path].
func _style(key: String, theme_path: String) -> Variant:
	if overrides.has(key):
		return overrides[key]
	return GuiTheme.style(pkg_theme, data, key, theme_path)


## Style [param key] (own style, then class), or [param fallback] when
## neither sets it and the theme has no such value.
func _style_or(key: String, fallback: Variant) -> Variant:
	var v: Variant = _style(key, "")
	return fallback if v == null else v


func _color(key: String, theme_path: String) -> Color:
	return GuiTheme.to_color(_style(key, theme_path))


func _theme_color(path: String) -> Color:
	return GuiTheme.to_color(GuiTheme.value(pkg_theme, path))


## A fader runs along its longer side.
func _vertical() -> bool:
	if data.get("type") == "channel":
		return false  # its fader and meter lie flat whatever the card's shape
	return size.y >= size.x


## Share of a fader + VU block's width that the fader takes; the meter
## gets the rest on the right.
const FADER_SHARE := 2.0 / 3.0


## The area the fader moves in: the whole block, or the left part of a
## fader + VU.
func _fader_rect() -> Rect2:
	if data.get("type") == "channel":
		return _channel_rects()["fader"]
	if data.get("type") == "fader_meter":
		return Rect2(0, 0, size.x * FADER_SHARE, size.y)
	return Rect2(Vector2.ZERO, size)


## Where the meter is drawn. In a fader + VU it sits in the right third,
## moved in by style.meterTop / meterBottom / meterRight (px) and with
## style.meterWidth px width (0 = the whole right third less the margin).
func _meter_rect() -> Rect2:
	if data.get("type") != "fader_meter":
		return Rect2(Vector2.ZERO, size)
	var top := clampf(float(_style_or("meterTop", 0)), 0.0, size.y - 1.0)
	var bottom := clampf(float(_style_or("meterBottom", 0)), 0.0, size.y - top - 1.0)
	var right := clampf(float(_style_or("meterRight", 0)), 0.0, size.x - 1.0)
	var width := float(_style_or("meterWidth", 0))
	if width <= 0.0:
		width = size.x * (1.0 - FADER_SHARE) - right
	width = clampf(width, 1.0, size.x - right)
	return Rect2(size.x - right - width, top, width, size.y - top - bottom)


## --- input (Player only) -------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	var type: String = data.get("type", "")
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		secondary_pressed.emit(data.get("id", ""))
		accept_event()
		return
	if is_number_input() and event is InputEventMouseButton and event.pressed \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var r := _range()
		var step := maxf(1.0, float(r.get("step", 1)))
		var up: bool = event.button_index == MOUSE_BUTTON_WHEEL_UP
		_set_value(clampf(get_value() + (step if up else -step), float(r.get("min", 0)), float(r.get("max", 1))))
		accept_event()
		return
	if type == "table" and event is InputEventMouseButton and event.pressed \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_table_scroll_to(_table_top + (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1))
		accept_event()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_part = _part_at(event.position)
		if event.double_click and _motion(_part).get("resetOnDoubleTap", false):
			_dragging = false
			_set_value(float(_range(_part).get("default", 0)), _part)
			accept_event()
			return
		if event.pressed:
			_press(type, event.position)
			if type == "table" and event.double_click:
				_table_activate(event.position)
		else:
			_release(type)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_drag(type, event.position)
		accept_event()


## Which part a touch at [param pos] moves.
func _part_at(pos: Vector2) -> String:
	if data.get("type") == "fader_meter":
		return "fader"  # the meter only displays; a touch anywhere moves the fader
	if data.get("type") == "channel":
		# The fader's strip moves the fader; the rest of the card is the button.
		var strip: Rect2 = _channel_rects()["fader"].grow_individual(0, size.y * 0.07, 0, size.y * 0.07)
		return "fader" if strip.has_point(pos) else "button"
	if data.get("type") != "dual_encoder":
		return ""
	var inner := _knob_radius() * INNER_RATIO
	return "inner" if pos.distance_to(size / 2.0) <= inner else "outer"


func _press(type: String, pos: Vector2) -> void:
	var id := _event_id(_part)
	if type == "channel" and _part == "button":
		# The button turns first, so a press script reads the new state as $value.
		if str(_part_data("button").get("mode", "toggle")) == "toggle":
			_set_norm(0.0 if _norm("button") > 0.5 else 1.0, "button")
		else:
			_set_norm(1.0, "button")
		widget_event.emit(id, "press", get_value("button"))
		return
	match type:
		"button":
			widget_event.emit(id, "press", get_value())
			if is_number_input():
				open_inline_edit(str(roundi(get_value())), "", _enter_number)
			elif is_text_input():
				# A login page's password field: typed letters show as dots.
				var secret := str(data.get("login", "")) == "pw"
				open_inline_edit(text_value, expand(str(_style("text", ""))), _enter_text, Rect2(), secret)
			elif is_option_list():
				open_option_list()
			elif is_cycle():
				_set_value(float((roundi(get_value()) + 1) % options().size()))
			elif is_radio():
				_set_norm(1.0)  # pressing the one that is on keeps it on
			elif data.get("mode", "momentary") == "toggle":
				_set_norm(0.0 if _norm() > 0.5 else 1.0)
			else:
				_set_norm(1.0)
		"image":
			widget_event.emit(id, "press", 0.0)
		"table":
			# Picked on release, so a drag can scroll the list instead.
			_dragging = true
			_table_scrolled = false
			_drag_start_pos = pos
			_drag_start_norm = float(_table_top)
			_table_bar_grab = -1.0
			var bar := _table_bar()
			if not bar.is_empty() and pos.x >= size.x - TABLE_BAR_SPACE and pos.y >= bar["track"].position.y:
				# On the scroll bar: the thumb follows the pointer. A press on
				# the track off the thumb first brings the thumb's middle there.
				var thumb: Rect2 = bar["thumb"]
				_table_scrolled = true  # never a pick
				if pos.y >= thumb.position.y and pos.y <= thumb.end.y:
					_table_bar_grab = pos.y - thumb.position.y
				else:
					_table_bar_grab = thumb.size.y / 2.0
					_table_bar_drag_to(pos.y)
			elif table_orders():
				# "order": the row under the pointer follows it to a new place.
				var item := _table_item_at(pos)
				_table_moving = item
				_table_moved = false
		"fader", "fader_meter", "channel", "encoder", "dual_encoder":
			_dragging = true
			_drag_start_pos = pos
			_drag_start_norm = _norm(_part)
			widget_event.emit(id, "touch", get_value(_part))
			if type in ["fader", "fader_meter", "channel"] \
					and _motion(_part).get("touchMode", "relative") == "jump":
				_set_norm(_fader_norm_at(pos), _part)


func _release(type: String) -> void:
	var id := _event_id(_part)
	if type == "channel" and _part == "button":
		if str(_part_data("button").get("mode", "toggle")) != "toggle":
			_set_norm(0.0, "button")
		widget_event.emit(id, "release", get_value("button"))
		return
	match type:
		"table":
			if _dragging:
				_dragging = false
				_table_bar_grab = -1.0
				var moving := _table_moving
				_table_moving = -1
				if _table_moved:
					_table_moved = false
					_set_value(float(moving + 1))
					rows_changed.emit(str(data.get("id", "")))
					queue_redraw()
				elif not _table_scrolled:
					if not _table_switch_at(_drag_start_pos):
						_table_pick(id, _drag_start_pos)
		"button":
			if data.get("mode", "momentary") == "momentary" and not is_radio() and not keeps_value():
				_set_norm(0.0)
			widget_event.emit(id, "release", get_value())
		"fader", "fader_meter", "channel", "encoder", "dual_encoder":
			if _dragging:
				_dragging = false
				widget_event.emit(id, "release", get_value(_part))


func _drag(type: String, pos: Vector2) -> void:
	if type == "table":
		if _table_bar_grab >= 0.0:
			_table_bar_drag_to(pos.y)
			return
		if _table_moving >= 0:
			_table_move_to(pos)
			return
		# A few px of wobble is still a tap; more is a scroll, row by row.
		var moved := pos.y - _drag_start_pos.y
		if absf(moved) > 8.0:
			_table_scrolled = true
		if _table_scrolled:
			_table_scroll_to(roundi(_drag_start_norm - moved / _table_row_height()))
		return
	var sens := float(_motion(_part).get("sensitivity", 1.0))
	if type in ["fader", "fader_meter", "channel"]:
		if _motion(_part).get("touchMode", "relative") == "jump":
			_set_norm(_fader_norm_at(pos), _part)
			return
		# The cap follows the finger: the drag is measured against its travel.
		var g := _fader_geom(_fader_rect())
		var length := maxf(1.0, absf(float(g["hi"]) - float(g["lo"])))
		var moved := (_drag_start_pos.y - pos.y) if _vertical() else (pos.x - _drag_start_pos.x)
		_set_norm(_drag_start_norm + moved / length * sens, _part)
	else:
		# TODO(motion): drag "horizontal"/"circular", endless wrap, $delta, acceleration
		var moved := _drag_start_pos.y - pos.y
		_set_norm(_drag_start_norm + moved / 200.0 * sens, _part)


## The value (0..1) that puts the cap's centre at [param pos].
func _fader_norm_at(pos: Vector2) -> float:
	var g := _fader_geom(_fader_rect())
	var lo: float = g["lo"]
	var hi: float = g["hi"]
	if is_equal_approx(lo, hi):
		return 0.0
	return clampf(inverse_lerp(lo, hi, pos.y if _vertical() else pos.x), 0.0, 1.0)


## --- drawing -------------------------------------------------------------------

## Redraws the moving VU icon when its next frame is due. Only on while
## _draw_vu_icon is what drew last.
func _vu_tick() -> int:
	return floori(Time.get_ticks_msec() / float(VU_FRAME_MSEC))


func _process(_delta: float) -> void:
	var frame := _vu_tick()
	if frame != _vu_frame and is_visible_in_tree():
		_vu_frame = frame
		queue_redraw()


func _draw() -> void:
	set_process(false)
	match data.get("type", ""):
		"button": _draw_button()
		"fader": _draw_fader(_fader_rect(), "")
		"fader_meter":
			# One background behind both the fader and the meter.
			draw_rect(Rect2(Vector2.ZERO, size), _fader_background())
			_draw_fader(_fader_rect(), "fader", false)
			_draw_meter(_meter_rect(), "meter", "lowColor")
		"encoder": _draw_encoder()
		"dual_encoder": _draw_dual_encoder()
		"channel": _draw_channel()
		"label": _draw_label()
		"table": _draw_table()
		"led": _draw_led()
		"meter": _draw_meter(_meter_rect(), "", "color")
		"image": _draw_image()
		"background": _draw_background()
		"panel": _draw_panel()
		"group":
			if data.get("style", {}).has("background"):
				draw_rect(Rect2(Vector2.ZERO, size), _color("background", "surface"))


## Where the parts of a channel strip lie, from the card's size: the fader
## and the meter run across its lower part.
func _channel_rects() -> Dictionary:
	var x := size.x * 0.07
	var w := size.x * 0.86
	return {
		"fader": Rect2(x, size.y * 0.57, w, size.y * 0.2),
		"meter": Rect2(size.x * float(_style_or("meterLeft", 7)) / 100.0,
				size.y * float(_style_or("meterTop", 82)) / 100.0,
				size.x * float(_style_or("meterWidth", 86)) / 100.0,
				size.y * float(_style_or("meterHeight", 12)) / 100.0),
		"name": Rect2(size.x * 0.3, size.y * 0.22, size.x * 0.63, size.y * 0.26),
		"icon": Rect2(size.x * 0.05, size.y * 0.1, size.x * 0.3, size.y * 0.42),
	}


## A channel strip's unique channel number (style "channelNo", e.g. "$ch"
## from its group), 0 when it has none.
func channel_number() -> int:
	var text := expand(str(data.get("channelNo", ""))).strip_edges()
	return int(text) if text.is_valid_int() else 0


## The big text of a channel strip: the channel's name from the site data
## (inputs.json), else the strip's own style.text.
func _channel_text() -> String:
	var number := channel_number()
	var named := GuiSiteData.input_name(number) if number > 0 else ""
	return named if not named.is_empty() else expand(str(_style("text", "")))


## Running, a right click on a channel strip: on its icon it opens the
## picture window for the channel's icon, elsewhere a text field over the
## name (both saved at once; cleared, the strip's own icon / text shows).
func channel_secondary() -> void:
	if data.get("type") != "channel" or channel_number() <= 0:
		return
	if _channel_rects()["icon"].has_point(get_local_mouse_position()):
		_pick_channel_icon()
	else:
		_rename_channel()


func _pick_channel_icon() -> void:
	var number := channel_number()
	var page := get_parent()
	while page != null and not page is GuiPageView:
		page = page.get_parent()
	if page == null:
		return
	GuiIconPicker.open(page, pkg_theme, str(data.get("iconFolder", "icons")),
			GuiSiteData.input_icon(number), func(path: String) -> void:
		var err := GuiSiteData.set_input_icon(number, path)
		if err != OK:
			push_warning("Input icon not saved (%s): %s" % [error_string(err), GuiSiteData.folder()])
		queue_redraw())


func _rename_channel() -> void:
	var number := channel_number()
	open_inline_edit(GuiSiteData.input_name(number), expand(str(_style("text", ""))), func(text: String) -> void:
		var err := GuiSiteData.set_input_name(number, text)
		if err != OK:
			push_warning("Input name not saved (%s): %s" % [error_string(err), GuiSiteData.folder()])
		queue_redraw(), _channel_rects()["name"])


## A channel strip: a card with an icon, a small caption with a lamp at the
## top right (lit while the button part is on), a big text, a horizontal
## fader and a horizontal VU meter under them.
func _draw_channel() -> void:
	var radius := minf(float(_style_or("radius", 8)), size.y / 3.0)
	var face := StyleBoxFlat.new()
	face.bg_color = _color("background", "surface")
	face.set_corner_radius_all(int(radius))
	face.border_color = face.bg_color.lightened(0.25)
	face.set_border_width_all(1)
	draw_style_box(face, Rect2(Vector2.ZERO, size))
	var ink := _color("textColor", "text")
	var rects := _channel_rects()
	var lit := _norm("button")
	# Icon: the upper left.
	var icon := str(_style("icon", "mic"))
	var icon_rect: Rect2 = rects["icon"]
	var own_icon := GuiSiteData.input_icon(channel_number()) if channel_number() > 0 else ""
	if not _draw_icon_image(icon_rect, own_icon) and icon in ICONS:
		_draw_icon_shape(icon, icon_rect, _color("iconColor", "text"))
	# Caption and lamp: the upper right.
	var lamp_r := size.y * 0.055
	var lamp_at := Vector2(size.x * 0.93 - lamp_r, size.y * 0.1)
	var caption_rect := Rect2(size.x * 0.3, size.y * 0.02, lamp_at.x - lamp_r * 2.0 - size.x * 0.3, size.y * 0.16)
	_draw_text(caption_rect, str(_style("caption", "")), Color(ink, 0.8),
			maxi(8, int(size.y * 0.1)), HORIZONTAL_ALIGNMENT_RIGHT, "bold")
	_draw_lamp(lamp_at, lamp_r, _color("lampColor", "ok"), lit)
	# The big text.
	_draw_text(rects["name"], _channel_text(),
			ink, maxi(10, int(size.y * 0.14)), HORIZONTAL_ALIGNMENT_RIGHT, "bold")
	# Fader with a few ticks above its line, then the meter.
	var fader_area: Rect2 = rects["fader"]
	var tick_color := Color(ink, 0.35)
	for i in 9:
		var tx := fader_area.position.x + fader_area.size.x * i / 8.0
		var th := size.y * (0.035 if i % 2 == 0 else 0.02)
		draw_line(Vector2(tx, fader_area.position.y), Vector2(tx, fader_area.position.y + th), tick_color, 1.0)
	_draw_fader(fader_area, "fader", false)
	_draw_meter(rects["meter"], "meter", "lowColor")


## Label text aligned by style.align (center by default). Left and right
## keep a small inset from the block's edge.
func _draw_label() -> void:
	# A side margin, smaller on a narrow label so a one-cell "GPI" still fits.
	var inset := clampf(size.x * 0.06, 1.0, 8.0)
	var align := HORIZONTAL_ALIGNMENT_CENTER
	match str(_style("align", "")):
		"left": align = HORIZONTAL_ALIGNMENT_LEFT
		"right": align = HORIZONTAL_ALIGNMENT_RIGHT
	_draw_text(Rect2(inset, 0, maxf(1.0, size.x - inset * 2.0), size.y),
			expand(str(_style("text", ""))), _color("textColor", "text"), 0, align)


## --- list table ----------------------------------------------------------------

## Body rows the block shows: one per grid cell below the header row.
func _table_rows() -> int:
	return maxi(0, int(data.get("ch", 1)) - 1)


func _table_row_height() -> float:
	return size.y / maxf(1.0, float(data.get("ch", 1)))


## The rows' texts, each split into its cells ("1|Name|09:00").
## Most items the list holds ("maxItems", e.g. 100 timers per weekday);
## items past it are not shown.
func _table_max() -> int:
	return maxi(1, int(data.get("maxItems", 100)))


## Only an item can be picked (header and empty rows do nothing). The value
## is the item's number in the whole list (1 = first), not its row on screen.
func _table_pick(id: String, pos: Vector2) -> void:
	var row := int(pos.y / _table_row_height())
	var item := _table_top + row
	if row >= 1 and row <= _table_rows() and item <= _table_items().size():
		widget_event.emit(id, "press", float(item))
		_set_value(float(item))


## Starts the list at its top with nothing picked (another weekday's list
## came in). The pick goes out as a "change" to 0 so hosts forget it.
func table_reset() -> void:
	_table_top = 0
	_set_value(0.0)
	queue_redraw()


## Scrolls item [param number] (1-based) into view and picks it ("change").
func table_show(number: int) -> void:
	var rows := maxi(1, _table_rows())
	if number - 1 < _table_top:
		_table_scroll_to(number - 1)
	elif number > _table_top + rows:
		_table_scroll_to(number - rows)
	_set_value(float(number))
	queue_redraw()


func _table_scroll_to(top: int) -> void:
	top = clampi(top, 0, maxi(0, _table_items().size() - _table_rows()))
	if top != _table_top:
		_table_top = top
		queue_redraw()


func _table_items() -> Array:
	var out: Array = []
	if str(data.get("source", "")) == "holidays":
		var days := GuiSiteData.holidays()
		for i in mini(days.size(), _table_max()):
			out.append(GuiSiteData.holiday_cells(days[i], i + 1))
		return out
	if str(data.get("source", "")) == "macro_events":
		var page := _page_view()
		var number := page.macro_edit.current() if page != null and page.macro_edit != null else 1
		var events := GuiSiteData.macro_events(number)
		for i in mini(events.size(), _table_max()):
			out.append(GuiSiteData.macro_event_cells(events[i], i + 1))
		return out
	if str(data.get("source", "")) == "macro_funcs":
		# The functions as a tree of their "menu" texts (GuiMacroEdit).
		var page := _page_view()
		var rows: Array = page.macro_edit.func_rows() if page != null and page.macro_edit != null \
				else GuiMacroEdit.tree_rows({})
		for row: Dictionary in rows.slice(0, _table_max()):
			out.append(PackedStringArray([row["text"]]))
		return out
	if str(data.get("source", "")) == "timers":
		# Rows come from the site data (data/timers.json), not the package.
		var list := GuiSiteData.timers(table_day)
		for i in mini(list.size(), _table_max()):
			out.append(GuiSiteData.timer_cells(list[i], i + 1))
		return out
	if has_editable_rows() and not table_rows.is_empty():
		for row: Variant in table_rows.slice(0, _table_max()):
			out.append(PackedStringArray(row))
		return out
	for row: Array in package_rows():
		if out.size() >= _table_max():
			break
		out.append(PackedStringArray(row))
	return out


## --- editable rows: "order" and switch columns --------------------------------

## Rows can be dragged to a new place ("order").
func table_orders() -> bool:
	return data.get("type") == "table" and bool(data.get("order", false))


## A table whose rows the user changes: "order", or a switch column. Its
## rows are kept (table_rows) and stored with a "store".
func has_editable_rows() -> bool:
	if data.get("type") != "table" or not str(data.get("source", "none")) in ["", "none"]:
		return false
	return table_orders() or _table_columns(1.0).any(func(c: Array) -> bool: return c[3] == "switch")


## The package's "items" as rows of cells. A row gets as many cells as
## the table has data columns (switches missing from a line are off).
func package_rows() -> Array:
	var kinds := _data_kinds()
	var out: Array = []
	for line: Variant in data.get("items", []):
		var cells: Array = Array(str(line).split("|"))
		while cells.size() < kinds.size():
			cells.append("0" if kinds[cells.size()] == "switch" else "")
		out.append(cells)
	return out


## The kind of each data column, in order ("" or "switch"); number
## columns have no cell and are left out.
func _data_kinds() -> Array:
	var out: Array = []
	for c: Array in _table_columns(1.0):
		if not _cellless(c[3]):
			out.append(c[3])
	return out


## Rows [param saved] (stored earlier) fitted to the package's items now:
## an item keeps its saved place and switches; items new in the package
## come after them, items gone from it are dropped. An item is known by
## its hidden cells (width 0 columns, e.g. a device code), so it can be
## renamed and keep its place; with no hidden column, by its cells that
## are not switches (then renaming one makes it new).
func merge_rows(saved: Array) -> Array:
	var kinds := _data_kinds()
	var keys: Array = []
	var d := 0
	for c: Array in _table_columns(1.0):
		if _cellless(c[3]):
			continue
		if c[2] <= 0.0 and c[3] != "switch":
			keys.append(d)
		d += 1
	if keys.is_empty():
		for i in kinds.size():
			if kinds[i] != "switch":
				keys.append(i)
	var key_of := func(cells: Array) -> String:
		var parts: Array = []
		for i: int in keys:
			parts.append(str(cells[i]) if i < cells.size() else "")
		return "|".join(parts)
	var fresh := package_rows()
	var by_key := {}
	for row: Array in fresh:
		by_key[key_of.call(row)] = row
	var out: Array = []
	for row: Variant in saved:
		if not row is Array:
			continue
		var key: String = key_of.call(row)
		if by_key.has(key):
			var cells: Array = by_key[key].duplicate()
			for i in kinds.size():
				if kinds[i] == "switch" and i < row.size():
					cells[i] = "1" if str(row[i]) == "1" else "0"
			out.append(cells)
			by_key.erase(key)
	for row: Array in fresh:
		if by_key.has(key_of.call(row)):
			out.append(row.duplicate())
	return out


## The item (0-based, in the whole list) under [param pos], -1 when none.
func _table_item_at(pos: Vector2) -> int:
	var row := int(pos.y / _table_row_height())
	var item := _table_top + row - 1
	if row < 1 or row > _table_rows() or item >= _table_items().size():
		return -1
	return item


## The dragged row goes to the row under [param pos].
func _table_move_to(pos: Vector2) -> void:
	var count := table_rows.size()
	if _table_moving < 0 or _table_moving >= count:
		return
	var row := clampi(int(pos.y / _table_row_height()), 1, _table_rows())
	var target := clampi(_table_top + row - 1, 0, count - 1)
	if target == _table_moving:
		return
	var moved: Variant = table_rows[_table_moving]
	table_rows.remove_at(_table_moving)
	table_rows.insert(target, moved)
	_table_moving = target
	_table_moved = true
	set_value_silently(float(target + 1))
	queue_redraw()


## A tap on a switch cell turns it on or off. Returns true when it was one.
func _table_switch_at(pos: Vector2) -> bool:
	var item := _table_item_at(pos)
	if item < 0 or table_rows.is_empty():
		return false
	var cols := _table_columns(size.x - (TABLE_BAR_SPACE if not _table_bar().is_empty() else 0.0))
	var d := 0
	for c: Array in cols:
		if _cellless(c[3]):
			continue
		if c[3] == "switch" and pos.x >= c[1] and pos.x < c[1] + c[2]:
			var cells: Array = table_rows[item]
			while cells.size() <= d:
				cells.append("0")
			cells[d] = "0" if str(cells[d]) == "1" else "1"
			rows_changed.emit(str(data.get("id", "")))
			queue_redraw()
			return true
		d += 1
	return false


## [title, start x, width] per column. "title:width" lines; the widths are
## shares of the block's width (a column without one gets 1).
## Width of the scroll bar on the right, and the space kept for it, when the
## list has more items than rows.
const TABLE_BAR := 10.0
const TABLE_BAR_SPACE := 14.0


## The scroll bar of a list with more items than rows: {"track", "thumb"}
## (Rects in the widget) and "max_top"; {} when the list fits.
func _table_bar() -> Dictionary:
	var count := _table_items().size()
	var rows := _table_rows()
	if rows <= 0 or count <= rows:
		return {}
	var h := _table_row_height()
	var row_gap := maxf(0.0, float(_style_or("rowGap", GuiTheme.value(pkg_theme, "tableRowGap"))))
	var track := Rect2(size.x - TABLE_BAR, h + row_gap / 2.0, TABLE_BAR, h * rows - row_gap)
	var thumb_h := maxf(16.0, track.size.y * float(rows) / count)
	var max_top := count - rows
	var at := float(clampi(_table_top, 0, max_top)) / max_top
	var thumb := Rect2(track.position.x, track.position.y + (track.size.y - thumb_h) * at, TABLE_BAR, thumb_h)
	return {"track": track, "thumb": thumb, "max_top": max_top}


## Scroll bar drag: the thumb's top goes to [param y] less where it was
## grabbed, and the list scrolls in proportion.
func _table_bar_drag_to(y: float) -> void:
	var bar := _table_bar()
	if bar.is_empty():
		return
	var track: Rect2 = bar["track"]
	var room: float = track.size.y - bar["thumb"].size.y
	var share := 0.0 if room <= 0.0 else clampf((y - _table_bar_grab - track.position.y) / room, 0.0, 1.0)
	_table_scroll_to(roundi(share * int(bar["max_top"])))


const COLUMN_KINDS := ["number", "switch", "account_id", "account_pw"]


## Columns whose cells are not in the items: the row's place and logins.
static func _cellless(kind: String) -> bool:
	return kind in ["number", "account_id", "account_pw"]


## A double-click at [param pos]: the cell under it is activated.
func _table_activate(pos: Vector2) -> void:
	var item := _table_item_at(pos)
	if item < 0:
		return
	var h := _table_row_height()
	var row_gap := maxf(0.0, float(_style_or("rowGap", GuiTheme.value(pkg_theme, "tableRowGap"))))
	var col_gap := maxf(0.0, float(_style_or("colGap", GuiTheme.value(pkg_theme, "tableColGap"))))
	var y := h * (item - _table_top + 1)
	for c: Array in _table_columns(size.x - (TABLE_BAR_SPACE if not _table_bar().is_empty() else 0.0)):
		if c[2] > 0.5 and pos.x >= c[1] and pos.x < c[1] + c[2]:
			var cell := Rect2(c[1] + col_gap / 2.0, y + row_gap / 2.0,
					maxf(1.0, c[2] - col_gap), maxf(1.0, h - row_gap))
			cell_activated.emit(str(data.get("id", "")), item, c[3], cell)
			return


func _table_columns(width: float) -> Array:
	var cols: Array = []
	var total := 0.0
	for line: Variant in data.get("columns", []):
		var text := str(line)
		var weight := 1.0
		var kind := ""
		# "title:width:kind": kind "number" (the row's place), "switch", or
		# "account_id" / "account_pw" (the login of slot row+1, site data).
		var colon := text.rfind(":")
		if colon >= 0 and text.substr(colon + 1).strip_edges() in COLUMN_KINDS:
			kind = text.substr(colon + 1).strip_edges()
			text = text.substr(0, colon)
			colon = text.rfind(":")
		if colon >= 0 and text.substr(colon + 1).strip_edges().is_valid_float():
			# Width 0: a hidden column (a code the device needs, say).
			weight = maxf(0.0, text.substr(colon + 1).to_float())
			text = text.substr(0, colon)
		cols.append([text.strip_edges(), weight, kind])
		total += weight
	var x := 0.0
	var out: Array = []
	for c: Array in cols:
		var w: float = width * float(c[1]) / maxf(0.1, total)
		out.append([c[0], x, w, c[2]])
		x += w
	return out


## Header titles, then one flat box per cell of each row with an item; the
## picked row (the value) in style.color.
func _draw_table() -> void:
	# Space between cells side by side (colGap) and between rows (rowGap), px.
	var col_gap := maxf(0.0, float(_style_or("colGap", GuiTheme.value(pkg_theme, "tableColGap"))))
	var row_gap := maxf(0.0, float(_style_or("rowGap", GuiTheme.value(pkg_theme, "tableRowGap"))))
	var h := _table_row_height()
	var items := _table_items()
	var scrolls := items.size() > _table_rows() and _table_rows() > 0
	var cols := _table_columns(size.x - (TABLE_BAR_SPACE if scrolls else 0.0))
	var head_ink := _color("headerColor", "text")
	for c: Array in cols:
		if c[2] > 0.5:
			_draw_text(Rect2(c[1], 0, c[2], h), c[0], head_ink)
	var picked := roundi(get_value())
	var ink := _color("textColor", "text")
	# Row text: centred, or to one side ("cellAlign"); to the left, leading
	# spaces stay, so a list can show a tree by indenting.
	var align := HORIZONTAL_ALIGNMENT_CENTER
	match str(_style_or("cellAlign", "center")):
		"left": align = HORIZONTAL_ALIGNMENT_LEFT
		"right": align = HORIZONTAL_ALIGNMENT_RIGHT
	var inset := 0.0 if align == HORIZONTAL_ALIGNMENT_CENTER else clampf(h * 0.3, 4.0, 12.0)
	var radius := minf(float(_style_or("radius", 4)), h / 3.0)
	_table_top = clampi(_table_top, 0, maxi(0, items.size() - _table_rows()))
	for r in clampi(items.size() - _table_top, 0, _table_rows()):
		var item := _table_top + r  # 0-based in the whole list
		var cells: PackedStringArray = items[item]
		var box := StyleBoxFlat.new()
		box.bg_color = _color("color", "primary") if item + 1 == picked else _color("background", "surface")
		box.set_corner_radius_all(int(radius))
		if item == _table_moving and _table_moved:
			box.bg_color = box.bg_color.lightened(0.25)
		var y := h * (r + 1)
		var d := 0  # the cell of this column (number columns have none)
		for i in cols.size():
			var kind: String = cols[i][3]
			if cols[i][2] <= 0.5:  # hidden
				if not _cellless(kind):
					d += 1
				continue
			var cell := Rect2(cols[i][1] + col_gap / 2.0, y + row_gap / 2.0,
					maxf(1.0, cols[i][2] - col_gap), maxf(1.0, h - row_gap))
			draw_style_box(box, cell)
			match kind:
				"number":
					_draw_text(cell, str(item + 1), ink)
				"account_id":
					_draw_text(cell, GuiSiteData.account_id(item + 1), ink)
				"account_pw":
					_draw_text(cell, "••••••" if GuiSiteData.account_has_pw(item + 1) else "", ink)
				"switch":
					var on := d < cells.size() and cells[d] == "1"
					var led := minf(cell.size.y * 0.27, cell.size.x * 0.2)
					_draw_lamp(cell.get_center(), led, _color("switchColor", "ok"), 1.0 if on else 0.0)
					d += 1
				_:
					if d < cells.size():
						var text := cells[d].strip_edges(align != HORIZONTAL_ALIGNMENT_LEFT, true)
						_draw_text(cell.grow_individual(-inset, 0, -inset, 0), text, ink, 0, align)
					d += 1
	# More items than rows: a thin bar on the right shows where the view is.
	var bar := _table_bar()
	if not bar.is_empty():
		draw_rect(bar["track"], Color(1, 1, 1, 0.1))
		var thumb: Rect2 = bar["thumb"]
		var look := StyleBoxFlat.new()
		# "barColor", else the row text colour, half seen: it stands out
		# from the rows whatever their colour. Brighter while dragged.
		var bar_style: Variant = _style("barColor", "")
		var bar_color := GuiTheme.to_color(bar_style) if bar_style != null and not str(bar_style).is_empty() \
				else Color(_color("textColor", "text"), 0.55)
		look.bg_color = bar_color
		if _table_bar_grab >= 0.0:
			look.bg_color = Color(bar_color.lightened(0.3), minf(1.0, bar_color.a + 0.3))
		look.set_corner_radius_all(int(TABLE_BAR / 2.0))
		draw_style_box(look, thumb)


## A button's lit colour: its "color", or with "colorFrom" (a one-of group
## name) that of the group's button it was engaged to when turned on, e.g.
## GPI 1 lit while 재난설정 was on stays green after 화재설정 goes on.
func accent_color() -> Color:
	if not str(data.get("colorFrom", "")).strip_edges().is_empty():
		var page_view := _page_view()
		var to := page_view.engaged_to(str(data.get("id", ""))) if page_view != null else ""
		var owner_view := page_view.get_view(to) if not to.is_empty() else null
		if owner_view != null:
			return owner_view.accent_color()
	return _color("color", "primary")


func _draw_button() -> void:
	var accent := accent_color()
	# An options button is never "on": its value picks the text, not the colour.
	var on := _norm() > 0.5 and not keeps_value()
	var face := accent if on else _color("background", "surface")
	var radius := int(_style("radius", "radius"))
	if str(_style("look", "buttonLook")) == "check":
		_draw_check(on)
		return
	if str(_style("look", "buttonLook")) == "3D":
		# On and off are both raised; only the face colour tells them apart.
		_draw_raised(face, radius)
		# Centred on the face, which is 5 px shorter than the block.
		draw_set_transform(Vector2(0, -2.5))
		_draw_button_content()
		draw_set_transform(Vector2.ZERO)
		return
	var box := StyleBoxFlat.new()
	box.bg_color = face
	box.border_color = accent
	box.set_border_width_all(2)
	box.set_corner_radius_all(radius)
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	_draw_button_content()


## The "check" look: no face, a tick box at the left and the text beside
## it (한국어, 영어 …). Lit = a ticked box in the button's colour.
func _draw_check(on: bool) -> void:
	var side := minf(size.y * 0.6, 24.0)
	var box := Rect2(2.0, (size.y - side) / 2.0, side, side)
	var look := StyleBoxFlat.new()
	look.bg_color = _color("color", "primary") if on else Color.WHITE
	look.set_corner_radius_all(3)
	look.border_color = _color("background", "surface")
	look.set_border_width_all(1)
	draw_style_box(look, box)
	if on:
		var tick := PackedVector2Array([
			box.position + Vector2(side * 0.2, side * 0.5),
			box.position + Vector2(side * 0.42, side * 0.74),
			box.position + Vector2(side * 0.82, side * 0.26)])
		draw_polyline(tick, Color.WHITE, maxf(2.0, side / 8.0), true)
	var x := box.end.x + 6.0
	_draw_text(Rect2(x, 0, maxf(1.0, size.x - x), size.y), _button_text(), _button_ink(),
			0, HORIZONTAL_ALIGNMENT_LEFT)


## A raised 3D button face: a soft drop shadow, a darker lip along the
## bottom and a face shaded light at the top to darker at the bottom, with a
## bright top edge.
func _draw_raised(face: Color, radius: int) -> void:
	const DEPTH := 5.0
	var body := Rect2(0, 0, size.x, size.y - DEPTH)
	var r := minf(float(radius), minf(body.size.x, body.size.y) / 2.0)

	var base := StyleBoxFlat.new()
	base.bg_color = face.darkened(0.55)
	base.set_corner_radius_all(int(r))
	base.shadow_color = Color(0, 0, 0, 0.5)
	base.shadow_size = 7
	base.shadow_offset = Vector2(0, 3)
	draw_style_box(base, Rect2(Vector2.ZERO, size))

	var top := face.lightened(0.28)
	var bottom := face.darkened(0.12)
	var outline := _rounded_rect(body, r)
	var colors := PackedColorArray()
	for pt: Vector2 in outline:
		colors.append(top.lerp(bottom, pt.y / body.size.y))
	draw_polygon(outline, colors)
	outline.append(outline[0])
	draw_polyline(outline, face.darkened(0.5), 1.0, true)
	draw_line(Vector2(r, 1.5), Vector2(body.end.x - r, 1.5), Color(1, 1, 1, 0.35), 1.0, true)


## The outline of [param rect] with corners rounded to [param r], clockwise.
static func _rounded_rect(rect: Rect2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	const STEPS := 6
	var centers := [Vector2(rect.end.x - r, rect.position.y + r), Vector2(rect.end.x - r, rect.end.y - r),
			Vector2(rect.position.x + r, rect.end.y - r), Vector2(rect.position.x + r, rect.position.y + r)]
	for c in 4:
		for i in STEPS + 1:
			var angle := -PI / 2.0 + (c + float(i) / STEPS) * PI / 2.0
			pts.append(centers[c] + Vector2(cos(angle), sin(angle)) * r)
	return pts


## A button's text colour: style.textColorOn while it is on, when set, else textColor.
func _button_ink() -> Color:
	var on_ink: Variant = _style("textColorOn", "")
	# Like its face, an options or input button is never "on".
	if _norm() > 0.5 and not keeps_value() and on_ink != null and not str(on_ink).is_empty():
		return GuiTheme.to_color(on_ink)
	return _color("textColor", "text")


## A button's text. A button with a "group" number shows that group's name
## from the site data (data/groups.json) when it has one, else its own text.
## Text set while the app runs (overrides) wins over both.
func _button_text() -> String:
	if is_number_input() and not overrides.has("text"):
		return str(roundi(get_value()))
	if is_text_input() and not text_value.is_empty() and not overrides.has("text"):
		if str(data.get("login", "")) == "pw":
			return "•".repeat(text_value.length())
		return text_value
	if is_cycle() and not overrides.has("text"):
		var opts := options()
		var index := roundi(get_value())
		if index >= 0 and index < opts.size():
			return expand(str(opts[index]))
		# No option picked (value -1): the button's own text, e.g. 차임파일.
	# "group" may be a $param in a repeat ("$grp").
	var group := expand(str(data.get("group", 0))).to_int()
	if group > 0 and not overrides.has("text"):
		var group_name := GuiSiteData.group_name(group)
		if not group_name.is_empty():
			return group_name
	return expand(str(_style("text", "")))


## The icons a button can draw (style.icon).
const ICONS := ["up", "down", "left", "right", "stop", "pause", "record", "rewind", "ffwd",
		"prev", "next", "connect", "vol_up", "vol_down", "mp3", "input", "file_prev", "file_next", "vu", "network", "mic"]


## style.iconImage (a picture, e.g. icons/icon_00.png beside the package)
## drawn whole inside [param icon_rect], tinted by style.iconColor when the
## widget sets one. Returns false when there is none or it cannot be read.
func _draw_icon_image(icon_rect: Rect2, path := "") -> bool:
	var tex := GuiAssets.texture(path if not path.is_empty() else str(_style_or("iconImage", "")))
	if tex == null:
		return false
	var tex_size := tex.get_size()
	var ratio := minf(icon_rect.size.x / tex_size.x, icon_rect.size.y / tex_size.y)
	var dst := tex_size * ratio
	var tint := Color.WHITE
	if _style("iconColor", "") != null:
		tint = _color("iconColor", "text")
	draw_texture_rect(tex, Rect2(icon_rect.position + (icon_rect.size - dst) / 2.0, dst), false, tint)
	return true


## The shape of icon [param icon] (one of ICONS) in [param icon_rect].
func _draw_icon_shape(icon: String, icon_rect: Rect2, icon_color: Color) -> void:
	match icon:
		"stop": _draw_stop(icon_rect, icon_color)
		"pause": _draw_pause(icon_rect, icon_color)
		"record": draw_circle(icon_rect.get_center(),
			minf(icon_rect.size.x, icon_rect.size.y) * 0.24, icon_color)
		"rewind": _draw_double_arrow(icon_rect, "left", icon_color)
		"ffwd": _draw_double_arrow(icon_rect, "right", icon_color)
		"prev": _draw_track_arrow(icon_rect, "left", icon_color)
		"next": _draw_track_arrow(icon_rect, "right", icon_color)
		"connect": _draw_unplug(icon_rect, icon_color)
		"network": _draw_network(icon_rect, icon_color)
		"mic": _draw_mic(icon_rect, icon_color)
		"vol_up": _draw_chime(icon_rect, true, icon_color)
		"vol_down": _draw_chime(icon_rect, false, icon_color)
		"mp3": _draw_file(icon_rect, "mp3", icon_color)
		"input": _draw_input(icon_rect, icon_color)
		"file_prev": _draw_file(icon_rect, "left", icon_color)
		"file_next": _draw_file(icon_rect, "right", icon_color)
		"vu": _draw_vu_icon(icon_rect)
		_: _draw_arrow(icon_rect, icon, icon_color)


## Text and icon of a button, centred in its block.
func _draw_button_content() -> void:
	var text := _button_text()
	var icon := str(_style("icon", "none"))
	var has_image := not str(_style_or("iconImage", "")).is_empty()
	if has_image:
		icon = "image"
	if icon in ICONS or has_image:
		# Record is red unless the widget sets its own icon colour.
		var icon_color := _color("iconColor", "danger" if icon == "record" else "text")
		# With text, the icon takes the upper part and the text the lower.
		var icon_rect := Rect2(Vector2.ZERO, size)
		if not text.is_empty():
			icon_rect.size.y = size.y * 0.6
			_draw_text(Rect2(0, size.y * 0.55, size.x, size.y * 0.45), text,
					_button_ink())
		if not _draw_icon_image(icon_rect) and icon in ICONS:
			_draw_icon_shape(icon, icon_rect, icon_color)
	else:
		_draw_text(Rect2(Vector2.ZERO, size), text, _button_ink())
	_draw_badge()


## style.badge: a small text in the top-left corner, e.g. "$zone" for the
## zone's number above its name.
func _draw_badge() -> void:
	var raw: Variant = _style("badge", "")
	var badge := "" if raw == null else expand(str(raw))
	if badge.is_empty():
		return
	var ink := _button_ink()
	ink.a *= 0.7
	var h := size.y * 0.42
	var pad := maxf(3.0, size.y * 0.08)
	_draw_text(Rect2(pad, pad * 0.5, size.x - pad * 2.0, h), badge, ink,
			maxi(9, int(h * 0.85)), HORIZONTAL_ALIGNMENT_LEFT)


## A solid square, the same visual weight as an arrow, centred in [param rect].
func _draw_stop(rect: Rect2, color: Color) -> void:
	var half := minf(rect.size.x, rect.size.y) * 0.21
	draw_rect(Rect2(rect.get_center() - Vector2(half, half), Vector2(half, half) * 2.0), color)


## The stop square split into two bars by a vertical gap.
func _draw_pause(rect: Rect2, color: Color) -> void:
	var half := minf(rect.size.x, rect.size.y) * 0.21
	var bar := Vector2(half * 0.7, half * 2.0)
	var top_left := rect.get_center() - Vector2(half, half)
	draw_rect(Rect2(top_left, bar), color)
	draw_rect(Rect2(top_left + Vector2(half * 2.0 - bar.x, 0), bar), color)


## Two normal arrows overlapping: fast forward ("right") or rewind ("left").
func _draw_double_arrow(rect: Rect2, direction: String, color: Color) -> void:
	_draw_arrow(rect, direction, color, -0.45)
	_draw_arrow(rect, direction, color, 0.45)


## A normal arrow with a bar at its tip: next track ("right") or previous
## track ("left").
func _draw_track_arrow(rect: Rect2, direction: String, color: Color) -> void:
	var r := minf(rect.size.x, rect.size.y) * 0.28
	var dir := 1.0 if direction == "right" else -1.0
	_draw_arrow(rect, direction, color, -0.2)
	# The arrow's tip ends at 0.8 r from the centre; the bar starts there.
	var c := rect.get_center()
	var near_x := c.x + dir * r * 0.8
	var far_x := c.x + dir * r * 1.15
	draw_rect(Rect2(minf(near_x, far_x), c.y - r, absf(far_x - near_x), r * 2.0), color)


## --- line icons -----------------------------------------------------------------
## Drawn on a square of half size r around the rect's centre: points are
## given in units of r, (-1, -1) top left … (1, 1) bottom right.

func _icon_frame(rect: Rect2) -> Array:
	return [rect.get_center(), minf(rect.size.x, rect.size.y) * 0.3]


func _icon_points(frame: Array, units: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for u: Vector2 in units:
		out.append(frame[0] + u * frame[1])
	return out


func _icon_line(frame: Array, units: Array, color: Color) -> void:
	draw_polyline(_icon_points(frame, units), color, maxf(1.5, frame[1] * 0.14), true)


## An unplugged plug: plug and socket pulled apart along the diagonal (plug lower left, socket
## upper right). Shapes are laid out along u (up-right) and v (across), then turned to the diagonal.
func _draw_unplug(rect: Rect2, color: Color) -> void:
	var f := _icon_frame(rect)
	var w: float = maxf(1.5, f[1] * 0.16)
	var uv := func(u: float, v: float) -> Vector2:
		return Vector2(u + v, -u + v) * 0.7071
	var radius := 0.42
	for side: float in [-1.0, 1.0]:  # -1 = plug, +1 = socket
		var face: float = 0.3 * side if side > 0.0 else -0.2
		var centre: float = face + side * 0.35
		var pts: Array = [uv.call(face, -radius), uv.call(face, radius)]
		for i in range(0, 13):
			var phi := PI * i / 12.0
			pts.append(uv.call(centre + side * radius * sin(phi), radius * cos(phi)))
		draw_colored_polygon(_icon_points(f, pts), color)
		var cable_from: float = centre + side * radius
		draw_polyline(_icon_points(f, [uv.call(cable_from - side * 0.1, 0.0), uv.call(cable_from + side * 0.35, 0.0)]),
				color, w, true)
	for v in [-0.2, 0.2]:
		draw_polyline(_icon_points(f, [uv.call(-0.2, v), uv.call(0.15, v)]), color, w, true)


## A microphone: a capsule on a cradle and stand.
func _draw_mic(rect: Rect2, color: Color) -> void:
	var f := _icon_frame(rect)
	var c: Vector2 = f[0]
	var r: float = f[1]
	draw_circle(c + Vector2(0, -0.45) * r, 0.32 * r, color)
	draw_rect(Rect2(c + Vector2(-0.32, -0.45) * r, Vector2(0.64, 0.7) * r), color)
	draw_circle(c + Vector2(0, 0.25) * r, 0.32 * r, color)
	draw_arc(c + Vector2(0, 0.05) * r, 0.58 * r, 0.0, PI, 20, color, maxf(1.5, r * 0.12), true)
	_icon_line(f, [Vector2(0, 0.63), Vector2(0, 0.95)], color)
	_icon_line(f, [Vector2(-0.35, 0.95), Vector2(0.35, 0.95)], color)


## Two computers, one up left and one down right, joined by a line.
func _draw_network(rect: Rect2, color: Color) -> void:
	var f := _icon_frame(rect)
	for at: Vector2 in [Vector2(-0.95, -0.9), Vector2(0.0, -0.05)]:
		draw_colored_polygon(_icon_points(f, [at, at + Vector2(0.95, 0), at + Vector2(0.95, 0.6),
				at + Vector2(0, 0.6)]), color)
		_icon_line(f, [at + Vector2(0.475, 0.6), at + Vector2(0.475, 0.78)], color)
		_icon_line(f, [at + Vector2(0.2, 0.8), at + Vector2(0.75, 0.8)], color)
	_icon_line(f, [Vector2(-0.4, 0.0), Vector2(-0.4, 0.4), Vector2(0.0, 0.4)], color)


## A wind chime: a bar with four tubes hanging from it. Chime up has the tubes getting shorter
## to the right; chime down is the mirror image (shorter to the left).
func _draw_chime(rect: Rect2, up: bool, color: Color) -> void:
	var f := _icon_frame(rect)
	var r: float = f[1]
	var c: Vector2 = f[0]
	draw_rect(Rect2(c + Vector2(-0.95, -0.9) * r, Vector2(1.9, 0.33) * r), color)
	for i in 4:
		var slot := i if up else 3 - i
		var x := (-0.645 + 0.43 * i) * r
		var bottom := 0.95 - 0.14 * slot
		draw_rect(Rect2(c + Vector2(x - 0.06 * r, -0.57 * r), Vector2(0.12, 0.2) * r), color)
		draw_rect(Rect2(c + Vector2(x - 0.145 * r, -0.41 * r), Vector2(0.29, bottom + 0.41) * r), color)


## A page with a folded corner and, inside, "MP3" or an arrow ("left", "right").
func _draw_file(rect: Rect2, inside: String, color: Color) -> void:
	var f := _icon_frame(rect)
	_icon_line(f, [Vector2(0.25, -0.95), Vector2(-0.7, -0.95), Vector2(-0.7, 0.95),
			Vector2(0.7, 0.95), Vector2(0.7, -0.5), Vector2(0.25, -0.95), Vector2(0.25, -0.5),
			Vector2(0.7, -0.5)], color)
	var r: float = f[1]
	match inside:
		"mp3":
			var box := Rect2(f[0] + Vector2(-1.0, 0.0) * r, Vector2(2.0, 0.7) * r)
			draw_rect(box.grow_individual(-r * 0.05, 0, -r * 0.05, 0), color)
			_draw_text(box, "MP3", _color("background", "surface"), maxi(8, int(r * 0.55)))
		"left", "right":
			var d := -1.0 if inside == "left" else 1.0
			_icon_line(f, [Vector2(-0.45 * d, 0.2), Vector2(0.4 * d, 0.2)], color)
			_icon_line(f, [Vector2(0.1 * d, -0.1), Vector2(0.45 * d, 0.2), Vector2(0.1 * d, 0.5)], color)


## An input: an arrow going into a jack socket.
func _draw_input(rect: Rect2, color: Color) -> void:
	var f := _icon_frame(rect)
	var r: float = f[1]
	draw_arc(f[0] + Vector2(0.45, 0) * r, r * 0.45, 0, TAU, 32, color, maxf(1.5, r * 0.14), true)
	draw_circle(f[0] + Vector2(0.45, 0) * r, r * 0.14, color)
	_icon_line(f, [Vector2(-0.95, 0), Vector2(-0.15, 0)], color)
	_icon_line(f, [Vector2(-0.45, -0.3), Vector2(-0.15, 0), Vector2(-0.45, 0.3)], color)


## A moving level meter: three columns of five LEDs, green, yellow, red at the
## top. Unlit LEDs stay faintly visible; _process keeps the levels moving.
func _draw_vu_icon(rect: Rect2) -> void:
	var f := _icon_frame(rect)
	var r: float = f[1]
	var colors := [Color("#E53935"), Color("#FDD835"), Color("#43A047"), Color("#43A047"), Color("#43A047")]
	var t := _vu_tick() * VU_FRAME_MSEC / 1000.0
	for col in 3:
		# Two waves of different speeds, so the columns do not move in step.
		var wave := 0.6 * sin(t * (7.0 + col * 1.7) + col * 2.1) + 0.4 * sin(t * (12.3 - col * 2.3) + col)
		var lit := clampi(roundi(3.0 + wave * 2.4), 1, 5)
		for row in 5:
			var at: Vector2 = f[0] + Vector2(-0.85 + col * 0.6, -0.9 + row * 0.38) * r
			var led: Color = colors[row]
			if row < 5 - lit:
				led.a = 0.22
			draw_rect(Rect2(at, Vector2(0.5, 0.26) * r), led)
	set_process(true)


## A solid triangle pointing [param direction], centred in [param rect].
## [param shift] moves it along its own direction, in multiples of its size.
func _draw_arrow(rect: Rect2, direction: String, color: Color, shift := 0.0) -> void:
	var r := minf(rect.size.x, rect.size.y) * 0.28
	var tip: Vector2 = {"up": Vector2.UP, "down": Vector2.DOWN,
		"left": Vector2.LEFT, "right": Vector2.RIGHT}[direction]
	var c := rect.get_center() + tip * r * shift
	var side := Vector2(-tip.y, tip.x)
	draw_colored_polygon(PackedVector2Array([
		c + tip * r,
		c - tip * r * 0.7 + side * r,
		c - tip * r * 0.7 - side * r,
	]), color)


## A fader's style.background, or a shade darker than the theme surface
## when it has none.
func _fader_background() -> Color:
	var own: Variant = _style("background", "")
	return _color("background", "surface").darkened(0.3) if own == null else GuiTheme.to_color(own)


## The strip behind a meter's segments: a fader + VU's style.meterBackground,
## else half as bright as the widget's background.
func _meter_background() -> Color:
	if data.get("type") in ["fader_meter", "channel"]:
		var own: Variant = _style("meterBackground", "")
		return _fader_background().darkened(0.5) if own == null else GuiTheme.to_color(own)
	return _color("background", "surface").darkened(0.5)


## Where a fader's cap goes inside [param area]: its "across" size
## (perpendicular to the travel) and "along" size, and the screen
## coordinate along the travel (y when vertical, x when horizontal) of the
## cap's centre at the lowest value ("lo") and at the highest ("hi").
##
## style.capWidth / capHeight set the cap size in px; 0 means across the
## whole fader less 4 px and, along it, the image's own proportions (or a
## default without an image). style.travelTop / travelBottom (px) keep the
## cap that far from the top and bottom ends (right and left ends on a
## horizontal fader).
func _fader_geom(area: Rect2) -> Dictionary:
	var tex := GuiAssets.texture(str(_style_or("capImage", "")))
	var vertical := _vertical()
	var o := area.position
	var s := area.size
	var across_len := s.x if vertical else s.y
	var along_len := s.y if vertical else s.x
	var across := float(_style_or("capWidth" if vertical else "capHeight", 0))
	var along := float(_style_or("capHeight" if vertical else "capWidth", 0))
	if across <= 0.0:
		across = across_len - 4.0
	if along <= 0.0:
		if tex:
			var ts := tex.get_size()
			along = across * (ts.y / ts.x if vertical else ts.x / ts.y)
		else:
			along = clampf(along_len * 0.08, 12.0, 40.0)
	across = clampf(across, 1.0, across_len)
	along = clampf(along, 1.0, along_len)
	var top := maxf(0.0, float(_style_or("travelTop", 0)))
	var bottom := maxf(0.0, float(_style_or("travelBottom", 0)))
	var lo: float
	var hi: float
	if vertical:
		lo = o.y + s.y - bottom - along / 2.0
		hi = o.y + top + along / 2.0
	else:
		lo = o.x + bottom + along / 2.0
		hi = o.x + s.x - top - along / 2.0
	return {"tex": tex, "across": across, "along": along, "lo": lo, "hi": hi}


## The fader of [param part] inside [param area].
##
## The guide line takes style.trackColor and style.trackWidth (0 hides it)
## and runs between style.trackTop and style.trackBottom px from the ends
## (right and left on a horizontal fader). The part of it below (or left
## of) the cap's centre is filled with style.color. The cap is
## style.capImage stretched to the cap size, or a light box without one.
## [param fill_background] paints [method _fader_background] over [param area]
## first; a fader + VU paints its whole block instead.
func _draw_fader(area: Rect2, part: String, fill_background := true) -> void:
	var accent := _color("color", "primary")
	var line_color := _color("trackColor", "border")
	var line_w := maxf(0.0, float(_style_or("trackWidth", 4)))
	var track_top := float(_style_or("trackTop", 8))
	var track_bottom := float(_style_or("trackBottom", 8))
	var g := _fader_geom(area)
	var across: float = g["across"]
	var along: float = g["along"]
	var center := lerpf(g["lo"], g["hi"], _norm(part))
	var o := area.position
	var s := area.size
	if fill_background:
		draw_rect(area, _fader_background())
	var cap: Rect2
	if _vertical():
		var cx := o.x + s.x / 2.0
		var y0 := o.y + track_top
		var y1 := o.y + s.y - track_bottom
		if line_w > 0.0 and y1 > y0:
			draw_line(Vector2(cx, y0), Vector2(cx, y1), line_color, line_w)
			if center < y1:
				draw_line(Vector2(cx, maxf(center, y0)), Vector2(cx, y1), accent, line_w)
		cap = Rect2(cx - across / 2.0, center - along / 2.0, across, along)
	else:
		var cy := o.y + s.y / 2.0
		var x0 := o.x + track_bottom
		var x1 := o.x + s.x - track_top
		if line_w > 0.0 and x1 > x0:
			draw_line(Vector2(x0, cy), Vector2(x1, cy), line_color, line_w)
			if center > x0:
				draw_line(Vector2(x0, cy), Vector2(minf(center, x1), cy), accent, line_w)
		cap = Rect2(center - along / 2.0, cy - across / 2.0, along, across)
	if g["tex"]:
		draw_texture_rect(g["tex"], cap, false)
	else:
		draw_rect(cap, Color(0.85, 0.85, 0.88))


func _knob_radius() -> float:
	return minf(size.x, size.y) / 2.0 - 4.0


func _draw_encoder() -> void:
	var body := _color("background", "surface")
	var radius := _knob_radius()
	draw_circle(size / 2.0, radius, body)
	_draw_knob_arc(radius - 3.0, "", _color("color", "primary"), body, 4.0, true)


## Two knobs on one shaft: a ring for the outer value around a smaller knob
## for the inner one, each with its own colour, e.g. outer = frequency,
## inner = gain.
func _draw_dual_encoder() -> void:
	var body := _color("background", "surface")
	var radius := _knob_radius()
	var inner := radius * INNER_RATIO
	draw_circle(size / 2.0, radius, body.darkened(0.25))
	_draw_knob_arc(radius - 3.0, "outer", _color("color", "primary"), body, 4.0, false)
	draw_circle(size / 2.0, inner, body)
	draw_arc(size / 2.0, inner, 0, TAU, 48, body.darkened(0.5), 2.0)
	_draw_knob_arc(inner - 4.0, "inner", _color("innerColor", "secondary"), body, 3.0, true)


## The value arc of [param part] at [param radius], and a pointer from the
## centre when [param pointer] is set (or a tick on the ring when not).
func _draw_knob_arc(radius: float, part: String, accent: Color, body: Color, width: float,
		pointer: bool) -> void:
	var center := size / 2.0
	var sweep := deg_to_rad(float(_motion(part).get("angleRange", 270)))
	# 0 is straight up; the sweep is centred on it.
	var start := -PI / 2.0 - sweep / 2.0
	var angle := start + sweep * _norm(part)
	draw_arc(center, radius, start, start + sweep, 48, body.lightened(0.2), width)
	draw_arc(center, radius, start, angle, 48, accent, width)
	var dir := Vector2.from_angle(angle)
	if pointer:
		draw_line(center, center + dir * (radius - 5.0), Color.WHITE, 3.0)
	else:
		draw_line(center + dir * (radius - 8.0), center + dir * (radius + 2.0), Color.WHITE, 3.0)


func _draw_led() -> void:
	var r := minf(size.x, size.y) / 2.0
	# Room around the ball for the bezel and, when lit, the glow.
	_draw_lamp(size / 2.0, r / 1.45, _color("color", "ok"), _norm())


## A lamp like a lit glass ball: a dark bezel, the ball shaded from its
## edge to a bright spot towards the top left, a white highlight, and when
## lit a soft glow around it. [param lit] 0 … 1: off (a dark grey ball)
## to fully on in [param color].
func _draw_lamp(center: Vector2, r: float, color: Color, lit: float) -> void:
	lit = clampf(lit, 0.0, 1.0)
	var off := Color(0.30, 0.31, 0.32)
	var base := off.lerp(color, lit)
	# Glow: rings fading out, only when lit.
	if lit > 0.0:
		for i in 8:
			var t := float(i) / 8.0
			draw_circle(center, r * (1.9 - t * 0.8), Color(color.lightened(0.2), 0.09 * lit * (0.3 + t)), true, -1.0, true)
	# Bezel: a dark ring with a faint light edge below.
	draw_circle(center, r * 1.14, Color(0.08, 0.08, 0.09), true, -1.0, true)
	draw_circle(center + Vector2(0, r * 0.04), r * 1.14, Color(1, 1, 1, 0.08), false, maxf(1.0, r * 0.06), true)
	# The ball: from a darker edge to a bright core up and left.
	# Lit, the glass shines from inside: a bright core, a rich edge.
	var edge := base.darkened(lerpf(0.55, 0.3, lit))
	var core := base.lightened(lerpf(0.25, 0.75, lit))
	var light := Vector2(-0.28, -0.32) * r
	var steps := 14
	for i in steps:
		var t := float(i) / float(steps - 1)
		var rr := r * (1.0 - t * 0.92)
		draw_circle(center + light * t, rr, edge.lerp(core, pow(t, 0.8)), true, -1.0, true)
	# Highlight: a soft white spot and a small bright one.
	draw_circle(center + Vector2(-0.34, -0.40) * r, r * 0.30, Color(1, 1, 1, 0.35), true, -1.0, true)
	draw_circle(center + Vector2(-0.38, -0.44) * r, r * 0.14, Color(1, 1, 1, 0.8), true, -1.0, true)


## A row of LED segments that light up from the bottom (or the left, when
## the block is wider than tall) with the value. The top style.redCount
## segments are red, the style.yellowCount below them yellow, the rest
## green. Unlit segments stay dim. Drawn inside [param area] from the
## value of [param part]; [param low_key] is the style key of the green.
func _draw_meter(area: Rect2, part: String, low_key: String) -> void:
	var gap := maxf(0.0, float(_style_or("segmentGap", 2)))
	var count := clampi(int(_style_or("segments", 12)), 2, 60)
	var red := clampi(int(_style_or("redCount", 1)), 0, count)
	var yellow := clampi(int(_style_or("yellowCount", 3)), 0, count - red)
	var low := _color(low_key, "ok")
	var mid := _color("warnColor", "warning")
	var high := _color("peakColor", "danger")
	var lit := roundi(_norm(part) * count)
	var vertical := _vertical()
	var o := area.position
	var s := area.size
	var length := s.y if vertical else s.x
	var seg := maxf(1.0, (length - gap * (count - 1)) / count)
	draw_rect(area, _meter_background())
	for i in count:
		var c := high if i >= count - red else (mid if i >= count - red - yellow else low)
		if i >= lit:
			c = c.darkened(0.8)
		var along := i * (seg + gap)
		var r := Rect2(o.x + 2, o.y + length - along - seg, s.x - 4, seg) if vertical \
				else Rect2(o.x + along, o.y + 2, seg, s.y - 4)
		draw_rect(r, c)


func _draw_image() -> void:
	var tex := GuiAssets.texture(str(data.get("style", {}).get("image", "")))
	if tex == null:
		_draw_placeholder("IMAGE")
		return
	_draw_fitted(tex, str(data.get("style", {}).get("fit", "contain")), Color.WHITE)


## A full-area picture behind the other blocks: a fill colour, then the image.
func _draw_background() -> void:
	var opacity := clampf(float(data.get("style", {}).get("opacity", 100)) / 100.0, 0.0, 1.0)
	var style: Dictionary = data.get("style", {})
	if style.has("background"):
		var fill := _color("background", "background")
		fill.a *= opacity
		draw_rect(Rect2(Vector2.ZERO, size), fill)
	var tex := GuiAssets.texture(str(data.get("style", {}).get("image", "")))
	if tex == null:
		if not interactive and not style.has("background"):
			_draw_placeholder("BACKGROUND")  # only in the Builder
		return
	_draw_fitted(tex, str(style.get("fit", "cover")), Color(1, 1, 1, opacity))


## [param tex] in the widget's rectangle:
##   "cover"    keeps proportions and fills it, cutting off what sticks out
##   "contain"  keeps proportions and shows all of it (the default)
##   "stretch"  fills it exactly
func _draw_fitted(tex: Texture2D, fit: String, tint: Color) -> void:
	var area := Rect2(Vector2.ZERO, size)
	var tex_size := tex.get_size()
	match fit:
		"stretch":
			draw_texture_rect(tex, area, false, tint)
		"cover":
			# Draw the middle part of the image that has the area's shape.
			var ratio := maxf(size.x / tex_size.x, size.y / tex_size.y)
			var src_size := size / ratio
			draw_texture_rect_region(tex, area, Rect2((tex_size - src_size) / 2.0, src_size), tint)
		_:
			var ratio := minf(size.x / tex_size.x, size.y / tex_size.y)
			var dst := tex_size * ratio
			draw_texture_rect(tex, Rect2((size - dst) / 2.0, dst), false, tint)


func _draw_placeholder(label: String) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.22, 0.22, 0.25, 0.6))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.45, 0.45, 0.5), false, 2.0)
	_draw_text(Rect2(Vector2.ZERO, size), label, Color(0.6, 0.6, 0.65))


## A box with an optional title bar across the top. Its children sit on the
## grid below the bar (GuiGrid._inner_box).
func _draw_panel() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = _color("background", "panel.background")
	box.border_color = _color("borderColor", "panel.border")
	box.set_border_width_all(int(_style("borderWidth", "panel.borderWidth")))
	var radius := int(_style("radius", "panel.radius"))
	box.set_corner_radius_all(radius)
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	var title := expand(str(data.get("title", "")))
	if title.is_empty():
		return
	var bar := Rect2(0, 0, size.x, minf(size.y, float(GuiTheme.value(pkg_theme, "panel.titleHeight"))))
	var band := StyleBoxFlat.new()
	band.bg_color = _theme_color("panel.titleBackground")
	band.corner_radius_top_left = radius
	band.corner_radius_top_right = radius
	draw_style_box(band, bar)
	var pad := float(GuiTheme.value(pkg_theme, "panel.padding"))
	_draw_text(bar.grow_individual(-pad, 0, -pad, 0), title, _theme_color("panel.titleColor"),
			int(GuiTheme.value(pkg_theme, "panel.titleFontSize")), HORIZONTAL_ALIGNMENT_LEFT,
			str(GuiTheme.value(pkg_theme, "panel.titleFontWeight")))


## A blurred text shadow. Canvas drawing has no blur, so the shadow is
## stacked from outlines that grow by [param blur] px in a few steps, each
## faint: where they all overlap (the glyph itself) the colour reaches its
## full strength, and it fades out towards the widest outline.
func _draw_soft_shadow(font: Font, at: Vector2, text: String, align: HorizontalAlignment,
		width: float, font_size: int, outline: int, blur: int, color: Color) -> void:
	# Two layers per pixel of blur keeps the steps from showing.
	var steps := clampi(blur * 2, 2, 24)
	# Alpha per layer such that steps + 1 overlapping layers add up to color.a.
	var layer := color
	layer.a = 1.0 - pow(1.0 - color.a, 1.0 / (steps + 1))
	var just := TextServer.JUSTIFICATION_NONE
	for i in range(steps, 0, -1):
		var grow := outline + blur * float(i) / steps
		draw_string_outline(font, at, text, align, width, font_size, roundi(grow * 2.0), layer, just)
	draw_string(font, at, text, align, width, font_size, layer, just)


## [param text] centred vertically in [param rect]. Font size 0 and an empty
## weight mean the widget's own (style.fontSize / style.fontWeight, else the
## theme's).
func _draw_text(rect: Rect2, text: String, color: Color, font_size := 0,
		align := HORIZONTAL_ALIGNMENT_CENTER, weight := "") -> void:
	if text.is_empty():
		return
	if weight.is_empty():
		weight = str(_style("fontWeight", "fontWeight"))
	var font := GuiFonts.of(weight)
	if font_size <= 0:
		font_size = int(_style("fontSize", "fontSize"))
	if "\n" in text:
		# Several lines ("불러오기\nDEV → PC"): stacked, the block centred.
		var lines := text.split("\n")
		var step := font.get_height(font_size) * 1.15
		var top := rect.position.y + (rect.size.y - step * lines.size()) / 2.0
		for i in lines.size():
			_draw_text(Rect2(rect.position.x, top + step * i, rect.size.x, step), lines[i], color,
					font_size, align, weight)
		return
	var y := rect.position.y + (rect.size.y + font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	var pos := Vector2(rect.position.x, y)
	var just := TextServer.JUSTIFICATION_NONE
	var outline := int(_style("textOutline", "textOutline"))
	var shadow := int(_style("textShadow", "textShadow"))
	# Back to front: shadow (with the outline's thickness), outline, text.
	if shadow > 0:
		var shadow_color := _color("textShadowColor", "textShadowColor")
		var at := pos + Vector2(shadow, shadow)
		var blur := int(_style("textShadowBlur", "textShadowBlur"))
		if blur > 0:
			_draw_soft_shadow(font, at, text, align, rect.size.x, font_size, outline, blur,
					shadow_color)
		else:
			if outline > 0:
				draw_string_outline(font, at, text, align, rect.size.x, font_size, outline * 2,
						shadow_color, just)
			draw_string(font, at, text, align, rect.size.x, font_size, shadow_color, just)
	if outline > 0:
		# Godot's outline size is the full stroke, half of it outside the glyph.
		draw_string_outline(font, pos, text, align, rect.size.x, font_size, outline * 2,
				_color("textOutlineColor", "textOutlineColor"), just)
	draw_string(font, pos, text, align, rect.size.x, font_size, color, just)
