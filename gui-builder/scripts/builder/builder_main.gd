extends Control
## The Builder screen: toolbar, widget palette, canvas and inspector, plus the
## package file and its undo history.
##
## A package can hold several layouts (tablet, phone, foldable …). The canvas
## edits one of them; the toolbar switches between them.
##
## Undo keeps a snapshot of the whole package after every edit. Packages are
## small (a few hundred widgets at most), so this is simpler than recording
## each kind of change and cannot miss one.

const HISTORY_LIMIT := 200
## A project is a .guiproj file (JSON). Files of the older name
## (.guipkg.json) still open; saving one writes it as .guiproj.
const PROJECT_EXT := ".guiproj"
const FILE_FILTER := "*.guiproj, *.guipkg.json ; GUI project"

var pkg: Dictionary
var file_path := ""

var _history: Array[String] = []
var _history_at := -1

@onready var _sub_bar: Control = $"Top Menu/SubBar"
@onready var _work_area: Control = $Work_Area

var _canvas := preload("res://scripts/builder/canvas.gd").new()
var _inspector := preload("res://scripts/builder/inspector.gd").new()
var _resolution := preload("res://scripts/builder/resolution_dialog.gd").new()
var _hierarchy := preload("res://scripts/builder/hierarchy.gd").new()
enum Ask { NEW, CHANGE, ADD_LAYOUT }
var _asking := Ask.NEW
var _layout_index := 0
var _layout_select := OptionButton.new()
var _page_select := OptionButton.new()
var _status := Label.new()
var _open_dialog := FileDialog.new()
var _save_dialog := FileDialog.new()
## Widgets copied with Ctrl+C (deep copies), for Paste on any page.
var _clipboard: Array = []
var _assets_box := VBoxContainer.new()  ## The Assets rows in the palette.
var _record_pending := false


func _ready() -> void:
	# A click outside the focused text field ends its editing.
	GuiFocusRelease.install(self)
	_grey_unchecked_boxes()
	_build_toolbar()
	_build_work_area()
	_build_dialogs()
	# FHD is the default target; the dialog below offers the others.
	_set_package(GuiPackage.create(1920, 1080, "landscape", "PC FHD"), "")
	# The first thing to decide for a new layout is the target screen.
	_ask_new.call_deferred()


