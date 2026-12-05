class_name GuiFocusRelease
extends Node
## A mouse click outside the focused text field (LineEdit, TextEdit, SpinBox)
## takes the focus away from it, so its caret goes and it applies its text as
## on Tab (fields commit on focus loss). A click on another field still moves
## the focus there as usual.
##
## Call install() once from the app's main scene: every window has its own
## input (the Play window, dialogs), so each window that opens later gets
## one of these too.


## Adds one to [param host]'s window and to every window opened after it.
static func install(host: Node) -> void:
	var tree := host.get_tree()
	if not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)
	# Deferred: the window may still be adding its first children.
	_add_to.call_deferred(host.get_window())


static func _on_node_added(node: Node) -> void:
	if node is Window and not node is Popup:
		_add_to.call_deferred(node)


static func _add_to(window: Window) -> void:
	if not is_instance_valid(window):
		return
	for child in window.get_children():
		if child is GuiFocusRelease:
			return
	window.add_child(GuiFocusRelease.new())


func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	var focused := get_viewport().gui_get_focus_owner()
	if not (focused is LineEdit or focused is TextEdit):
		return
	# A SpinBox's field is its inner LineEdit: its arrows count as inside.
	var area: Control = focused
	if focused.get_parent() is SpinBox:
		area = focused.get_parent()
	# The click in the field's own coordinates (canvas layers, scale).
	var at := area.get_global_transform_with_canvas().affine_inverse() * click.position
	if not Rect2(Vector2.ZERO, area.size).has_point(at):
		focused.release_focus()
