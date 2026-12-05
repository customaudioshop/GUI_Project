class_name GuiScrollView
extends GuiWidgetView
## A scroll area: more columns than it shows, moved sideways.
##
## Its blocks live in [member content], which slides behind a clipping window.
## One row of the area holds the bar: an arrow at each end and between them the
## bank buttons ("1–16", "17–32") and a track whose thumb shows which part is
## on screen.
##
## In the Player it moves by the arrows and bank buttons, by dragging the thumb, by a sideways
## swipe on an empty spot or a label (never on a control, so a swipe cannot
## change a level by accident) and by a sideways or Shift mouse wheel. When it
## comes to rest it lines up with a block's left edge, so no channel strip is
## left cut in half. The Builder's canvas scrolls it with scroll_to().

## The area moved to [param cols] columns.
signal scrolled(widget_id: String, cols: float)

const SWIPE_START := 8.0      ## px a press must travel before it is a swipe.
const SNAP_TIME := 0.18
const WHEEL_COLS := 2.0
## How much sideways trackpad pan makes one arrow step.
const PAN_PER_STEP := 6.0

var content := Control.new()  ## Holds the area's blocks.
var _window := Control.new()  ## Takes swipes on empty spots.
## Clips the blocks, a little outside the window so a 3D button's shadow
## fades out instead of being cut into a dark band: SHADOW_ROOM above and
## below, and less than half a gap at the sides (no next bank shows).
var _clip := Control.new()
const SHADOW_ROOM := 10.0
var _room := Vector2.ZERO

var _offset := 0.0            ## Columns scrolled.
var _max := 0.0
var _min := 0.0               ## Columns scrolled at the left end: empty banks before it.
var _view_cols := 1.0
var _pitch := 1.0             ## px from one column to the next.
var _view := Rect2()          ## The window, in this view's coordinates.
var _bar := Rect2()           ## The bar, likewise; empty without arrows.

enum Grab { NONE, CONTENT, THUMB }
var _grab := Grab.NONE
var _grab_x := 0.0
var _grab_offset := 0.0
var _pan := 0.0               ## Trackpad pan not yet turned into a step.
var _swiping := false
var _tween: Tween


func _init() -> void:
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.add_child(content)
	_window.add_child(_clip)
	add_child(_window)
	_window.gui_input.connect(_on_window_input)


func setup(widget: Dictionary, package_theme: Dictionary, is_interactive: bool,
		group_params := {}) -> void:
	super(widget, package_theme, is_interactive, group_params)
	mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	_window.mouse_filter = mouse_filter


## Takes the area's GuiGrid.layout_page entry.
func set_metrics(entry: Dictionary) -> void:
	var origin: Vector2 = entry["rect"].position
	_view = Rect2(entry["viewport"].position - origin, entry["viewport"].size)
	_bar = Rect2()
	if entry["bar"].has_area():
		_bar = Rect2(entry["bar"].position - origin, entry["bar"].size)
	_offset = entry["scroll_cols"]
	_max = entry["max_cols"]
	_view_cols = entry["view_cols"]
	_pitch = GuiGrid.pitch(entry).x
	_window.position = _view.position
	_window.size = _view.size
	var gap := maxf(0.0, _pitch - GuiGrid.cell_size(entry).x)
	_room = Vector2(maxf(0.0, floorf(gap / 2.0) - 1.0), SHADOW_ROOM)
	_clip.position = -_room
	_clip.size = _view.size + _room * 2.0
	# Banks before the first block are left out, e.g. bank A of the GPI area
	# when there are no onboard GPIs (its repeat set to 0 copies). The banks
	# end with the last block when the grid is no wider ("cols").
	_min = 0.0
	var blocks := _blocks()
	if not blocks.is_empty():
		var first: float = blocks.map(func(b: Dictionary) -> float: return b["col"]).min()
		_min = minf(floorf(first / _bank_length()) * _bank_length(), _max)
	_offset = clampf(_offset, _min, _max)
	_move_content()


func _bank_length() -> float:
	var length := float(data.get("bank", 0))
	return length if length > 0.0 else _view_cols


func _move_content() -> void:
	# The blocks' positions are relative to the whole area.
	content.position = Vector2(-_offset * _pitch, 0) - _view.position + _room
	queue_redraw()


