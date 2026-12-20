extends VBoxContainer
## Properties of the selected widget. Every field writes straight into the
## widget's Dictionary and then reports the edit, so undo sees each change.
##
## The properties each type shows come from GuiWidgetTypes ("props"), so a
## new widget type gets its inspector without code here.
##
## With nothing selected it shows the layout's grid and the package theme.
##
## Rough frame: common fields, the type's properties, and the raw GuiScript
## for each event. Motion settings and receive rules get proper editors later.

## A field changed [param widget_id]'s Dictionary.
signal edited(widget_id: String)
## The selected widget's id changed; the page needs rebuilding.
signal id_changed(new_id: String)
## The layout's grid or the package theme changed; the page needs rebuilding.
signal layout_edited

const FIELD_WIDTH := 220.0
const LABEL_WIDTH := 120.0  ## every label, so the fields share one left edge
const MAX_CELLS := 64

## Theme entries offered with nothing selected: [path, label].
const THEME_FIELDS := [
	["background", "Page background"],
	["surface", "Surface"],
	["primary", "Primary"],
	["text", "Text"],
	["panel.background", "Panel background"],
	["panel.titleBackground", "Panel title bar"],
	["panel.border", "Panel border"],
]

var _widget: Dictionary
## The other selected widgets of the same type: a style field edited here
## (font size, colour …) is written to them too.
var _others: Array = []
var _pkg: Dictionary
var _layout: Dictionary
var _page: Dictionary
var _strict := true
var _scripting := GuiScripting.new()
var _scripting_on := false   ## True once scripting is set up for the package.


func _init() -> void:
	child_entered_tree.connect(_keep_narrow)


## Nothing in the inspector may widen it (its width is the user's, set by
## dragging the divider): a pick list cuts its text instead of growing to
## its longest option. Row labels wrap (see _row).
func _keep_narrow(node: Node) -> void:
	if node is OptionButton:
		(node as OptionButton).fit_to_longest_item = false
		(node as OptionButton).clip_text = true
	for child in node.get_children():
		_keep_narrow(child)