## Godot's empty check box is a faint outline on the dark background, so an
## unchecked option (a scroll area's Bank buttons) is easy to miss. Every
## CheckBox in the Builder shows a solid grey box instead.
func _grey_unchecked_boxes() -> void:
	var t := ThemeDB.get_project_theme()
	if t == null:
		return
	var checked := ThemeDB.get_default_theme().get_icon("checked", "CheckBox")
	var side := maxi(12, int(checked.get_size().y)) if checked else 16
	var img := Image.create(side, side, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var border := Color(0.62, 0.62, 0.66)
	var inside := Color(0.33, 0.33, 0.36)
	var edge := maxi(1, floori(side / 8.0))
	for y in side:
		for x in side:
			# Corners left out, so it reads as a box with rounded corners.
			var corner := (x == 0 or x == side - 1) and (y == 0 or y == side - 1)
			if corner:
				continue
			var on_edge := x < edge or y < edge or x >= side - edge or y >= side - edge
			img.set_pixel(x, y, border if on_edge else inside)
	var box := ImageTexture.create_from_image(img)
	t.set_icon("unchecked", "CheckBox", box)
	t.set_icon("unchecked_disabled", "CheckBox", box)


## --- layout of the screen -------------------------------------------------------

func _build_toolbar() -> void:
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.offset_left = 24
	bar.add_theme_constant_override("separation", 8)
	_sub_bar.add_child(bar)

	for item in [["New", _ask_new], ["Open", _show_open],
			["Save", _save], ["Save As", _show_save], [],
			["Undo", _undo], ["Redo", _redo], [],
			["Group", _group, "Select several widgets (drag a box over them or Shift+click), then Group (Ctrl+G)"],
			["Ungroup", _ungroup, "Break the selected group back into its widgets (Ctrl+Shift+G)"],
			["Scroll area", _wrap_in_scroll, "Put the selection into a scroll area with arrows and bank buttons, e.g. 32 channels behind 16"],
			["Repeat", _repeat, "Show the selected block many times, numbered: e.g. one device block as 64 devices ($dev). Only the first copy is edited; the rest follow it"],
			["Duplicate", _duplicate, "Copy the selection into the nearest free cells; a group's names and numbers go up by one (Ctrl+D)"],
			["Copy", _copy, "Copy the selection, to paste on this or another page (Ctrl+C)"],
			["Paste", _paste.bind(false), "Paste with new ids: separate buttons with their own scripts (Ctrl+V)"],
			["Paste linked", _paste.bind(true), "Paste on another page with the same ids: one control on several pages, sharing value, scripts and look; only position and size stay apart (Ctrl+Shift+V)"],
			["Save as asset", _ask_save_asset, "Keep the selection (e.g. the device zone area) in this package's Assets, to put on any page later"], [],
			["Resolution", _ask_resolution],
			["Project", _ask_project, "The project's name and version: shown on the title bar and the login window"], [],
			["Play", _play, "Try this layout as the Player runs it, without saving (F5)"], []]:
		if item.is_empty():
			bar.add_child(VSeparator.new())
			continue
		var b := Button.new()
		b.text = item[0]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(item[1])
		if item.size() > 2:
			b.tooltip_text = item[2]
		bar.add_child(b)

	var ll := Label.new()
	ll.text = "Layout"
	bar.add_child(ll)
	_layout_select.focus_mode = Control.FOCUS_NONE
	_layout_select.item_selected.connect(func(i: int) -> void:
		_layout_index = i
		_canvas.select_many([])
		_refresh_all(_canvas.page_index))
	bar.add_child(_layout_select)
	var add_layout := Button.new()
	add_layout.text = "+ Layout"
	add_layout.tooltip_text = "Copy this layout for another screen (phone, foldable …)"
	add_layout.focus_mode = Control.FOCUS_NONE
	add_layout.pressed.connect(_ask_add_layout)
	bar.add_child(add_layout)
	var rename_layout := Button.new()
	rename_layout.text = "Rename"
	rename_layout.tooltip_text = "Rename this layout"
	rename_layout.focus_mode = Control.FOCUS_NONE
	rename_layout.pressed.connect(_ask_rename_layout)
	bar.add_child(rename_layout)
	bar.add_child(VSeparator.new())

	var l := Label.new()
	l.text = "Page"
	bar.add_child(l)
	_page_select.focus_mode = Control.FOCUS_NONE
	_page_select.item_selected.connect(func(i: int) -> void:
		_canvas.show_page(pkg, _layout(), i)
		_show_hierarchy())
	bar.add_child(_page_select)
	var add_page := Button.new()
	add_page.text = "+ Page"
	add_page.focus_mode = Control.FOCUS_NONE
	add_page.pressed.connect(_add_page)
	bar.add_child(add_page)
	var remove_page := Button.new()
	remove_page.text = "- Page"
	remove_page.focus_mode = Control.FOCUS_NONE
	remove_page.pressed.connect(_ask_remove_page)
	bar.add_child(remove_page)
	var rename_page := Button.new()
	rename_page.text = "Rename"
	rename_page.tooltip_text = "Rename this page"
	rename_page.focus_mode = Control.FOCUS_NONE
	rename_page.pressed.connect(_ask_rename_page)
	bar.add_child(rename_page)
	for step in [-1, 1]:
		var move := Button.new()
		move.text = "<" if step < 0 else ">"
		move.tooltip_text = "Move this page %s" % ("earlier" if step < 0 else "later")
		move.focus_mode = Control.FOCUS_NONE
		move.pressed.connect(_move_page.bind(step))
		bar.add_child(move)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	_status.add_theme_color_override("font_color", Color(0.75, 0.78, 0.82))
	bar.add_child(_status)
	var right_pad := Control.new()
	right_pad.custom_minimum_size.x = 16
	bar.add_child(right_pad)


func _build_work_area() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 0)
	_work_area.add_child(row)

	var palette := VBoxContainer.new()
	palette.custom_minimum_size.x = 320
	palette.add_theme_constant_override("separation", 6)
	# The palette lists GuiWidgetTypes by category.
	for category: Array in GuiWidgetTypes.CATEGORIES:
		var types := GuiWidgetTypes.in_category(category[0])
		if types.is_empty():
			continue
		var heading := Label.new()
		heading.text = "  " + category[1]
		palette.add_child(heading)
		var flow := HFlowContainer.new()
		for type in types:
			for item: Dictionary in GuiWidgetTypes.palette_items(type):
				flow.add_child(_palette_item(type, item))
		palette.add_child(flow)
	var assets_heading := Label.new()
	assets_heading.text = "  Assets"
	palette.add_child(assets_heading)
	palette.add_child(_assets_box)
	var tree_heading := Label.new()
	tree_heading.text = "  Hierarchy"
	palette.add_child(tree_heading)
	_hierarchy.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hierarchy.picked.connect(func(id: String) -> void:
		_canvas.select(id)
		_canvas.reveal(id))
	_hierarchy.move_requested.connect(_move_widget)
	_hierarchy.delete_requested.connect(_delete_from_hierarchy)
	palette.add_child(_hierarchy)
	row.add_child(_padded(palette))

	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.edited.connect(_record)
	_canvas.selection_changed.connect(_on_selection)
	row.add_child(_canvas)

	var scroll := ScrollContainer.new()
	# Its width is set by dragging the divider, never by what it shows:
	# with SHOW_NEVER a wide field does not widen it (and shrink the canvas).
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector.add_theme_constant_override("separation", 6)
	_inspector.edited.connect(func(id: String) -> void:
		# A linked copy on other pages takes the same edit.
		var edited: Dictionary = GuiPackage.locate(_canvas.page(), id).get("widget", {})
		if not edited.is_empty():
			GuiPackage.sync_linked(_layout(), _canvas.page(), edited)
		_canvas.refresh_widget(id)
		_record_soon())
	_inspector.id_changed.connect(func(id: String) -> void:
		_canvas.show_page(pkg, _layout(), _canvas.page_index)
		_canvas.select(id)
		_record())
	_inspector.layout_edited.connect(func() -> void:
		_canvas.show_page(pkg, _layout(), _canvas.page_index)
		_record())
	scroll.add_child(_inspector)
	var right := _padded(scroll)
	var divider := preload("res://scripts/builder/side_divider.gd").new()
	divider.panel = right
	row.add_child(divider)
	row.add_child(right)