func scroll_to(cols: float) -> void:
	cols = clampf(cols, _min, _max)
	if is_equal_approx(cols, _offset):
		return
	_offset = cols
	_move_content()
	scrolled.emit(data.get("id", ""), _offset)


## The arrows' step in columns: "step", or half of what shows.
func step_cols() -> float:
	var step := float(data.get("step", 0))
	return step if step > 0.0 else maxf(1.0, floorf(_view_cols / 2.0))


## The places the area rests at: the left edge of each block, and both ends.
func _stops() -> Array[float]:
	var out: Array[float] = [_min, _max]
	var blocks := _blocks()
	for b: Dictionary in blocks:
		if b["col"] < _max and b["col"] > _min:
			out.append(b["col"])
	if blocks.is_empty():
		# Nothing to line up with (an empty 선번장): every arrow step is a stop.
		var at := _min + step_cols()
		while at < _max:
			out.append(at)
			at += step_cols()
	return out


## The control that clips the blocks (drops onto the area land on it).
func window() -> Control:
	return _window


## The area's blocks as {"col": left column, "params"}, backgrounds left
## out. Each copy in a repeat area counts as a block of its own, with the
## repeat's number as its params ({"dev": 5}), so banks of copies read "1–4".
func _blocks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for w: Dictionary in data.get("children", []):
		if GuiWidgetTypes.is_back(w["type"]):
			continue
		if w["type"] != "repeat":
			out.append({"col": float(w.get("col", 0)), "params": w.get("params", {})})
			continue
		if GuiPackage.is_empty_repeat(w):
			continue
		var param := str(w.get("param", "n"))
		for copy: Dictionary in w.get("children", []):
			var number: Variant = copy.get("params", {}).get(param)
			out.append({"col": float(w.get("col", 0)) + float(copy.get("col", 0)),
				"params": {param: number} if number != null else {}})
	return out


func _nearest_stop(cols: float) -> float:
	var best := 0.0
	for stop in _stops():
		if absf(stop - cols) < absf(best - cols):
			best = stop
	return best


## Where one press of an arrow ([param direction] -1 or 1) goes: a step on,
## lined up with a block, and always at least to the next stop that way.
func arrow_target(direction: int) -> float:
	var target := _nearest_stop(clampf(_offset + direction * step_cols(), _min, _max))
	if (target - _offset) * direction > 0.01:
		return target
	return _next_stop(direction)


## The first stop beyond the current place, going [param direction].
func _next_stop(direction: float) -> float:
	var next := _max if direction > 0 else _min
	for stop in _stops():
		if (stop - _offset) * direction > 0.01 and absf(stop - _offset) < absf(next - _offset):
			next = stop
	return next


func _glide_to(cols: float) -> void:
	_stop_glide()
	if is_equal_approx(cols, _offset):
		return
	_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_method(scroll_to, _offset, cols, SNAP_TIME)


func _stop_glide() -> void:
	if _tween:
		_tween.kill()
		_tween = null


## --- the bar -------------------------------------------------------------------

## The banks: a stretch of "bank" columns each (0 = as many as show), e.g.
## channels 1-16 and 17-32. Each is {"at": the columns scrolled that show it,
## "name"}. [] when there is nothing to switch between or "bankButtons" is off.
##
## A bank's name comes from "bankNames" ("Inputs, Returns"), else, with
## "bankLabel" "range" (the default), from the first group param of the blocks
## in it ("1–16" from their ch) or their count from the left, else its number
## (1, 2, 3 …).
func banks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (data.get("bankButtons", true) or _pages_bar()) or _max - _min <= 0.01:
		return out
	var length := _bank_length()
	var names := str(data.get("bankNames", "")).split(",", false)
	var numbered: bool = data.get("bankLabel", "range") == "number"
	for i in range(roundi(_min / length), ceili(_max / length - 0.001) + 1):
		var bank_name := ""
		if i < names.size():
			bank_name = names[i].strip_edges()
		elif not numbered:
			bank_name = _bank_range(i * length, (i + 1) * length)
		out.append({"at": clampf(i * length, _min, _max),
				"name": bank_name if not bank_name.is_empty() else str(i + 1)})
	return out


