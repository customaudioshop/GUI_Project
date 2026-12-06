extends Window
## Play mode: the layout being edited, running as the Player runs it, without
## saving first.
##
## It draws with the same GuiPageView as the Player, interactive, on a copy
## of the package, so nothing done here changes the edit or its undo history.
## Values carry over between pages, as in the Player. Every widget event is
## listed at the bottom so the user can see what would be sent.
##
## Scripts run as in the Player. What they would
## send to a device is listed instead, since no device is connected here.
##
## Speaker setup (zone outputs) is the exception: it is work, not a try-out.
## When the window closes, [signal zones_finished] hands the zone data back
## so the Builder can keep it in the project.

## The zone data ("zones") as Play leaves it, sent once when the window closes.
signal zones_finished(zones: Dictionary)

const LOG_LIMIT := 200

var _pkg: Dictionary
var _layout: Dictionary
var _values := {}           ## widget id (or "id.part") -> last value
var _scroll := {}           ## scroll area id -> columns scrolled
var _setup_state := {}       ## speaker setup mode and pick, kept across pages
var _page_select := OptionButton.new()
var _stage := Control.new() ## Holds the page, scaled to fit.
var _page_view: GuiPageView
var _page: Dictionary       ## The page on show.
var _log := ItemList.new()
var _scripting := GuiScripting.new()
var _column := VBoxContainer.new()


func _init() -> void:
	title = "Play"
	# A window of its own, not drawn inside the Builder's, so it can be moved
	# anywhere, even to another screen. Godot refuses the change on a window
	# that is showing, and a new Window starts out showing, so hide it first;
	# popup_centered() shows it.
	visible = false
	force_native = true
	close_requested.connect(queue_free)
	min_size = Vector2i(640, 480)

	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.09, 0.1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_column)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	var l := Label.new()
	l.text = "  Page"
	bar.add_child(l)
	_page_select.focus_mode = Control.FOCUS_NONE
	_page_select.item_selected.connect(func(i: int) -> void: _show_page(i))
	bar.add_child(_page_select)
	var hint := Label.new()
	hint.text = "   Touch the controls to try them. Nothing here changes the layout.   Esc closes."
	hint.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65))
	hint.clip_text = true
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(hint)
	_column.add_child(bar)

	_stage.clip_contents = true
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.resized.connect(_fit)
	_column.add_child(_stage)

	var log_heading := Label.new()
	log_heading.text = "  Events"
	_column.add_child(log_heading)
	_log.custom_minimum_size.y = 140
	_log.focus_mode = Control.FOCUS_NONE
	_column.add_child(_log)


## Starts playing [param layout_index] of a copy of [param pkg] on page
## [param page_index].
func play(pkg: Dictionary, layout_index: int, page_index: int) -> void:
	_pkg = GuiPackage.deep_copy(pkg)
	if _scripting.setup(_pkg):
		_scripting.command_requested.connect(func(command: String, args: Array) -> void:
			_say("SEND  %s %s" % [command, " ".join(args.map(func(a: Variant) -> String: return GuiScript.text_of(a))).strip_edges()]))
		_scripting.page_requested.connect(_go_to_page)
		_scripting.quit_requested.connect(_on_quit_requested)
		_scripting.logged.connect(func(message: String) -> void: _say("log  " + message))
		_scripting.failed.connect(func(widget_id: String, event: String, message: String, line: int) -> void:
			_say("SCRIPT ERROR  %s %s, line %d: %s" % [widget_id, event, line, message]))
		for problem: Dictionary in _scripting.problems(_pkg):
			_say("SCRIPT ERROR  %s %s: %s (not run)" % [problem["widget"], problem["event"], problem["problem"]["message"]])
	_layout = _pkg["layouts"][layout_index]
	GuiNetwork.restart()
	GuiLogin.log_out()  # Play starts the app: log in again
	var s := GuiPackage.screen_size(_layout)
	title = "Play - %s - %s (%d x %d)" % [GuiPackage.project_label(_pkg), _layout["name"], s.x, s.y]
	_size_to(s)
	_page_select.clear()
	for page: Dictionary in _layout["pages"]:
		_page_select.add_item(page["name"])
	_page_select.selected = page_index
	_show_page(page_index)