func _padded(content: Control) -> Control:
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 12)
	m.add_child(content)
	return m


## A palette button that starts a drag carrying the widget type, size and
## any preset fields (see GuiWidgetTypes.palette_items).
func _palette_item(type: String, item: Dictionary) -> Button:
	var b := Button.new()
	b.text = item["name"]
	b.custom_minimum_size = Vector2(140, 48)
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "Drag onto the screen"
	b.set_drag_forwarding(func(_at: Vector2) -> Variant:
		var preview := Label.new()
		preview.text = "+ " + item["name"]
		b.set_drag_preview(preview)
		return {"kind": "new_widget", "type": type, "size": item["size"],
			"set": item["set"], "id": item["id"]},
		Callable(), Callable())
	return b


func _build_dialogs() -> void:
	_resolution.chosen.connect(_on_resolution_chosen)
	add_child(_resolution)

	for d: FileDialog in [_open_dialog, _save_dialog]:
		d.access = FileDialog.ACCESS_FILESYSTEM
		d.use_native_dialog = true
		d.filters = PackedStringArray([FILE_FILTER])
		add_child(d)
	_open_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_open_dialog.file_selected.connect(_open)
	_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_save_dialog.file_selected.connect(_save_to)


## --- package and history ---------------------------------------------------------

func _set_package(new_pkg: Dictionary, path: String) -> void:
	pkg = new_pkg
	file_path = path
	GuiAssets.base_dir = path.get_base_dir()
	_history.clear()
	_history_at = -1
	_layout_index = 0
	_record()
	_canvas.select_many([])
	_refresh_all(0)