## [param strict]: the widget's container keeps blocks to their types' sizes.
func show_widget(pkg: Dictionary, layout: Dictionary, page: Dictionary, widget: Dictionary,
		strict := true, others: Array = []) -> void:
	_others = others
	_pkg = pkg
	_layout = layout
	_page = page
	_widget = widget
	_strict = strict
	_scripting = GuiScripting.new()
	_scripting_on = _scripting.setup(pkg)
	for child in get_children():
		child.queue_free()
	if widget.is_empty():
		_show_layout()
		return

	var type: String = widget["type"]
	_heading("%s  (%s)" % [widget["id"], GuiWidgetTypes.info(type).get("name", type)])
	if not others.is_empty():
		_note("%d more selected: style fields below change all %d." % [others.size(), others.size() + 1])
	_text_field("ID", widget["id"], _set_id)
	var linked := GuiPackage.linked_pages(layout, page, widget["id"])
	if not linked.is_empty():
		_note("Linked: also on %s. Edits here change every copy, except column, row and size." % ", ".join(linked))
	# Blocks in a scroll area can sit far beyond the screen's columns.
	_int_field("Column", widget, "col", 0, GuiGrid.MAX_SCROLL_COLS - 1)
	_int_field("Row", widget, "row", 0, MAX_CELLS - 1)
	var sizes := GuiWidgetTypes.sizes(type)
	if strict and not sizes.is_empty():
		_size_choice(sizes)
	else:
		_int_field("Width (cells)", widget, "cw", 1, MAX_CELLS)
		_int_field("Height (cells)", widget, "ch", 1, MAX_CELLS)
	_text_field("Style class", str(widget.get("class", "")), func(t: String) -> void:
		if t.strip_edges().is_empty():
			widget.erase("class")
		else:
			widget["class"] = t.strip_edges()
		_changed())

	for prop: Dictionary in GuiWidgetTypes.info(type).get("props", []):
		_prop_field(prop)

	if type in ["button", "image"]:
		_action_section()

	if type == "repeat":
		_heading("Repeat")
		var first := int(widget.get("start", 1))
		_note("Shows its block %d times, numbered $%s = %d, %d, %d … (scripts and texts read it). Edit the first copy; the others follow. Width and height follow from the copies." % [
				widget["children"].size(), widget.get("param", "n"), first, first + 1, first + 2])
		_note("Names: each line is one copy's $%sName (copy 1 on line 1). A copy without one reads its number." % widget.get("param", "n"))
		_note("Copies go in banks of across x down blocks, banks side by side: in a scroll area one bank wide, each bank button shows the next blocks.")
	elif type == "scroll":
		_heading("Scroll area")
		_note("Columns is the whole width, screen and beyond. Playing ends at the last block.")
		var total := _spin(1, GuiGrid.MAX_SCROLL_COLS, 1)
		total.value = widget.get("grid", {}).get("cols", widget["cw"])
		total.value_changed.connect(func(v: float) -> void:
			var g: Dictionary = widget.get_or_add("grid", {})
			g["cols"] = int(v)
			_changed())
		_row("Columns", total)
		# The repeat areas inside, one number each, so they are set here
		# without going in: a repeat with "countInBanks" is counted in banks
		# of across x down (GPI slots of 16), any other in copies (onboard
		# GPIs). 0 = none; the scroll then shows only banks with blocks.
		for child: Dictionary in widget.get("children", []):
			if child.get("type") != "repeat":
				continue
			var in_banks := bool(child.get("countInBanks", false))
			var per := maxi(1, int(child.get("across", 1)) * int(child.get("down", 1))) if in_banks else 1
			var field := _spin(0, floori(GuiPackage.MAX_REPEAT / float(per)), 1)
			field.value = floori(int(child.get("count", 1)) / float(per))
			field.value_changed.connect(func(v: float) -> void:
				child["count"] = int(v) * (per if in_banks else 1)
				_changed())
			_row(("%s: banks of %d" % [child["id"], per]) if in_banks else ("%s: copies" % child["id"]), field)
	elif widget.has("children"):
		_heading("Inner grid")
		_note("Cells inside this %s. Leave as is to line up with the cells around it." % type)
		var grid: Dictionary = widget.get("grid", {})
		for key_label in [["cols", "Columns", "cw"], ["rows", "Rows", "ch"]]:
			var s := _spin(1, MAX_CELLS, 1)
			s.value = grid.get(key_label[0], widget[key_label[2]])
			s.value_changed.connect(func(v: float) -> void:
				var g: Dictionary = widget.get_or_add("grid", {})
				g[key_label[0]] = int(v)
				_changed())
			_row(key_label[1], s)

	if widget.has("params"):
		_heading("Group params")
		_note("Scripts inside this group read these as $name. Duplicate adds 1 to each number.")
		var params: Dictionary = widget["params"]
		for key: String in params:
			if params[key] is String:
				_note("$%s = %s  (from the repeat's names)" % [key, params[key]])
			else:
				_number_field("$" + key, params, key)
		_text_field("Add param", "", func(t: String) -> void:
			if GuiPackage.is_valid_id(t) and not params.has(t):
				params[t] = 1
				_changed()
				_reshow.call_deferred())

	var parts := GuiWidgetTypes.parts(type)
	if parts.is_empty():
		_value_sections(widget, "")
	else:
		# Each part (a dual encoder's outer and inner knob) has its own
		# value, scripts and receive rules.
		for part: String in parts:
			_value_sections(widget.get_or_add(part, {}), part)


## Value, Send and Receive for the widget, or for one of its parts.
func _value_sections(holder: Dictionary, part: String) -> void:
	var prefix := ""
	if not part.is_empty():
		prefix = "%s (%s): " % [part.capitalize(), holder.get("label", part)]
	if holder.has("value"):
		_heading(prefix + "Value")
		var path := "%s.value." % part if not part.is_empty() else "value."
		_number_field("Min", holder["value"], "min", path + "min")
		_number_field("Max", holder["value"], "max", path + "max")
		_number_field("Step", holder["value"], "step", path + "step")
		_number_field("Default", holder["value"], "default")

	if holder.has("on"):
		_heading(prefix + "Send (GuiScript)")
		var inherited := GuiPackage.params_for(_page, _widget["id"])
		if not inherited.is_empty():
			_note("Also available: " + ", ".join(inherited.keys().map(func(k: String) -> String: return "$" + k)))
		for event_name: String in GuiWidgetTypes.events(_widget["type"]):
			_script_field(event_name, holder["on"], part)

	if holder.has("receive"):
		_heading(prefix + "Receive")
		_receive_editor(holder, part)


