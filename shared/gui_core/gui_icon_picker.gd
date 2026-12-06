class_name GuiIconPicker
extends Control
## A window over the page to pick one of the pictures in a folder (e.g. the
## icons folder beside the package): a grid of the pictures, 기본 (back to
## the widget's own icon) and 취소. The page behind is dimmed and takes no
## touches while it is open. Colours come from the package theme.

signal picked(path: String)  ## the picture's path as a package keeps it, "" for 기본

const IMAGE_EXT := ["png", "jpg", "jpeg", "webp", "svg", "bmp"]

var _theme: Dictionary


## Opens the picker over [param page]. [param folder] is relative to the
## package's folder (or absolute); [param on_pick] gets the chosen path
## ("" = 기본). [param current] is marked.
static func open(page: Control, pkg_theme: Dictionary, folder: String, current: String,
		on_pick: Callable) -> GuiIconPicker:
	var old := page.get_node_or_null("GuiIconPicker")
	if old != null:
		old.name = "GuiIconPickerOld"
		old.queue_free()
	var w := GuiIconPicker.new()
	w.name = "GuiIconPicker"
	w._theme = pkg_theme
	w._build(page.size, folder, current)
	w.picked.connect(on_pick)
	page.add_child(w)
	return w


## The picture files of [param folder], by name.
static func files(folder: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(GuiAssets.resolve(folder)):
		if f.get_extension().to_lower() in IMAGE_EXT:
			out.append(f)
	out.sort()
	return out


func _color(path: String) -> Color:
	return GuiTheme.to_color(GuiTheme.value(_theme, path))


func _build(area: Vector2, folder: String, current: String) -> void:
	size = area
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.size = area
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var unit := clampf(area.y / 40.0, 12.0, 40.0)
	var box := PanelContainer.new()
	var look := StyleBoxFlat.new()
	look.bg_color = _color("surface").darkened(0.25)
	look.border_color = _color("primary")
	look.set_border_width_all(2)
	look.set_corner_radius_all(int(unit * 0.5))
	look.set_content_margin_all(unit * 1.0)
	box.add_theme_stylebox_override("panel", look)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(unit * 0.8))
	box.add_child(column)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", int(unit * 0.5))
	grid.add_theme_constant_override("v_separation", int(unit * 0.5))
	column.add_child(grid)
	var names := files(folder)
	for f in names:
		var path := folder.path_join(f)
		grid.add_child(_tile(path, path == current, unit))
	if names.is_empty():
		var none := Label.new()
		none.text = "그림 파일이 없습니다: %s" % folder
		none.add_theme_font_override("font", GuiFonts.of("normal"))
		none.add_theme_font_size_override("font_size", int(unit))
		none.add_theme_color_override("font_color", _color("text"))
		column.add_child(none)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(unit))
	row.add_child(_button("기본", unit, func() -> void: _choose("")))
	row.add_child(_button("취소", unit, queue_free))
	column.add_child(row)

	add_child(box)
	box.reset_size()
	box.position = ((area - box.get_combined_minimum_size()) / 2.0).floor()


func _tile(path: String, is_current: bool, unit: float) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(unit * 4.6, unit * 3.2)
	b.focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed", "focus"]:
		var face := StyleBoxFlat.new()
		face.bg_color = _color("surface")
		if state == "hover":
			face.bg_color = face.bg_color.lightened(0.2)
		face.set_corner_radius_all(int(unit * 0.3))
		if is_current:
			face.border_color = _color("primary")
			face.set_border_width_all(2)
		b.add_theme_stylebox_override(state, face)
	var tex := GuiAssets.texture(path)
	if tex != null:
		b.icon = tex
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", int(unit * 3.6))
	b.pressed.connect(_choose.bind(path))
	return b


func _button(text: String, unit: float, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(unit * 6.0, unit * 2.4)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", GuiFonts.of("bold"))
	b.add_theme_font_size_override("font_size", int(unit))
	b.add_theme_color_override("font_color", _color("text"))
	for state in ["normal", "hover", "pressed", "focus"]:
		var face := StyleBoxFlat.new()
		face.bg_color = _color("surface")
		if state == "hover":
			face.bg_color = face.bg_color.lightened(0.15)
		face.set_corner_radius_all(int(unit * 0.3))
		b.add_theme_stylebox_override(state, face)
	b.pressed.connect(on_press)
	return b


func _choose(path: String) -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	picked.emit(path)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		queue_free()