func _layout() -> Dictionary:
	return pkg["layouts"][_layout_index]


func _refresh_all(page_index: int) -> void:
	_layout_index = clampi(_layout_index, 0, pkg["layouts"].size() - 1)
	_layout_select.clear()
	for layout: Dictionary in pkg["layouts"]:
		var s := GuiPackage.screen_size(layout)
		_layout_select.add_item("%s  (%d x %d)" % [layout["name"], s.x, s.y])
	_layout_select.selected = _layout_index
	var pages: Array = _layout()["pages"]
	_page_select.clear()
	for page: Dictionary in pages:
		_page_select.add_item(page["name"])
	page_index = clampi(page_index, 0, pages.size() - 1)
	_page_select.selected = page_index
	_canvas.show_page(pkg, _layout(), page_index)
	_show_hierarchy()
	_show_assets()
	_on_selection(_canvas.selected_id)
	_update_status()
	_update_title()


## The title bar shows the project's name and version ("meta").
func _update_title() -> void:
	var app := get_node_or_null("/root/App")
	if app != null and app.has_method("set_project"):
		app.set_project(GuiPackage.project_label(pkg))


## Asks for the project's name and version (meta.name, meta.version).
func _ask_project() -> void:
	var meta: Dictionary = pkg.get_or_add("meta", {})
	var dialog := ConfirmationDialog.new()
	dialog.title = "Project"
	dialog.ok_button_text = "Apply"
	var grid := GridContainer.new()
	grid.columns = 2
	var edits := {}
	for key: String in ["name", "version"]:
		var l := Label.new()
		l.text = "Name" if key == "name" else "Version"
		grid.add_child(l)
		var edit := LineEdit.new()
		edit.text = str(meta.get(key, ""))
		edit.placeholder_text = "e.g. 1.0.0" if key == "version" else ""
		edit.custom_minimum_size.x = 280
		dialog.register_text_enter(edit)
		grid.add_child(edit)
		edits[key] = edit
	dialog.add_child(grid)
	dialog.confirmed.connect(func() -> void:
		var changed := false
		for key: String in edits:
			var text: String = edits[key].text.strip_edges()
			if text != str(meta.get(key, "")):
				meta[key] = text
				changed = true
		if changed:
			_record()
			_update_title())
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()
	edits["name"].grab_focus()


## --- assets --------------------------------------------------------------------

## Blocks every project gets (library/builtin_assets.json): {"assets", "outputs"}.
const BUILTIN_ASSETS := "res://library/builtin_assets.json"
var _builtin := {}


func _builtin_assets() -> Array:
	if _builtin.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUILTIN_ASSETS))
		_builtin = parsed if parsed is Dictionary else {"assets": []}
	return _builtin.get("assets", [])