## Nothing selected: the layout's grid and the package theme.
func _show_layout() -> void:
	_heading("Layout grid")
	_note("Every widget is a block of grid cells. Drag widgets from the left onto the screen.")
	var grid: Dictionary = _layout["grid"]
	var pkg_theme := GuiTheme.of(_pkg)
	var layout := _layout
	var cols := _spin(1, MAX_CELLS, 1)
	var rows := _spin(1, MAX_CELLS, 1)
	cols.value = grid.get("cols", 4)
	rows.value = grid.get("rows", 4)
	# With the link on, the other count follows so cells stay square.
	var keep_square := func(changed: String) -> void:
		if not grid.get("square", false):
			return
		if changed == "rows":
			grid["cols"] = clampi(GuiGrid.square_cols(pkg_theme, layout, grid["rows"]), 1, MAX_CELLS)
			cols.set_value_no_signal(grid["cols"])
		else:
			grid["rows"] = clampi(GuiGrid.square_rows(pkg_theme, layout, grid["cols"]), 1, MAX_CELLS)
			rows.set_value_no_signal(grid["rows"])
	cols.value_changed.connect(func(v: float) -> void:
		grid["cols"] = int(v)
		keep_square.call("cols")
		layout_edited.emit())
	rows.value_changed.connect(func(v: float) -> void:
		grid["rows"] = int(v)
		keep_square.call("rows")
		layout_edited.emit())
	var link := _link_button(grid.get("square", false))
	link.toggled.connect(func(on: bool) -> void:
		grid["square"] = on
		keep_square.call("cols")
		layout_edited.emit())
	_linked_rows([["Columns", cols], ["Rows", rows]], link)

	for f in [["gap", "Gap (px)", 0, 200, pkg_theme["gap"]], ["padding", "Padding (px)", 0, 400, pkg_theme["padding"]]]:
		var s := _spin(f[2], f[3], 1)
		s.value = grid.get(f[0], f[4])
		s.value_changed.connect(func(v: float) -> void:
			grid[f[0]] = int(v)
			keep_square.call("cols")
			layout_edited.emit())
		_row(f[1], s)

	_heading("Theme")
	_note("The look of the whole package. A widget's own style or style class wins over it.")
	var own: Dictionary = _pkg.get_or_add("theme", {})
	for f in THEME_FIELDS:
		var c := ColorPickerButton.new()
		c.color = GuiTheme.to_color(GuiTheme.value(pkg_theme, f[0]))
		c.popup_closed.connect(func() -> void:
			_set_path(own, f[0], "#" + c.color.to_html(c.color.a < 1.0))
			layout_edited.emit())
		_row(f[1], c)
	var looks := ["2D", "3D"]
	var look := OptionButton.new()
	for l: String in looks:
		look.add_item(l)
	look.selected = maxi(0, looks.find(str(GuiTheme.value(pkg_theme, "buttonLook"))))
	look.item_selected.connect(func(i: int) -> void:
		own["buttonLook"] = looks[i]
		layout_edited.emit())
	_row("Button look", look)
	# Defaults for every list table; a table's own style wins.
	for f in [["tableColGap", "Table gap, cells (px)"], ["tableRowGap", "Table gap, rows (px)"]]:
		var s := _spin(0, 100, 1)
		s.value = float(GuiTheme.value(pkg_theme, f[0]))
		s.value_changed.connect(func(v: float) -> void:
			own[f[0]] = int(v)
			layout_edited.emit())
		_row(f[1], s)