## Sizes the window so the page shows at the layout's own resolution, 1:1,
## with the page bar and event list around it. A layout bigger than the screen
## is shrunk to fit (the page is then scaled down, as in _fit).
func _size_to(screen_size: Vector2i) -> void:
	var chrome := Vector2i(0, ceili(_column.get_combined_minimum_size().y))
	var usable := DisplayServer.screen_get_usable_rect(get_tree().root.current_screen)
	# Leave room for the title bar.
	var room := usable.size - Vector2i(0, 40)
	var want := screen_size + chrome
	size = want.min(room).max(min_size)
	# The bars' real height is only known once laid out: correct by the difference.
	await get_tree().process_frame
	var short := screen_size.y - roundi(_stage.size.y)
	if short != 0:
		size.y = mini(size.y + short, room.y)


func _show_page(index: int) -> void:
	# While a login is needed, the layout's login page stands in for any page.
	var pages: Array = _layout["pages"]
	var wanted := str(pages[index]["id"])
	var shown := GuiLogin.page_to_show(_pkg, _layout, wanted)
	if shown != wanted:
		for i in pages.size():
			if pages[i]["id"] == shown:
				index = i
		_page_select.selected = index
	if _page_view:
		_page_view.queue_free()
	_page_view = GuiPageView.new()
	_page_view.scroll_state = _scroll
	_page_view.setup_state = _setup_state
	_page_view.widget_event.connect(_on_widget_event)
	_page_view.page_requested.connect(_go_to_page)
	_page_view.quit_requested.connect(_on_quit_requested)
	_stage.add_child(_page_view)
	_page = _layout["pages"][index]
	_page_view.build(_pkg, _layout, _page, true)
	_page_view.restore_values(_values)
	GuiLogin.guard(_page_view, _pkg, _on_quit_requested)
	_fit()


## The page at its base size, scaled to fit the stage and centred, as the
## Player's "keep" fit does.
func _fit() -> void:
	if _page_view == null:
		return
	var base := Vector2(GuiPackage.screen_size(_layout))
	var zoom := maxf(0.05, minf(_stage.size.x / base.x, _stage.size.y / base.y))
	_page_view.scale = Vector2(zoom, zoom)
	_page_view.position = ((_stage.size - base * zoom) / 2.0).floor()


## A button's "go to page". Deferred: the button belongs to the page being replaced.
func _go_to_page(page_id: String) -> void:
	_scripting.stop_all()
	var pages: Array = _layout["pages"]
	for i in pages.size():
		if pages[i]["id"] == page_id:
			_log.add_item("-> page %s" % pages[i]["name"])
			_page_select.selected = i
			_show_page.call_deferred(i)
			return
	_log.add_item("-> page '%s' does not exist" % page_id)


## In the Player this quits the app; here it only closes Play.
func _on_quit_requested() -> void:
	close_requested.emit()


func _on_widget_event(widget_id: String, event: String, value: float) -> void:
	_values[widget_id] = value
	_scripting.run_event(_page, widget_id, event, value)
	# Show the group params the script will see, e.g. "ch=1".
	var params := GuiPackage.params_for(_page, widget_id.get_slice(".", 0))
	var tags := PackedStringArray()
	for key: String in params:
		tags.append("%s=%s" % [key, GuiPackage.param_text(params[key])])
	var suffix := "   [%s]" % ", ".join(tags) if not tags.is_empty() else ""
	_say("%s   %s   %s%s" % [widget_id, event, snappedf(value, 0.001), suffix])


func _say(text: String) -> void:
	_log.add_item(text)
	if _log.item_count > LOG_LIMIT:
		_log.remove_item(0)
	_log.ensure_current_is_visible()
	_log.select(_log.item_count - 1)


func _exit_tree() -> void:
	GuiNetwork.close()  # closing Play (or quitting the Builder) hangs up
	_scripting.stop_all()
	if not _pkg.is_empty():
		zones_finished.emit(_pkg.get("zones", {}).duplicate(true))


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE, KEY_F5]:
		close_requested.emit()
		get_viewport().set_input_as_handled()