## One row per asset in the palette: its name puts it on this page, x removes
## it. The built-in ones come first and cannot be removed.
func _show_assets() -> void:
	for child in _assets_box.get_children():
		child.queue_free()
	var builtin := _builtin_assets()
	for i in builtin.size():
		var put := Button.new()
		put.text = "+ " + str(builtin[i].get("name", "asset"))
		put.alignment = HORIZONTAL_ALIGNMENT_LEFT
		put.focus_mode = Control.FOCUS_NONE
		put.tooltip_text = "Built-in: put on this page, in the first free cells (new ids: a control of its own)"
		put.pressed.connect(_insert_builtin.bind(i))
		_assets_box.add_child(put)
	var assets: Array = pkg.get("assets", [])
	if assets.is_empty():
		var hint := Label.new()
		hint.text = "  Select a block, then Save as asset."
		hint.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65))
		_assets_box.add_child(hint)
		return
	for i in assets.size():
		var line := HBoxContainer.new()
		var put := Button.new()
		put.text = "+ " + str(assets[i].get("name", "asset"))
		put.alignment = HORIZONTAL_ALIGNMENT_LEFT
		put.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		put.focus_mode = Control.FOCUS_NONE
		put.tooltip_text = "Put on this page, in the first free cells (new ids: a control of its own)"
		put.pressed.connect(_insert_asset.bind(i))
		line.add_child(put)
		var remove := Button.new()
		remove.text = "x"
		remove.focus_mode = Control.FOCUS_NONE
		remove.tooltip_text = "Remove this asset (what is already on pages stays). Undo brings it back"
		remove.pressed.connect(func() -> void:
			(pkg["assets"] as Array).remove_at(i)
			_show_assets()
			_record())
		line.add_child(remove)
		_assets_box.add_child(line)


func _ask_save_asset() -> void:
	var ids: Array = _canvas.selected_ids
	if ids.is_empty():
		OS.alert("Select the block to keep first (e.g. the zone area).", "Save as asset")
		return
	_ask_name("Save as asset", ids[0], func(asset_name: String) -> void:
		if GuiPackage.save_asset(pkg, _canvas.page(), ids, asset_name) < 0:
			return
		_show_assets()
		_record(), "Save")


func _insert_builtin(index: int) -> void:
	var asset: Dictionary = _builtin_assets()[index]
	var error: Array[String] = []
	var ids := GuiPackage.insert_widgets(pkg, _layout(), _canvas.page(),
			asset.get("widgets", []).duplicate(true), error)
	if ids.is_empty():
		if not error.is_empty():
			OS.alert(error[0], "Asset")
		return
	# Zone buttons are painted in the outputs' colours.
	if not pkg.has("outputs") and _builtin.has("outputs"):
		pkg["outputs"] = _builtin["outputs"].duplicate(true)
	_canvas.show_page(pkg, _layout(), _canvas.page_index)
	_canvas.select_many(ids)
	_canvas.reveal(ids[0])
	_record()


func _insert_asset(index: int) -> void:
	var error: Array[String] = []
	var ids := GuiPackage.insert_asset(pkg, _layout(), _canvas.page(), index, error)
	if ids.is_empty():
		if not error.is_empty():
			OS.alert(error[0], "Asset")
		return
	_canvas.show_page(pkg, _layout(), _canvas.page_index)
	_canvas.select_many(ids)
	_canvas.reveal(ids[0])
	_record()


func _show_hierarchy() -> void:
	_hierarchy.show_page(_canvas.page(),
			GuiGrid.unreachable(GuiTheme.of(pkg), _layout(), _canvas.page()))


## Records once at the end of the frame, so one field changing several
## selected widgets is one undo step.
func _record_soon() -> void:
	if not _record_pending:
		_record_pending = true
		(func() -> void:
			_record_pending = false
			_record()).call_deferred()


## Remembers the package as it is now, after an edit. Repeat areas whose
## template or settings changed get their copies made again first. The
## history keeps templates only, like a saved file.
func _record() -> void:
	if GuiPackage.refresh_repeats(pkg) and not _canvas.layout.is_empty():
		_canvas.rebuild_views()
	_history.resize(_history_at + 1)
	_history.append(JSON.stringify(GuiPackage.for_saving(pkg)))
	if _history.size() > HISTORY_LIMIT:
		_history.pop_front()
	_history_at = _history.size() - 1
	_update_status()
	if not _canvas.layout.is_empty():
		_show_hierarchy()
		_hierarchy.show_selection(_canvas.selected_id)


func _undo() -> void:
	if _history_at > 0:
		_restore(_history_at - 1)


func _redo() -> void:
	if _history_at < _history.size() - 1:
		_restore(_history_at + 1)


