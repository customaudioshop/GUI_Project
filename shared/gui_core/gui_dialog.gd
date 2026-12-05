class_name GuiDialog
extends Control
## A message over the page that must be answered before anything else:
## confirm() asks 예 / 아니오, alert() only tells (확인). The page behind
## is dimmed and takes no touches while it is open. Colours come from the
## package theme (surface, primary, text).

signal answered(yes: bool)

var _theme: Dictionary
var _asks := false  ## 예 / 아니오 rather than only 확인


## Asks [param message] over [param page]; [param on_yes] runs on 예.
static func confirm(page: Control, pkg_theme: Dictionary, message: String, on_yes: Callable) -> GuiDialog:
	var d := _open(page, pkg_theme, message, ["예", "아니오"])
	d.answered.connect(func(yes: bool) -> void:
		if yes:
			on_yes.call())
	return d


## Tells [param message] over [param page] (one 확인 button).
static func alert(page: Control, pkg_theme: Dictionary, message: String) -> GuiDialog:
	return _open(page, pkg_theme, message, ["확인"])


static func _open(page: Control, pkg_theme: Dictionary, message: String, buttons: Array) -> GuiDialog:
	var old := page.get_node_or_null("GuiDialog")
	if old != null:
		old.name = "GuiDialogOld"
		old.queue_free()
	var d := GuiDialog.new()
	d.name = "GuiDialog"
	d._theme = pkg_theme
	d._asks = buttons.size() > 1
	d._build(page.size, message, buttons)
	page.add_child(d)
	return d


func _color(path: String) -> Color:
	return GuiTheme.to_color(GuiTheme.value(_theme, path))


func _build(area: Vector2, message: String, buttons: Array) -> void:
	position = Vector2.ZERO
	size = area
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.size = area
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var unit := clampf(area.y / 40.0, 12.0, 40.0)  # text size, from the page height
	var box := PanelContainer.new()
	var look := StyleBoxFlat.new()
	look.bg_color = _color("surface").darkened(0.25)
	look.border_color = _color("primary")
	look.set_border_width_all(2)
	look.set_corner_radius_all(int(unit * 0.5))
	look.set_content_margin_all(unit * 1.2)
	box.add_theme_stylebox_override("panel", look)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(unit * 1.2))
	box.add_child(column)

	var label := Label.new()
	label.text = message
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = minf(area.x * 0.8, unit * 26.0)
	label.add_theme_font_override("font", GuiFonts.of("normal"))
	label.add_theme_font_size_override("font_size", int(unit))
	label.add_theme_color_override("font_color", _color("text"))
	column.add_child(label)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(unit))
	column.add_child(row)
	for i in buttons.size():
		var b := Button.new()
		b.text = str(buttons[i])
		b.custom_minimum_size = Vector2(unit * 6.0, unit * 2.4)
		b.add_theme_font_override("font", GuiFonts.of("bold"))
		b.add_theme_font_size_override("font_size", int(unit))
		for state in ["normal", "hover", "pressed", "focus"]:
			var face := StyleBoxFlat.new()
			face.bg_color = _color("primary") if i == 0 else _color("surface")
			if state == "hover":
				face.bg_color = face.bg_color.lightened(0.15)
			elif state == "pressed":
				face.bg_color = face.bg_color.darkened(0.2)
			face.set_corner_radius_all(int(unit * 0.3))
			b.add_theme_stylebox_override(state, face)
		b.add_theme_color_override("font_color", _color("text"))
		b.pressed.connect(_answer.bind(i == 0 and buttons.size() > 1))
		row.add_child(b)

	add_child(box)
	box.reset_size()
	box.position = (area - box.get_combined_minimum_size()) / 2.0


func _answer(yes: bool) -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	answered.emit(yes)


func _unhandled_key_input(event: InputEvent) -> void:
	# Enter answers the first button, Esc the last.
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			get_viewport().set_input_as_handled()
			_answer(_asks)
		elif event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_answer(false)