## A field for one entry of a type's "props" (GuiWidgetTypes). Keys may be
## dotted ("style.text"); a missing value shows the theme's.
##
## The field writes to the widget it was built for, not whatever is shown
## when it fires: a colour picker can close after the selection changed.
func _prop_field(prop: Dictionary) -> void:
	var widget := _widget
	var path: String = prop["key"]
	var current: Variant = _get_path(widget, path)
	if current == null:
		current = _get_path(GuiWidgetTypes.defaults(widget["type"]), path)
	var theme_path: String = prop.get("theme", "")
	if current == null and not theme_path.is_empty():
		current = GuiTheme.value(GuiTheme.of(_pkg), theme_path)
	var others := _others
	var apply := func(v: Variant) -> void:
		_set_path(widget, path, v)
		_changed_for(widget)
		_share(widget, path, v)
		for o: Dictionary in others:
			_set_path(o, path, v)
			_changed_for(o)
	match prop["kind"]:
		"text":
			if path == "style.text":
				_multiline_field(prop["label"], str(current if current != null else ""), apply)
			else:
				_text_field(prop["label"], str(current if current != null else ""), apply)
		"lines":
			# One entry per line; applied when the field is left, not per key.
			var lines: Array = current if current is Array else []
			var t := TextEdit.new()
			t.text = "\n".join(lines.map(func(x: Variant) -> String: return str(x)))
			var last := [lines]
			t.custom_minimum_size = Vector2(FIELD_WIDTH, 160)
			t.focus_exited.connect(func() -> void:
				var out: Array = Array(t.text.split("\n")).map(func(x: String) -> String: return x.strip_edges())
				while not out.is_empty() and out.back() == "":
					out.pop_back()
				# In a one-item array: a lambda cannot reassign a captured local.
				if out != last[0]:
					last[0] = out
					apply.call(out))
			var l := Label.new()
			l.text = prop["label"]
			add_child(l)
			add_child(t)
		"image":
			_image_field(prop["label"], str(current if current != null else ""), apply)
		"int":
			var s := _spin(prop.get("min", 1), prop.get("max", 400), 1)
			s.value = float(current if current != null else 0)
			s.value_changed.connect(func(v: float) -> void: apply.call(int(v)))
			_row(prop["label"], s)
		"bool":
			var b := CheckBox.new()
			# Not set yet (null) reads as off.
			b.button_pressed = current != null and bool(current)
			b.toggled.connect(func(on: bool) -> void: apply.call(on))
			_row(prop["label"], b)
		"choice":
			var options: Array = prop["options"]
			var o := OptionButton.new()
			for opt: String in options:
				o.add_item(opt)
			o.selected = maxi(0, options.find(current))
			o.item_selected.connect(func(i: int) -> void: apply.call(options[i]))
			_row(prop["label"], o)
		"color":
			var c := ColorPickerButton.new()
			c.color = GuiTheme.to_color(current, Color.WHITE)
			c.popup_closed.connect(func() -> void:
				apply.call("#" + c.color.to_html(c.color.a < 1.0)))
			_row(prop["label"], c)


## What pressing the widget does by itself: go to a page, or quit the app.
func _action_section() -> void:
	var widget := _widget
	_heading("When pressed")
	_note("Needs no script. Anything else to send is under Send.")
	var action: Dictionary = widget.get("action", {})
	var kinds := ["nothing", "go to page", "quit the app"]
	var current := {"page": 1, "quit": 2}.get(action.get("type", ""), 0) as int
	var kind := OptionButton.new()
	for k: String in kinds:
		kind.add_item(k)
	kind.selected = current
	var pages: Array = _layout["pages"]
	var target := OptionButton.new()
	for page: Dictionary in pages:
		target.add_item(page["name"])
	var chosen := 0
	for i in pages.size():
		if pages[i]["id"] == action.get("page"):
			chosen = i
	target.selected = chosen
	target.visible = current == 1
	var apply := func() -> void:
		match kind.selected:
			1:
				widget["action"] = {"type": "page", "page": pages[target.selected]["id"]}
			2:
				widget["action"] = {"type": "quit"}
			_:
				widget.erase("action")
		target.visible = kind.selected == 1
		_changed_for(widget)
	kind.item_selected.connect(func(_i: int) -> void: apply.call())
	target.item_selected.connect(func(_i: int) -> void: apply.call())
	_row("Action", kind)
	_row("Page", target)
	# A page-less button that shows "go to page" must still store a target.
	if current == 1 and not action.has("page"):
		apply.call()


## The block sizes the type comes in, e.g. "1 x 3".
func _size_choice(sizes: Array) -> void:
	var widget := _widget
	var o := OptionButton.new()
	var current := [widget["cw"], widget["ch"]]
	for s: Array in sizes:
		o.add_item("%d x %d" % s)
	o.selected = maxi(0, sizes.find(current))
	if sizes.find(current) < 0:
		o.add_item("%d x %d (custom)" % current)
		o.selected = sizes.size()
	o.item_selected.connect(func(i: int) -> void:
		if i < sizes.size():
			widget["cw"] = sizes[i][0]
			widget["ch"] = sizes[i][1]
			_changed_for(widget))
	_row("Size (cells)", o)


static func _get_path(d: Dictionary, path: String) -> Variant:
	var at: Variant = d
	for part in path.split("."):
		if not at is Dictionary or not at.has(part):
			return null
		at = at[part]
	return at


static func _set_path(d: Dictionary, path: String, v: Variant) -> void:
	var parts := path.split(".")
	var at := d
	for i in parts.size() - 1:
		at = at.get_or_add(parts[i], {})
	# Lists and dictionaries are copied, so widgets that share a value never
	# share the object (editing one in place would change the others).
	at[parts[-1]] = v.duplicate(true) if v is Array or v is Dictionary else v