func _restore(index: int) -> void:
	_history_at = index
	pkg = JSON.parse_string(_history[index])
	GuiPackage.normalize(pkg)
	_refresh_all(_canvas.page_index)


func _update_status() -> void:
	var s := GuiPackage.screen_size(_layout())
	var file_name := file_path.get_file() if not file_path.is_empty() else "(unsaved)"
	_status.text = "%s   |   %d x %d %s" % [file_name, s.x, s.y, _layout()["screen"]["orientation"]]


func _on_selection(widget_id: String) -> void:
	if _canvas.layout.is_empty():
		return  # nothing shown yet
	var at := GuiPackage.locate(_canvas.page(), widget_id)
	var widget: Dictionary = at.get("widget", {})
	# Other selected widgets of the same type take the same style edits.
	var others := []
	for id: String in _canvas.selected_ids:
		var w: Dictionary = GuiPackage.locate(_canvas.page(), id).get("widget", {})
		if id != widget_id and not w.is_empty() and w["type"] == widget.get("type"):
			others.append(w)
	_inspector.show_widget(pkg, _layout(), _canvas.page(), widget,
			_canvas.is_strict(widget_id), others)
	_hierarchy.show_selection(widget_id)


## --- groups ----------------------------------------------------------------------

func _group() -> void:
	var group := GuiPackage.group_widgets(pkg, _canvas.page(), _canvas.selected_ids)
	if group.is_empty():
		return
	_after_structure_change(group["id"])


func _ungroup() -> void:
	var ids := GuiPackage.ungroup(_canvas.page(), _canvas.selected_id)
	if ids.is_empty():
		return
	_canvas.show_page(pkg, _layout(), _canvas.page_index)
	_canvas.select_many(ids)
	_record()


## Puts the selection into a repeat area: the block shown "count" times,
## numbered (see GuiPackage.make_repeat). The inspector sets how many.
func _repeat() -> void:
	var error: Array[String] = []
	var area := GuiPackage.make_repeat(pkg, _canvas.page(), _canvas.selected_ids, error)
	if area.is_empty():
		OS.alert(error[0], "Repeat")
		return
	_after_structure_change(area["id"])


func _wrap_in_scroll() -> void:
	var error: Array[String] = []
	var area := GuiPackage.wrap_in_scroll(pkg, _layout(), _canvas.page(), _canvas.selected_ids,
			error)
	if area.is_empty():
		OS.alert(error[0], "Scroll area")
		return
	_after_structure_change(area["id"])


## Copies the selected widget or group next to itself, renumbering ids and
## params (ch1 -> ch2). See GuiPackage.duplicate_widget.
func _duplicate() -> void:
	if _canvas.selected_id.is_empty():
		return
	var copy := GuiPackage.duplicate_widget(pkg, _layout(), _canvas.page(), _canvas.selected_id)
	if not copy.is_empty():
		_after_structure_change(copy["id"])


## Remembers the selected widgets (with what is inside them) for Paste.
func _copy() -> void:
	if _canvas.selected_ids.is_empty():
		return
	_clipboard = GuiPackage.copy_widgets(_canvas.page(), _canvas.selected_ids)


## Puts the copied widgets on the current page, at their old cells when free.
## [param linked]: keep their ids, so they are the same control as the
## originals (see GuiPackage.paste_widgets).
func _paste(linked: bool) -> void:
	if _clipboard.is_empty():
		return
	var error: Array[String] = []
	var ids := GuiPackage.paste_widgets(pkg, _layout(), _canvas.page(), _clipboard, linked, error)
	if ids.is_empty():
		if not error.is_empty():
			OS.alert(error[0], "Paste linked" if linked else "Paste")
		return
	_canvas.show_page(pkg, _layout(), _canvas.page_index)
	_canvas.select_many(ids)
	_canvas.reveal(ids[0])
	_record()


