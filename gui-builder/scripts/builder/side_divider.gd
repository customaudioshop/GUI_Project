extends Control
## The bar between the canvas and the inspector: drag it to make the
## inspector wider or narrower. The width is the user's alone: what the
## inspector shows never changes it, nor does resizing the window, and it
## is remembered for the next start (user://builder_ui.cfg).

const SETTINGS := "user://builder_ui.cfg"
const MIN_WIDTH := 320.0
const DEFAULT_WIDTH := 464.0

## The panel whose width the bar sets (it sits to the bar's right).
var panel: Control
var _dragging := false
var _grab_x := 0.0
var _grab_width := 0.0


func _init() -> void:
	custom_minimum_size.x = 8
	mouse_default_cursor_shape = Control.CURSOR_HSIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Drag to resize the inspector"


func _ready() -> void:
	var cfg := ConfigFile.new()
	var width := DEFAULT_WIDTH
	if cfg.load(SETTINGS) == OK:
		width = float(cfg.get_value("layout", "inspector_width", DEFAULT_WIDTH))
	set_width(width)
	get_viewport().size_changed.connect(func() -> void: set_width(panel.custom_minimum_size.x))


## Sets the panel's width, kept so the canvas keeps at least a third of
## the window.
func set_width(width: float) -> void:
	if panel == null:
		return
	var most := maxf(MIN_WIDTH, get_viewport_rect().size.x * 0.5)
	panel.custom_minimum_size.x = clampf(width, MIN_WIDTH, most)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		_grab_x = event.global_position.x
		_grab_width = panel.custom_minimum_size.x
		queue_redraw()
		if not event.pressed:
			_remember()
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		# Dragging left widens the panel on the right.
		set_width(_grab_width + _grab_x - event.global_position.x)
		accept_event()


func _remember() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("layout", "inspector_width", panel.custom_minimum_size.x)
	cfg.save(SETTINGS)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_MOUSE_ENTER, NOTIFICATION_MOUSE_EXIT]:
		queue_redraw()


func _draw() -> void:
	var hot := _dragging or get_global_rect().has_point(get_global_mouse_position())
	var color := Color(1.0, 0.75, 0.2, 0.9) if hot else Color(1, 1, 1, 0.15)
	draw_rect(Rect2(size.x / 2.0 - 1.0, 0, 2, size.y), color)