## "1–16": the lowest and highest first param of the blocks whose left edge is
## in columns [param from] up to [param to]. When no block in the area has a
## numeric param (plain buttons, not channel groups), the blocks are counted
## from the left instead, blocks starting in the same column counting once:
## eight buttons per bank give "1–8", "9–16". "" when the bank is empty.
func _bank_range(from: float, to: float) -> String:
	var lo := INF
	var hi := -INF
	var blocks := _blocks()
	for b: Dictionary in blocks:
		var values: Array = b["params"].values()
		var col: float = b["col"]
		if col >= from and col < to and not values.is_empty() \
				and (values[0] is float or values[0] is int):
			lo = minf(lo, values[0])
			hi = maxf(hi, values[0])
	if lo > hi and not blocks.any(_has_number):
		var cols := {}
		for b: Dictionary in blocks:
			cols[int(b["col"])] = true
		var order := cols.keys()
		order.sort()
		for i in order.size():
			if order[i] >= from and order[i] < to:
				lo = minf(lo, i + 1)
				hi = maxf(hi, i + 1)
	if lo > hi:
		return ""
	var first := GuiPackage.param_text(float(lo))
	return first if is_equal_approx(lo, hi) else "%s–%s" % [first, GuiPackage.param_text(float(hi))]


static func _has_number(b: Dictionary) -> bool:
	var values: Array = b["params"].values()
	return not values.is_empty() and (values[0] is float or values[0] is int)


## The bank on screen: the one whose place is closest.
func _current_bank(list: Array[Dictionary]) -> int:
	var best := 0
	for i in list.size():
		if absf(list[i]["at"] - _offset) < absf(list[best]["at"] - _offset):
			best = i
	return best


## "barStyle" "pages": the bar is only "< 1 2 3 >" in the middle, small
## arrows and the bank numbers, with no track.
func _pages_bar() -> bool:
	return data.get("barStyle", "track") == "pages"


## The bar's "left" and "right" arrows, the "banks" buttons (one Rect2 each),
## "bank_ids" (the bank each button is for) and the "track". With too many
## banks to fit, the buttons are left out (pages bar: only the current one).
func bar_parts() -> Dictionary:
	if _pages_bar():
		return _pages_parts()
	var arrow := minf(_bar.size.y * 2.0, _bar.size.x / 6.0)
	var gap := minf(8.0, arrow / 8.0)
	var x := _bar.position.x + arrow + gap
	var end := _bar.end.x - arrow - gap
	var buttons: Array[Rect2] = []
	var count := banks().size()
	if count > 0:
		var width := minf(_bar.size.y * 2.0, (end - x) * 0.65 / count - gap)
		if width < _bar.size.y * 0.8:
			# Many banks (32 pages of 2 devices): narrower buttons, and they
			# take most of the bar, leaving the track a short stub.
			width = (end - x) * 0.9 / count - gap
		if width >= _bar.size.y * 0.55:
			for i in count:
				buttons.append(Rect2(x, _bar.position.y, width, _bar.size.y))
				x += width + gap
	return {
		"left": Rect2(_bar.position, Vector2(arrow, _bar.size.y)),
		"right": Rect2(_bar.end.x - arrow, _bar.position.y, arrow, _bar.size.y),
		"banks": buttons,
		"bank_ids": range(buttons.size()),
		"track": Rect2(x, _bar.position.y, maxf(1.0, end - x), _bar.size.y),
	}


func _pages_parts() -> Dictionary:
	var h := _bar.size.y
	var item := h * 1.1
	var list := banks()
	var ids := range(list.size())
	if 2.0 * h + ids.size() * item > _bar.size.x * 0.9:
		ids = [_current_bank(list)] if not list.is_empty() else []
	var x := _bar.get_center().x - (2.0 * h + ids.size() * item) / 2.0
	var y := _bar.position.y
	var left := Rect2(x, y, h, h)
	x += h
	var buttons: Array[Rect2] = []
	for i in ids.size():
		buttons.append(Rect2(x, y, item, h))
		x += item
	return {"left": left, "right": Rect2(x, y, h, h), "banks": buttons,
		"bank_ids": ids, "track": Rect2(x, y, 0, 0)}