## Delete in the hierarchy. The row above in the same list (else the one
## below, else the container) is selected next, so pressing Delete again
## carries on: from the last channel upwards.
func _delete_from_hierarchy(widget_id: String) -> void:
	var at := GuiPackage.locate(_canvas.page(), widget_id)
	if at.is_empty():
		return
	var list: Array = at["list"]
	var index := list.find(at["widget"])
	list.remove_at(index)
	var next: String = at["parent"].get("id", "")
	if not list.is_empty():
		next = list[maxi(0, index - 1)]["id"]
	_canvas.select_many([])
	_after_structure_change(next)


## A row dragged in the hierarchy: reorder, or move into or out of a
## container (see GuiPackage.move_widget).
func _move_widget(widget_id: String, parent_id: String, index: int) -> void:
	var error: Array[String] = []
	var new_id := GuiPackage.move_widget(pkg, _layout(), _canvas.page(), widget_id, parent_id,
			index, error)
	if new_id.is_empty():
		OS.alert(error[0], "Move")
		return
	_after_structure_change(new_id)


func _after_structure_change(select_id: String) -> void:
	_canvas.show_page(pkg, _layout(), _canvas.page_index)
	_canvas.select(select_id)
	_canvas.reveal(select_id)
	_record()


## --- play ------------------------------------------------------------------------

func _play() -> void:
	var window := preload("res://scripts/builder/play_window.gd").new()
	window.zones_finished.connect(_keep_zones)
	add_child(window)
	window.play(pkg, _layout_index, _canvas.page_index)
	window.popup_centered()


## Zone data set up in Play (outputs of the zones) goes into the project and
## is saved straight away, so the work done there is not lost. One undo step.
func _keep_zones(zones: Dictionary) -> void:
	if JSON.stringify(zones) == JSON.stringify(pkg.get("zones", {})):
		return
	if zones.is_empty():
		pkg.erase("zones")
	else:
		pkg["zones"] = zones
	_record()
	if not _canvas.layout.is_empty():
		_canvas.rebuild_views()
	if not file_path.is_empty():
		_save_to(file_path)


func _add_page() -> void:
	GuiPackage.add_page(pkg)
	_record()
	_refresh_all(_layout()["pages"].size() - 1)


## Asks for a name, starting from [param current]; calls [param done] with it.
## [param ok_text] other than "Rename" also takes the name unchanged.
func _ask_name(dialog_title: String, current: String, done: Callable, ok_text := "Rename") -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = dialog_title
	dialog.ok_button_text = ok_text
	var edit := LineEdit.new()
	edit.text = current
	edit.custom_minimum_size.x = 280
	edit.select_all_on_focus = true
	dialog.add_child(edit)
	dialog.register_text_enter(edit)
	dialog.confirmed.connect(func() -> void:
		var new_name := edit.text.strip_edges()
		if not new_name.is_empty() and (new_name != current or ok_text != "Rename"):
			done.call(new_name))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()
	edit.grab_focus()


func _ask_rename_page() -> void:
	var index := _canvas.page_index
	var page: Dictionary = _layout()["pages"][index]
	_ask_name("Rename page", page["name"], func(new_name: String) -> void:
		# A page is the same page in every layout.
		for layout: Dictionary in pkg["layouts"]:
			for other: Dictionary in layout["pages"]:
				if other["id"] == page["id"]:
					other["name"] = new_name
		_record()
		_refresh_all(index))


func _ask_rename_layout() -> void:
	_ask_name("Rename layout", _layout()["name"], func(new_name: String) -> void:
		_layout()["name"] = new_name
		_record()
		_refresh_all(_canvas.page_index))


func _move_page(step: int) -> void:
	var index := _canvas.page_index
	if GuiPackage.move_page(pkg, index, step):
		_record()
		_refresh_all(index + step)


