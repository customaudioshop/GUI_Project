extends Tree
## The page's widgets as a tree: groups open to show what they hold.
## Picking a row selects that widget on the canvas, at any depth.
##
## Rows are in the package's order, so a new widget appears at the bottom.
## Rows can be dragged: between two rows to reorder, onto a panel or group to
## put the widget inside it. Widgets that can never show on the screen are red.
## Delete removes the selected row's widget, also one
## the canvas cannot show (beyond the screen's edge).
## A repeat area shows only its template; its copies follow the template.

const OFF_SCREEN_COLOR := Color(1.0, 0.38, 0.38)

signal picked(widget_id: String)
## Delete or Backspace was pressed on the selected row.
signal delete_requested(widget_id: String)
## A row was dropped: put [param widget_id] at [param index] in the list of
## [param parent_id] ("" is the page).
signal move_requested(widget_id: String, parent_id: String, index: int)

var _page: Dictionary

var _items := {}          ## widget id -> TreeItem
var _off_screen := {}     ## GuiGrid.unreachable result for the page.
var _syncing := false     ## True while the selection is set from the canvas.


func _init() -> void:
	hide_root = true
	select_mode = Tree.SELECT_ROW
	item_selected.connect(func() -> void:
		if not _syncing:
			picked.emit(get_selected().get_metadata(0)))


## [param off_screen]: the ids that cannot show (GuiGrid.unreachable).
func show_page(page: Dictionary, off_screen := {}) -> void:
	_page = page
	_off_screen = off_screen
	clear()
	_items.clear()
	var root := create_item()
	_add(root, page.get("widgets", []))


## Adds rows for [param widgets]; returns how many in them (at any depth)
## cannot show.
func _add(parent: TreeItem, widgets: Array) -> int:
	var count := 0
	for w: Dictionary in widgets:
		var item := create_item(parent)
		if w["type"] == "repeat":
			item.set_text(0, "%s   (repeat x%d)" % [w["id"], w["children"].size()])
		else:
			item.set_text(0, "%s   (%s)" % [w["id"], w["type"]])
		item.set_metadata(0, w["id"])
		_items[w["id"]] = item
		var inside := _add(item, GuiPackage.editable_children(w)) if w.has("children") else 0
		if _off_screen.has(w["id"]):
			_mark(item, "%s   — off screen" % item.get_text(0),
					"Players cannot see or use this: it is outside the screen.\nMove it onto the screen or into a scroll area, or press Delete.")
			count += 1
		elif inside > 0:
			# Marked too, so a closed row does not hide the problem.
			_mark(item, "%s   — %d off screen inside" % [item.get_text(0), inside],
					"Some widgets in here are outside the screen.")
		count += inside
	return count


func _mark(item: TreeItem, text: String, tip: String) -> void:
	item.set_text(0, text)
	item.set_custom_color(0, OFF_SCREEN_COLOR)
	item.set_tooltip_text(0, tip)


func show_selection(widget_id: String) -> void:
	_syncing = true
	deselect_all()
	var item: TreeItem = _items.get(widget_id)
	if item:
		item.select(0)
		scroll_to_item(item)
	_syncing = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_DELETE, KEY_BACKSPACE]:
		if get_selected():
			delete_requested.emit(get_selected().get_metadata(0))
		accept_event()


## --- drag to reorder --------------------------------------------------------------

func _get_drag_data(at_position: Vector2) -> Variant:
	var item := get_item_at_position(at_position)
	if item == null:
		return null
	var preview := Label.new()
	preview.text = str(item.get_metadata(0))
	set_drag_preview(preview)
	return {"kind": "hierarchy", "id": item.get_metadata(0)}


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and data.get("kind") == "hierarchy"):
		return false
	drop_mode_flags = Tree.DROP_MODE_INBETWEEN | Tree.DROP_MODE_ON_ITEM
	return true


func _drop_data(at: Vector2, data: Variant) -> void:
	# Read where on the row it landed before drop mode is switched off.
	var section := get_drop_section_at_position(at)
	drop_mode_flags = Tree.DROP_MODE_DISABLED
	var item := get_item_at_position(at)
	if item == null:
		# Below the last row: the end of the page's list.
		move_requested.emit(data["id"], "", _page["widgets"].size())
		return
	var target_id: String = item.get_metadata(0)
	if target_id == data["id"]:
		return
	var at_target := GuiPackage.locate(_page, target_id)
	var target: Dictionary = at_target["widget"]
	var is_container := target.has("children")
	# Onto a container: inside it, at the end. Just below an open one (above
	# its first child): inside it, first.
	if is_container and section == 0:
		move_requested.emit(data["id"], target_id, target["children"].size())
		return
	if is_container and section == 1 and not item.collapsed:
		move_requested.emit(data["id"], target_id, 0)
		return
	var parent_id: String = at_target["parent"].get("id", "")
	var index: int = (at_target["list"] as Array).find(target)
	move_requested.emit(data["id"], parent_id, index if section <= 0 else index + 1)
