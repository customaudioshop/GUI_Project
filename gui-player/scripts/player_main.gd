extends Control
## Opens a package and runs its first page full screen.
##
## The package's layout whose shape is closest to the screen is shown, and the
## choice is made again whenever the window changes shape: a foldable opening
## or closing, a phone turning. Widget values and the current page carry over,
## because a widget id names the same control in every layout.
##
## The window is scaled with Godot's own stretch settings: the content size is
## the layout's base resolution and the aspect rule is its "fit" value, so
## every widget keeps the position it had in the Builder.
##
## Widget scripts run with GuiScript. Commands
## that reach a device are only printed so far: device connections and receive
## rules come next.
##
## A package can be given on the command line:  godot --path gui-player -- my.guiproj

const LAST_PATH_FILE := "user://last_package.txt"

var pkg: Dictionary
var layout: Dictionary
var page_id := ""
var _values := {}          ## widget id (or "id.part") -> last value, kept across layout switches
var _scroll := {}          ## scroll area id -> columns scrolled, kept likewise
var _setup_state := {}       ## speaker setup mode and pick, kept across pages
var _page_view: GuiPageView
var _open_dialog := FileDialog.new()
var _scripting := GuiScripting.new()


func _ready() -> void:
	# A click outside the focused text field ends its editing.
	GuiFocusRelease.install(self)
	_open_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_open_dialog.use_native_dialog = true
	_open_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_open_dialog.filters = PackedStringArray(["*.guiproj, *.guipkg.json ; GUI project"])
	_open_dialog.file_selected.connect(_open)
	add_child(_open_dialog)
	get_window().size_changed.connect(_on_window_resized)

	var args := OS.get_cmdline_user_args()
	var path := args[0] if not args.is_empty() else _last_path()
	if path.is_empty() or not _open(path):
		_show_start_screen()


func _last_path() -> String:
	return FileAccess.get_file_as_string(LAST_PATH_FILE).strip_edges()


## Shown until a package is opened.
func _show_start_screen() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	var l := Label.new()
	l.text = "GUI Player"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 32)
	box.add_child(l)
	var b := Button.new()
	b.text = "Open package"
	b.pressed.connect(func() -> void: _open_dialog.popup_centered_ratio(0.6))
	box.add_child(b)
	add_child(box)


func _exit_tree() -> void:
	GuiNetwork.close()  # quitting the Player (the X button, closing the window) hangs up


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		GuiNetwork.close()


func _open(path: String) -> bool:
	var error: Array[String] = []
	var loaded := GuiPackage.load_file(path, error)
	if loaded.is_empty():
		push_warning(error[0] if not error.is_empty() else "cannot open " + path)
		return false
	_scripting.stop_all()
	var f := FileAccess.open(LAST_PATH_FILE, FileAccess.WRITE)
	if f:
		f.store_string(path)
	for child in get_children():
		if child != _open_dialog:
			child.queue_free()
	pkg = loaded
	# The title bar names the project and its version (meta).
	var label := GuiPackage.project_label(pkg)
	get_window().title = "GUI Player" + ("  -  " + label if not label.is_empty() else "")
	_set_up_scripting()
	GuiAssets.base_dir = path.get_base_dir()
	_values.clear()
	_scroll.clear()
	_setup_state.clear()
	GuiNetwork.restart()
	GuiLogin.log_out()  # opening a package is starting the app: log in again
	_set_orientation_policy()
	_use_layout(GuiPackage.pick_layout(pkg, Vector2(get_window().size)))
	show_page(layout["pages"][0]["id"])
	return true