## Removes [param path] from [param d] when it is there.
static func _erase_path(d: Dictionary, path: String) -> void:
	var parts := path.split(".")
	var at := d
	for i in parts.size() - 1:
		if not at.get(parts[i]) is Dictionary:
			return
		at = at[parts[i]]
	at.erase(parts[-1])


func _changed() -> void:
	_changed_for(_widget)


## Reports an edit of [param widget]. A field that fires after its inspector
## was cleared (nothing selected now) still reports the widget it edited.
func _changed_for(widget: Dictionary) -> void:
	if widget.has("id"):
		edited.emit(widget["id"])


## --- field builders -----------------------------------------------------------

func _heading(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Color(1.0, 0.75, 0.2))
	add_child(l)


func _note(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65))
	add_child(l)


func _row(label: String, field: Control) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	# Labels keep one fixed width, so every field starts on the same line
	# however wide the panel is; the field takes the rest.
	l.custom_minimum_size.x = LABEL_WIDTH
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # long names wrap, never widen
	field.custom_minimum_size.x = FIELD_WIDTH
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	row.add_child(field)
	add_child(row)


## Two or more fields stacked, with [param link] beside them spanning all
## the rows, like the chain between width and height in image editors.
func _linked_rows(fields: Array, link: Control) -> void:
	var outer := HBoxContainer.new()
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for f: Array in fields:
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = f[0]
		l.custom_minimum_size.x = LABEL_WIDTH
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var field: Control = f[1]
		field.custom_minimum_size.x = FIELD_WIDTH - 32
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		row.add_child(field)
		stack.add_child(row)
	outer.add_child(stack)
	outer.add_child(link)
	add_child(outer)


## A toggle drawn as a chain: closed links when on, broken when off.
func _link_button(on: bool) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = on
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(28, 0)
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.tooltip_text = "Link columns and rows: keep cells square (1:1)"
	b.toggled.connect(func(_on: bool) -> void: b.queue_redraw())
	b.draw.connect(func() -> void:
		var color := Color(1.0, 0.75, 0.2) if b.button_pressed else Color(0.55, 0.57, 0.62)
		# The chain stands under the up/down arrows of the number fields below,
		# which sit this far in from their right edge.
		var x := b.size.x - 8.0
		var cy := b.size.y / 2.0
		var w := 12.0
		var h := 14.0
		# Brackets from the two fields to the chain.
		b.draw_line(Vector2(2, 10), Vector2(x, 10), color, 2.0)
		b.draw_line(Vector2(2, b.size.y - 10), Vector2(x, b.size.y - 10), color, 2.0)
		b.draw_line(Vector2(x, 10), Vector2(x, cy - h - 2), color, 2.0)
		b.draw_line(Vector2(x, b.size.y - 10), Vector2(x, cy + h + 2), color, 2.0)
		# Two links; apart when off.
		var apart := 0.0 if b.button_pressed else 5.0
		var box := StyleBoxFlat.new()
		box.draw_center = false
		box.border_color = color
		box.set_border_width_all(2)
		box.set_corner_radius_all(6)
		b.draw_style_box(box, Rect2(x - w / 2.0, cy - h - apart, w, h + 4))
		b.draw_style_box(box, Rect2(x - w / 2.0, cy - 4 + apart, w, h + 4)))
	return b


## A LineEdit that applies on Enter or when it loses focus.
func _text_field(label: String, value: String, apply: Callable) -> void:
	var e := LineEdit.new()
	e.text = value
	var commit := func(_t := "") -> void:
		if e.text != value:
			apply.call(e.text)
	e.text_submitted.connect(commit)
	e.focus_exited.connect(commit)
	_row(label, e)


## A widget's text: Enter starts a new line, so a label or button can show
## several lines. The box grows with the lines (up to 8 shown, then it
## scrolls). The text is applied when the field is left.
func _multiline_field(label: String, value: String, apply: Callable) -> void:
	var t := TextEdit.new()
	t.text = value
	t.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	t.scroll_fit_content_height = false
	var fit := func() -> void:
		var lines := clampi(t.get_line_count(), 2, 8)
		t.custom_minimum_size.y = lines * t.get_line_height() + 12
	fit.call()
	t.text_changed.connect(fit)
	var last := [value]
	t.focus_exited.connect(func() -> void:
		# In a one-item array: a lambda cannot reassign a captured local.
		if t.text != last[0]:
			last[0] = t.text
			apply.call(t.text))
	_row(label, t)