## What a press at [param pos] (this view's coordinates) on an arrow or bank
## button scrolls to, or -1 when it is on neither.
func button_target(pos: Vector2) -> float:
	if not _bar.has_area():
		return -1.0
	var parts := bar_parts()
	if parts["left"].has_point(pos):
		return arrow_target(-1)
	if parts["right"].has_point(pos):
		return arrow_target(1)
	var buttons: Array[Rect2] = parts["banks"]
	for i in buttons.size():
		if buttons[i].has_point(pos):
			return banks()[parts["bank_ids"][i]]["at"]
	return -1.0


func _thumb() -> Rect2:
	var track: Rect2 = bar_parts()["track"]
	var total := _view_cols + _max
	var width := track.size.x * _view_cols / total
	return Rect2(track.position.x + track.size.x * _offset / total,
			track.get_center().y - track.size.y * 0.2, width, track.size.y * 0.4)


func _draw() -> void:
	if data.get("style", {}).has("background"):
		draw_rect(Rect2(Vector2.ZERO, size), _color("background", "background"))
	if not _bar.has_area():
		return
	var parts := bar_parts()
	if _pages_bar():
		_draw_pages_bar(parts)
		return
	var buttons: Array[Rect2] = parts["banks"]
	if not buttons.is_empty():
		var list := banks()
		var current := _current_bank(list)
		for i in buttons.size():
			_draw_bank_button(buttons[i], list[i]["name"], i == current)
	_draw_bar_arrow(parts["left"], "left", _offset > _min + 0.01)
	_draw_bar_arrow(parts["right"], "right", _offset < _max - 0.01)
	var track: Rect2 = parts["track"]
	var thumb := _thumb()
	var groove := StyleBoxFlat.new()
	groove.bg_color = _color("background", "surface") if not data.get("style", {}).has("background") \
			else _theme_color("surface")
	groove.set_corner_radius_all(int(thumb.size.y / 2.0))
	draw_style_box(groove, Rect2(track.position.x, thumb.position.y, track.size.x, thumb.size.y))
	var handle := groove.duplicate() as StyleBoxFlat
	handle.bg_color = _color("color", "primary")
	draw_style_box(handle, thumb)


## "< 1 2 3 >": the bank on screen in bold text colour, the others dimmed.
func _draw_pages_bar(parts: Dictionary) -> void:
	var ink := _color("color", "text")
	var dim := ink
	dim.a = 0.45
	var off := ink
	off.a = 0.18
	_draw_arrow(parts["left"], "left", ink if _offset > _min + 0.01 else off)
	_draw_arrow(parts["right"], "right", ink if _offset < _max - 0.01 else off)
	var buttons: Array[Rect2] = parts["banks"]
	if buttons.is_empty():
		return
	var list := banks()
	var current := _current_bank(list)
	var font_size := int(_bar.size.y * 0.55)
	for i in buttons.size():
		var bank: int = parts["bank_ids"][i]
		var on := bank == current
		_draw_text(buttons[i], list[bank]["name"], ink if on else dim, font_size,
				HORIZONTAL_ALIGNMENT_CENTER, "bold" if on else "")


## A bank button, filled while its bank is on screen.
func _draw_bank_button(rect: Rect2, text: String, on: bool) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = _color("color", "primary") if on else _theme_color("surface")
	box.border_color = _color("color", "primary")
	box.set_border_width_all(2)
	box.set_corner_radius_all(int(GuiTheme.value(pkg_theme, "radius")))
	draw_style_box(box, rect)
	var font_size := mini(int(GuiTheme.value(pkg_theme, "fontSize")), int(rect.size.y * 0.5))
	_draw_text(rect, text, _theme_color("text"), font_size)


## An arrow button, dimmed when there is nothing further that way.
func _draw_bar_arrow(rect: Rect2, direction: String, enabled: bool) -> void:
	var accent := _color("color", "primary")
	var ink := _theme_color("text")
	if not enabled:
		accent.a = 0.35
		ink.a = 0.3
	var box := StyleBoxFlat.new()
	box.bg_color = _theme_color("surface")
	box.border_color = accent
	box.set_border_width_all(2)
	box.set_corner_radius_all(int(GuiTheme.value(pkg_theme, "radius")))
	draw_style_box(box, rect)
	_draw_arrow(rect, direction, ink)