## The Player does not trust a package's scripts: each is checked again here, and
## one with an error is not run (the runner checks before every run too).
func _set_up_scripting() -> void:
	_scripting = GuiScripting.new()
	if not _scripting.setup(pkg):
		push_warning("GuiScript could not be set up for this package.")
		return
	_scripting.command_requested.connect(func(command: String, args: Array) -> void:
		# TODO(devices): hand to the device driver
		print("SEND  %s %s" % [command, args]))
	_scripting.page_requested.connect(func(id: String) -> void: show_page.call_deferred(id))
	_scripting.quit_requested.connect(get_tree().quit)
	_scripting.logged.connect(func(message: String) -> void: print("log  ", message))
	_scripting.failed.connect(func(widget_id: String, event: String, message: String, line: int) -> void:
		push_warning("script %s %s, line %d: %s" % [widget_id, event, line, message]))
	for problem: Dictionary in _scripting.problems(pkg):
		push_warning("script %s %s not run: %s" % [problem["widget"], problem["event"], problem["problem"]["message"]])


## With layouts for both orientations the device may turn freely and the
## layout follows; with only one, the screen is locked to it.
func _set_orientation_policy() -> void:
	var kinds := {}
	for l: Dictionary in pkg["layouts"]:
		kinds[l["screen"].get("orientation", "landscape")] = true
	var orientation := DisplayServer.SCREEN_SENSOR
	if kinds.size() == 1:
		orientation = (DisplayServer.SCREEN_PORTRAIT if kinds.has("portrait")
				else DisplayServer.SCREEN_LANDSCAPE)
	DisplayServer.screen_set_orientation(orientation)


func _on_window_resized() -> void:
	if pkg.is_empty():
		return
	var best := GuiPackage.pick_layout(pkg, Vector2(get_window().size))
	if not is_same(best, layout):
		_use_layout(best)
		show_page(page_id)


func _use_layout(new_layout: Dictionary) -> void:
	layout = new_layout
	var screen: Dictionary = layout["screen"]
	var window := get_window()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_size = GuiPackage.screen_size(layout)
	window.content_scale_aspect = (Window.CONTENT_SCALE_ASPECT_EXPAND
			if screen.get("fit", "keep") == "expand" else Window.CONTENT_SCALE_ASPECT_KEEP)
	# The letterbox bars are the window's clear colour.
	RenderingServer.set_default_clear_color(
			Color.from_string(str(screen.get("background", "#1E1E1E")), Color(0.12, 0.12, 0.12)))
	# TODO(fit): with "expand", move widgets by their anchor into the extra space
	# TODO(safe area): keep widgets clear of notches, rounded corners and the
	# foldable hinge (DisplayServer.get_display_safe_area / cutouts)


## Switches to page [param id] in the current layout. GuiScript's `page` command will
## call this.
func show_page(id: String) -> void:
	# While a login is needed, a layout's login page stands in for any page.
	id = GuiLogin.page_to_show(pkg, layout, id)
	if id != page_id:
		_scripting.stop_all()
	var pages: Array = layout["pages"]
	var page: Dictionary = pages[0]
	for p: Dictionary in pages:
		if p["id"] == id:
			page = p
	if page["id"] != id:
		push_warning("no page '%s' in layout '%s'" % [id, layout["name"]])
	page_id = page["id"]
	if _page_view:
		_page_view.queue_free()
	_page_view = GuiPageView.new()
	_page_view.scroll_state = _scroll
	_page_view.setup_state = _setup_state
	_page_view.widget_event.connect(_on_widget_event)
	_page_view.page_requested.connect(func(target: String) -> void: show_page.call_deferred(target))
	_page_view.quit_requested.connect(get_tree().quit)
	add_child(_page_view)
	_page_view.build(pkg, layout, page, true)
	_page_view.restore_values(_values)
	# With login on (the package's login switch), nobody uses the page
	# before logging in. Asked again after a layout switch until done.
	GuiLogin.guard(_page_view, pkg, get_tree().quit)


func _on_widget_event(widget_id: String, event: String, value: float) -> void:
	_values[widget_id] = value
	_scripting.run_event(_page_view.page, widget_id, event, value)
	var params := GuiPackage.params_for(_page_view.page, widget_id.get_slice(".", 0))
	print("%s.%s  value=%s  %s" % [widget_id, event, snappedf(value, 0.001), params])