## A path field with a Browse button. Paths inside the package's folder are
## stored relative to it (GuiAssets.to_package_path).
func _image_field(label: String, value: String, apply: Callable) -> void:
	var box := HBoxContainer.new()
	var e := LineEdit.new()
	e.text = value
	e.placeholder_text = "(none)"
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var commit := func(_t := "") -> void:
		if e.text != value:
			apply.call(e.text)
	e.text_submitted.connect(commit)
	e.focus_exited.connect(commit)
	var browse := Button.new()
	browse.text = "Browse"
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.use_native_dialog = true
	dialog.filters = PackedStringArray([GuiAssets.IMAGE_FILTERS])
	dialog.file_selected.connect(func(path: String) -> void:
		e.text = GuiAssets.to_package_path(path)
		apply.call(e.text))
	browse.pressed.connect(func() -> void: dialog.popup_centered_ratio(0.6))
	box.add_child(e)
	box.add_child(browse)
	box.add_child(dialog)
	_row(label, box)


func _reshow() -> void:
	show_widget(_pkg, _layout, _page, _widget, _strict)


func _spin(min_value: float, max_value: float, step: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = min_value
	s.max_value = max_value
	s.step = step
	return s


func _int_field(label: String, dict: Dictionary, key: String, min_value := -100000,
		max_value := 100000) -> void:
	var s := _spin(min_value, max_value, 1)
	s.value = dict[key]
	s.value_changed.connect(func(v: float) -> void:
		dict[key] = int(v)
		_changed())
	_row(label, s)


## [param shared_path]: this field's path in its widget; when its type shares
## it (GuiWidgetTypes.shared), the edit goes to every widget of the type.
func _number_field(label: String, dict: Dictionary, key: String, shared_path := "") -> void:
	var widget := _widget
	var s := SpinBox.new()
	s.min_value = -100000
	s.max_value = 100000
	s.step = 0.001
	s.value = dict.get(key, 0)
	s.value_changed.connect(func(v: float) -> void:
		dict[key] = v
		_changed()
		if not shared_path.is_empty():
			_share(widget, shared_path, v))
	_row(label, s)


## [param path] of [param widget] was set to [param v]. When the widget's
## type shares that path, every other widget of the type, on any page,
## gets the same value.
func _share(widget: Dictionary, path: String, v: Variant) -> void:
	var type := str(widget.get("type", ""))
	var key := str(widget.get("shareKey", "")).strip_edges()
	# A type shares some paths with all its widgets; a widget with a shareKey
	# also shares its send scripts with the widgets of its type and key.
	var by_type := path in GuiWidgetTypes.shared(type)
	var by_key := not key.is_empty() and ("." + path).contains(".on.")
	if by_type or by_key:
		for layout: Dictionary in _pkg.get("layouts", []):
			for page: Dictionary in layout.get("pages", []):
				_share_in(page.get("widgets", []), widget, type, path, v, "" if by_type else key)
	if type in SCROLL_SHARED_TYPES and not path in SCROLL_UNSHARED and not path.begins_with("style.text"):
		_share_in_scroll(_page.get("widgets", []), widget, path, v)


## Types whose edits reach the same widget of every channel in a scroll area.
const SCROLL_SHARED_TYPES := ["fader", "fader_meter", "meter", "encoder", "dual_encoder"]
## What stays each channel's own (the texts are caught by their prefix too).
const SCROLL_UNSHARED := ["id", "label", "channelNo", "shareKey", "params", "style.caption",
		"fader.value.default", "meter.value.default"]


## [param widget] sits in a group inside a scroll area (one group per channel):
## the widget at the same place in every other group of that area gets [param v]
## at [param path] too, so a strip's look is set once for all channels.
func _share_in_scroll(list: Array, widget: Dictionary, path: String, v: Variant) -> bool:
	for w: Dictionary in list:
		if w.get("type") == "scroll":
			for group: Dictionary in w.get("children", []):
				var at := _index_path(group, widget)
				if at.is_empty():
					continue
				for other: Dictionary in w.get("children", []):
					if is_same(other, group):
						continue
					var twin := _follow(other, at)
					if not twin.is_empty() and twin.get("type") == widget.get("type"):
						if v == null:
							_erase_path(twin, path)
						else:
							_set_path(twin, path, v)
						_changed_for(twin)
				return true
		if _share_in_scroll(w.get("children", []), widget, path, v):
			return true
	return false


## The child indexes leading from [param from] down to [param target], [] when
## [param target] is not below it.
func _index_path(from: Dictionary, target: Dictionary) -> Array:
	var children: Array = from.get("children", [])
	for i in children.size():
		if is_same(children[i], target):
			return [i]
		var deeper := _index_path(children[i], target)
		if not deeper.is_empty():
			return [i] + deeper
	return []


func _follow(from: Dictionary, indexes: Array) -> Dictionary:
	var at := from
	for i: int in indexes:
		var children: Array = at.get("children", [])
		if i >= children.size():
			return {}
		at = children[i]
	return at


## [param key] empty: every widget of [param type]; else only those with that shareKey.
func _share_in(list: Array, from: Dictionary, type: String, path: String, v: Variant, key: String) -> void:
	for w: Dictionary in list:
		if w.get("type") == type and not is_same(w, from) \
				and (key.is_empty() or str(w.get("shareKey", "")).strip_edges() == key):
			if v == null:
				_erase_path(w, path)
			else:
				_set_path(w, path, v)
			_changed_for(w)
		_share_in(w.get("children", []), from, type, path, v, key)


## The receive rules of [param holder] (the widget, or one of its parts):
## a frame pattern for each (GuiReceive), the range the device counts in, and
## a box to try a frame against them.
func _receive_editor(holder: Dictionary, part: String) -> void:
	var widget := _widget
	var share_path := "%s.receive" % part if not part.is_empty() else "receive"
	var rules: Array = holder["receive"]
	var vars := _receive_vars()
	_note("A frame comes in as STX … ETX. Write it like a net script: \\x02 \\x03, {$ch:03} = the channel of the group (3 digits), {$value:03} = the value, {$value:1*} = one digit per channel (channel 1 first).")
	var done := func() -> void:
		_changed()
		_share(widget, share_path, rules)
	for i in rules.size():
		var rule: Dictionary = rules[i]
		var box := VBoxContainer.new()
		add_child(box)
		var top := HBoxContainer.new()
		var e := LineEdit.new()
		e.text = str(rule.get("net", ""))
		e.placeholder_text = "\\x02VU_I{$ch:03}{$value:03}\\x03"
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var info := Label.new()
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.custom_minimum_size.x = FIELD_WIDTH
		var show_info := func() -> void:
			var why := GuiReceive.problem(e.text)
			if e.text.is_empty():
				info.text = ""
			elif not why.is_empty():
				info.text = why
				info.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
			else:
				var top_in := int(rule.get("inMax", holder.get("value", {}).get("max", 1)))
				info.text = "e.g. " + GuiReceive.visible(GuiReceive.example(e.text, vars, top_in))
				info.add_theme_color_override("font_color", Color(0.6, 0.8, 0.6))
		show_info.call()
		e.text_changed.connect(func(_t: String) -> void: show_info.call())
		var commit := func(_t := "") -> void:
			if e.text != str(rule.get("net", "")):
				rule["net"] = e.text
				done.call()
		e.text_submitted.connect(commit)
		e.focus_exited.connect(commit)
		var remove := Button.new()
		remove.text = "✕"
		remove.tooltip_text = "Remove this rule"
		remove.pressed.connect(func() -> void:
			rules.remove_at(i)
			done.call()
			_reshow.call_deferred())
		top.add_child(e)
		top.add_child(remove)
		box.add_child(top)
		box.add_child(info)
		var scaled := CheckBox.new()
		scaled.text = "Device counts from … to …"
		scaled.button_pressed = rule.has("inMin") and rule.has("inMax")
		var lo := _spin(-100000, 100000, 1)
		var hi := _spin(-100000, 100000, 1)
		lo.value = float(rule.get("inMin", 0))
		hi.value = float(rule.get("inMax", 9))
		lo.editable = scaled.button_pressed
		hi.editable = scaled.button_pressed
		var apply_scale := func(_x: Variant = null) -> void:
			lo.editable = scaled.button_pressed
			hi.editable = scaled.button_pressed
			if scaled.button_pressed:
				rule["inMin"] = lo.value
				rule["inMax"] = hi.value
			else:
				rule.erase("inMin")
				rule.erase("inMax")
			done.call()
		scaled.toggled.connect(apply_scale)
		lo.value_changed.connect(apply_scale)
		hi.value_changed.connect(apply_scale)
		var range_row := HBoxContainer.new()
		range_row.add_child(scaled)
		range_row.add_child(lo)
		range_row.add_child(hi)
		box.add_child(range_row)
		box.add_child(HSeparator.new())
	var add := Button.new()
	add.text = "Add receive rule"
	add.pressed.connect(func() -> void:
		rules.append({"net": "\\x02CMD1{$ch:03}{$value:03}\\x03"})
		done.call()
		_reshow.call_deferred())
	add_child(add)
	if rules.is_empty():
		return
	# Try a frame: which rules take it, and what value they would set.
	var test := LineEdit.new()
	test.placeholder_text = "Test frame, e.g. \\x02VU_I001003\\x03"
	var result := Label.new()
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.custom_minimum_size.x = FIELD_WIDTH
	test.text_changed.connect(func(t: String) -> void:
		if t.is_empty():
			result.text = ""
			return
		var frame := GuiReceive.unescape(t)
		var lines := PackedStringArray()
		var lo_hi: Dictionary = holder.get("value", {"min": 0, "max": 1})
		for k in rules.size():
			var hit := GuiReceive.match_frame(str(rules[k].get("net", "")), frame, vars)
			if hit.is_empty():
				lines.append("rule %d: no match" % (k + 1))
			else:
				var shown := GuiReceive.scale(rules[k], float(hit["value"]),
						float(lo_hi.get("min", 0)), float(lo_hi.get("max", 1)))
				lines.append("rule %d: value %s → %s" % [k + 1, hit["value"], snappedf(shown, 0.001)])
		result.text = "\n".join(lines))
	add_child(test)
	add_child(result)


## What a receive rule can read from the selected widget: the params of its
## groups, and $ch from its channel number when it has one.
func _receive_vars() -> Dictionary:
	var vars: Dictionary = GuiPackage.params_for(_page, _widget["id"]).duplicate()
	var number := GuiPackage.expand_params(str(_widget.get("channelNo", "")), vars).strip_edges()
	if number.is_valid_int() and int(number) > 0:
		vars["ch"] = int(number)
	return vars


func _script_field(event_name: String, on: Dictionary, part := "") -> void:
	var widget := _widget
	var share_path := "%s.on.%s" % [part, event_name] if not part.is_empty() else "on." + event_name
	var l := Label.new()
	l.text = "on " + event_name
	add_child(l)
	var t := TextEdit.new()
	t.text = on.get(event_name, "")
	t.custom_minimum_size = Vector2(FIELD_WIDTH, 90)
	add_child(t)
	var problems := Label.new()
	problems.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	problems.custom_minimum_size.x = FIELD_WIDTH
	var widget_id: String = _widget["id"] + ("." + part if not part.is_empty() else "")
	var variables := GuiScripting.variable_names(_page, widget_id)
	# Shown while typing, so a mistake is seen before the script is tried.
	var show_problems := func() -> void:
		var lines := PackedStringArray()
		var clean := true
		for d: Dictionary in _scripting.check(t.text, variables):
			clean = clean and d["severity"] != "error"
			lines.append("line %d: %s  (%s)" % [d["line"], d["message"], d["code"]])
		problems.text = "\n".join(lines)
		problems.add_theme_color_override("font_color",
				Color(1.0, 0.45, 0.45) if not clean else Color(0.95, 0.8, 0.4))
		t.add_theme_color_override("font_color", Color(1.0, 0.6, 0.6) if not clean else Color(1, 1, 1))
	t.text_changed.connect(show_problems)
	t.focus_exited.connect(func() -> void:
		var src := t.text.strip_edges()
		if src == on.get(event_name, ""):
			return
		if src.is_empty():
			on.erase(event_name)
		else:
			on[event_name] = src
		_changed()
		# Types that share this script (channel strips) get it on every widget.
		var shared: Variant = src
		if src.is_empty():
			shared = null
		_share(widget, share_path, shared))
	add_child(problems)
	if _scripting_on:
		show_problems.call()
	elif not on.get(event_name, "").is_empty():
		problems.text = "Not checked."


func _set_id(new_id: String) -> void:
	if new_id == _widget["id"]:
		return
	var problem := ""
	if not GuiPackage.is_valid_id(new_id):
		problem = "An ID starts with a letter and uses only letters, digits and _ (max 32)."
	elif GuiPackage.id_in_use(_pkg, new_id):
		problem = "'%s' is already used by another widget, page or device." % new_id
	if not problem.is_empty():
		OS.alert(problem, "Invalid ID")
		_reshow.call_deferred()
		return
	GuiPackage.rename_everywhere(_pkg, _widget, new_id)
	id_changed.emit(new_id)