## --- input (Player only) --------------------------------------------------------

## Presses on the bar. (Presses on the window arrive in _on_window_input.)
func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	if _wheel(event):
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			_end_grab()
		elif _bar.has_point(event.position):
			_press_bar(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _grab == Grab.THUMB and bar_parts()["track"].has_area():
		var track: Rect2 = bar_parts()["track"]
		# The thumb jumps by arrow steps (a page of devices), not column by column.
		scroll_to(step_stop(_grab_offset + (event.position.x - _grab_x) / track.size.x * (_view_cols + _max)))
		accept_event()


func _press_bar(pos: Vector2) -> void:
	var parts := bar_parts()
	var target := button_target(pos)
	if target >= 0.0:
		_glide_to(target)
	elif parts["track"].has_point(pos):
		_stop_glide()
		# A press beside the thumb brings the thumb there.
		var thumb := _thumb()
		if pos.x < thumb.position.x or pos.x > thumb.end.x:
			var track: Rect2 = parts["track"]
			scroll_to(step_stop((pos.x - track.position.x) / track.size.x * (_view_cols + _max) - _view_cols / 2.0))
		_grab = Grab.THUMB
		_grab_x = pos.x
		_grab_offset = _offset


func _on_window_input(event: InputEvent) -> void:
	if not interactive:
		return
	if _wheel(event):
		_window.accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_stop_glide()
			_grab = Grab.CONTENT
			_grab_x = event.position.x
			_grab_offset = _offset
			_swiping = false
		else:
			_end_grab()
		_window.accept_event()
	elif event is InputEventMouseMotion and _grab == Grab.CONTENT:
		var moved: float = event.position.x - _grab_x
		_swiping = _swiping or absf(moved) >= SWIPE_START
		if _swiping:
			scroll_to(_grab_offset - moved / _pitch)
		_window.accept_event()


func _end_grab() -> void:
	if _grab != Grab.NONE:
		_grab = Grab.NONE
		_glide_to(_nearest_stop(_offset))


## A sideways wheel, Shift + wheel or a sideways two-finger pan. A plain
## vertical wheel is left alone.
func _wheel(event: InputEvent) -> bool:
	var direction := wheel_direction(event, false)
	if is_zero_approx(direction):
		return false
	_stop_glide()
	var step := wheel_step(event, direction)
	if step != 0:
		_glide_to(arrow_target(step))
	return true


## Turns a wheel or pan into arrow steps: each wheel click is one step; a
## trackpad pan is one step per PAN_PER_STEP of movement. 0 = not yet.
func wheel_step(event: InputEvent, direction: float) -> int:
	if not event is InputEventPanGesture:
		_pan = 0.0
		return int(signf(direction))
	if signf(direction) != signf(_pan):
		_pan = 0.0
	_pan += direction
	if absf(_pan) < PAN_PER_STEP:
		return 0
	var step := int(signf(_pan))
	_pan = 0.0
	return step


## The place an arrow step lines up with nearest to [param cols]: a multiple
## of the step, moved onto a block edge.
func step_stop(cols: float) -> float:
	var step := step_cols()
	return _nearest_stop(clampf(roundf(cols / step) * step, _min, _max))


## Which way [param event] scrolls sideways: negative is left, positive right,
## 0 not at all. With [param any_wheel] a plain vertical wheel counts too.
static func wheel_direction(event: InputEvent, any_wheel: bool) -> float:
	if event is InputEventPanGesture:
		if absf(event.delta.x) > absf(event.delta.y) or event.shift_pressed or any_wheel:
			return event.delta.x if absf(event.delta.x) > absf(event.delta.y) else event.delta.y
		return 0.0
	if not (event is InputEventMouseButton and event.pressed):
		return 0.0
	var sideways: bool = event.shift_pressed or any_wheel
	match event.button_index:
		MOUSE_BUTTON_WHEEL_LEFT: return -1.0
		MOUSE_BUTTON_WHEEL_RIGHT: return 1.0
		MOUSE_BUTTON_WHEEL_UP: return -1.0 if sideways else 0.0
		MOUSE_BUTTON_WHEEL_DOWN: return 1.0 if sideways else 0.0
	return 0.0