func _ask_remove_page() -> void:
	var index := _canvas.page_index
	if _layout()["pages"].size() <= 1:
		OS.alert("The last page cannot be deleted.", "Delete page")
		return
	var count := GuiPackage.page_widget_count(pkg, index)
	var dialog := ConfirmationDialog.new()
	dialog.title = "Delete page"
	var jumps := GuiPackage.jump_count(pkg, _layout()["pages"][index]["id"])
	dialog.dialog_text = "Delete page '%s'%s in all layouts?%s" % [
			_layout()["pages"][index]["name"],
			" and its %d widget(s)" % count if count > 0 else "",
			"\n%d button(s) that go to this page will do nothing." % jumps if jumps > 0 else ""]
	dialog.ok_button_text = "Delete"
	dialog.confirmed.connect(func() -> void:
		if GuiPackage.remove_page(pkg, index):
			_canvas.select_many([])
			_record()
			_refresh_all(mini(index, _layout()["pages"].size() - 1)))
	dialog.canceled.connect(dialog.queue_free)
	dialog.confirmed.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()


## --- resolution --------------------------------------------------------------------

func _ask_new() -> void:
	# TODO(file): ask to save unsaved changes first
	_ask(Ask.NEW, "New package: target screen")


func _ask_resolution() -> void:
	_ask(Ask.CHANGE, "Change this layout's screen (widgets are rescaled)")


## A new layout starts as a rescaled copy of the current one, with the same
## widget ids, so it controls the same things.
func _ask_add_layout() -> void:
	_ask(Ask.ADD_LAYOUT, "Add layout: copy '%s' for another screen" % _layout()["name"])


func _ask(kind: Ask, dialog_title: String) -> void:
	_asking = kind
	var s := GuiPackage.screen_size(_layout())
	_resolution.ask(dialog_title, s.x, s.y, _layout()["screen"]["orientation"])


func _on_resolution_chosen(width: int, height: int, orientation: String, preset: String) -> void:
	match _asking:
		Ask.NEW:
			_set_package(GuiPackage.create(width, height, orientation, preset), "")
			return
		Ask.CHANGE:
			GuiPackage.rescale(_layout(), width, height)
			_layout()["screen"]["orientation"] = orientation
		Ask.ADD_LAYOUT:
			GuiPackage.copy_layout(pkg, _layout(), preset, width, height, orientation)
			_layout_index = pkg["layouts"].size() - 1
			_canvas.select_many([])
	_record()
	_refresh_all(_canvas.page_index)


## --- files ---------------------------------------------------------------------------

func _show_open() -> void:
	_open_dialog.popup_centered_ratio(0.6)


func _show_save() -> void:
	_save_dialog.popup_centered_ratio(0.6)


func _open(path: String) -> void:
	var error: Array[String] = []
	var loaded := GuiPackage.load_file(path, error)
	if loaded.is_empty():
		OS.alert(error[0] if not error.is_empty() else "Cannot open %s" % path, "Open")
		return
	_set_package(loaded, path)


func _save() -> void:
	if file_path.is_empty():
		_show_save()
	else:
		_save_to(file_path)


func _save_to(path: String) -> void:
	if not path.ends_with(PROJECT_EXT):
		path = path.trim_suffix(".json").trim_suffix(".guipkg") + PROJECT_EXT
	if path.get_base_dir() != GuiAssets.base_dir:
		GuiAssets.move_package(pkg, path.get_base_dir())
	var err := GuiPackage.save_file(pkg, path)
	if err != OK:
		OS.alert("Cannot save %s (%s)" % [path, error_string(err)], "Save")
		return
	file_path = path
	_update_status()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_F5:
		_play()
		get_viewport().set_input_as_handled()
		return
	if not event.is_command_or_control_pressed():
		return
	match event.keycode:
		KEY_Z:
			if event.shift_pressed:
				_redo()
			else:
				_undo()
		KEY_Y:
			_redo()
		KEY_G:
			if event.shift_pressed:
				_ungroup()
			else:
				_group()
		KEY_D:
			_duplicate()
		KEY_C:
			_copy()
		KEY_V:
			_paste(event.shift_pressed)
		KEY_S:
			_save()
		KEY_O:
			_show_open()
		KEY_N:
			_ask_new()
		_:
			return
	get_viewport().set_input_as_handled()
