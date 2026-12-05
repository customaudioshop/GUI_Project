class_name GuiMacroEdit
extends RefCounted
## The macro editor on a page: widgets with a "macro" role work together,
## without scripts, on the macros of the site data (GuiSiteData,
## data/macros.json) and the function catalog (macro_funcs).
##
##   "pick"      one-of buttons (same "radio"): the Nth of them, in page
##               order, picks macro N (1 … MAX_MACROS). None lit = macro 1.
##   "title"     a text button: the picked macro's TITLE
##   "funcs"     a list table ("source": "macro_funcs"): the functions as a
##               tree of categories, from their "menu" texts split at "›"
##               ("RELAY › GPO16" = GPO16 in category RELAY; "MIXER ›
##               INPUT › Volume" two deep). Picking a category opens or
##               closes it (▶ closed, ▼ open); picking a function sets
##               FUNCTION and the fields to it, at their defaults.
##   "func"      a button showing the function's name; pressed, it lists
##               the functions to pick from as well
##   "slot", "port", "set", "velocity"
##               the function's fields. Each takes the kind the function
##               gives it (number with its range, pick from options, or
##               text) and is hidden when the function does not use it.
##   "slot_cap", "port_cap", "set_cap", "velocity_cap"
##               labels showing the field's name (SLOT NO, CH NO …); hidden
##               with their field
##   "list"      a list table ("source": "macro_events"): the picked macro's
##               events. Picking one puts it in FUNCTION and the fields.
##   "add"       추가하기: the fields' event goes last
##   "insert"    끼워넣기: … goes before the picked event
##   "edit"      수정하기: … replaces the picked event
##   "delete"    삭제하기: removes the picked event
##   "clear"     전체삭제: the picked macro loses its events and title
##   "save"      저장하기: writes the macros to data/macros.json. With
##               "storeAuto" on it, every change is written at once (add,
##               insert, edit, delete, clear, a new TITLE).
##   "load"      불러오기: reads the file again over the current macros
##
## The file is read when the macros are first shown after the program
## starts, so saved macros come back.
##
## The function picked stays across page switches (setup_state "macro").

const FIELDS := ["slot", "port", "set", "velocity"]

var _view: GuiPageView
var _state: Dictionary


func _init(page_view: GuiPageView, setup_state: Dictionary) -> void:
	_view = page_view
	_state = setup_state.get_or_add("macro", {})


static func role_of(view: GuiWidgetView) -> String:
	var role := str(view.data.get("macro", ""))
	return "" if role == "none" else role


func _with(role: String) -> Array[GuiWidgetView]:
	var out: Array[GuiWidgetView] = []
	for v: GuiWidgetView in _view.views():
		if role_of(v) == role:
			out.append(v)
	return out


## Whether the page has a macro editor at all.
func _present() -> bool:
	for v: GuiWidgetView in _view.views():
		if not role_of(v).is_empty():
			return true
	return false


## The picked macro (1-based): the lit "pick" button's place among them.
func current() -> int:
	var n := 0
	for v in _with("pick"):
		n += 1
		if v.get_value() > 0.5:
			return clampi(n, 1, GuiSiteData.MAX_MACROS)
	return 1


## The page was built or its values put back: fields take the function
## kept, and the picked macro shows. Values in the fields stay.
func start() -> void:
	if not _present():
		return
	var picks := _with("pick")
	if not picks.is_empty() and not picks.any(func(v: GuiWidgetView) -> bool: return v.get_value() > 0.5):
		picks[0].set_value_silently(1.0)
	# The first showing: the first function, its fields at their defaults.
	_configure(int(_state.get("func", _first_code())), not _state.has("func"))
	_show_title()
	for t in _with("list"):
		t.queue_redraw()


## --- function tree --------------------------------------------------------------

const TREE_INDENT := "      "


## A function's place in the tree: its "menu" (else "name") split at "›"
## (">" counts too): ["RELAY", "GPO16"].
static func menu_parts(f: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for part in str(f.get("menu", f.get("name", ""))).replace(">", "›").split("›"):
		if not part.strip_edges().is_empty():
			out.append(part.strip_edges())
	if out.is_empty():
		out.append(str(f.get("code", "")))
	return out


## The tree's rows as the list shows them, with only the categories in
## [param open] (path -> true) opened: {"text", "path", "code"}, code -1 for
## a category. Categories and functions keep the order they first come in.
static func tree_rows(open: Dictionary) -> Array:
	# node: {"name", "path", "code", "kids": [node]}
	var top := {"kids": []}
	for f: Variant in GuiSiteData.macro_funcs():
		if not f is Dictionary:
			continue
		var parts := menu_parts(f)
		var node: Dictionary = top
		for d in parts.size():
			var path := " › ".join(parts.slice(0, d + 1))
			var leaf := d == parts.size() - 1
			var found: Variant = null
			if not leaf:
				for k: Dictionary in node["kids"]:
					if k["path"] == path and k["code"] == -1:
						found = k
			if found == null:
				found = {"name": parts[d], "path": path, "code": int(f.get("code", 0)) if leaf else -1, "kids": []}
				node["kids"].append(found)
			node = found
	var rows: Array = []
	_flatten(top["kids"], 0, open, rows)
	return rows


static func _flatten(nodes: Array, depth: int, open: Dictionary, rows: Array) -> void:
	for n: Dictionary in nodes:
		var indent := TREE_INDENT.repeat(depth)
		if n["code"] == -1:
			var is_open := bool(open.get(n["path"], false))
			rows.append({"text": indent + ("▼ " if is_open else "▶ ") + n["name"], "path": n["path"], "code": -1})
			if is_open:
				_flatten(n["kids"], depth + 1, open, rows)
		else:
			rows.append({"text": indent + n["name"], "path": n["path"], "code": n["code"]})


func func_rows() -> Array:
	return tree_rows(_state.get_or_add("open", {}))


## The function lists redraw with the picked function's row lit. While its
## category is closed, the category's row is lit instead (the deepest one
## showing): opening it then lights the function.
func _show_funcs() -> void:
	var code := int(_state.get("func", -1))
	var f := GuiSiteData.macro_func(code)
	var path := " › ".join(menu_parts(f)) if not f.is_empty() else ""
	var rows := func_rows()
	var at := 0
	var depth := -1
	for i in rows.size():
		var row: Dictionary = rows[i]
		if row["code"] == code:
			at = i + 1
			break
		if row["code"] == -1 and path.begins_with(row["path"] + " › ") and str(row["path"]).length() > depth:
			at = i + 1
			depth = str(row["path"]).length()
	for t in _with("funcs"):
		t.set_value_silently(float(at))
		t.queue_redraw()


func _first_code() -> int:
	var funcs := GuiSiteData.macro_funcs()
	return int(funcs[0].get("code", 0)) if not funcs.is_empty() else 0


## A value change of [param widget_id]: another macro picked.
func changed(widget_id: String) -> void:
	var view := _view.get_view(widget_id)
	if view != null and role_of(view) == "pick" and view.get_value() > 0.5:
		for t in _with("list"):
			t.table_reset()
		_show_title()


## A text typed into [param widget_id]: the TITLE of the picked macro.
func text_changed(widget_id: String, text: String) -> void:
	var view := _view.get_view(widget_id)
	if view != null and role_of(view) == "title":
		var number := current()
		if str(GuiSiteData.macro(number).get("title", "")) != text.strip_edges():
			GuiSiteData.set_macro_title(number, text)
			_autosave()


## A press on [param widget_id] ([param value]: a list's picked row).
## Returns true when it was one of the editor's.
func handle(widget_id: String, value: float) -> bool:
	var view := _view.get_view(widget_id)
	if view == null:
		return false
	var number := current()
	var picked := _picked_event()
	match role_of(view):
		"funcs":
			var rows := func_rows()
			var i := roundi(value) - 1
			if i >= 0 and i < rows.size():
				if rows[i]["code"] == -1:
					var open: Dictionary = _state.get_or_add("open", {})
					if open.get(rows[i]["path"], false):
						open.erase(rows[i]["path"])
					else:
						open[rows[i]["path"]] = true
					# After the table takes the press as its pick: the
					# function's row stays the lit one, not the category.
					_show_funcs.call_deferred()
				else:
					_configure(int(rows[i]["code"]), true)
		"func":
			var funcs := GuiSiteData.macro_funcs()
			var names := funcs.map(func(f: Dictionary) -> String: return str(f.get("name", "")))
			var at := funcs.find(GuiSiteData.macro_func(int(_state.get("func", -1))))
			view.open_option_list(names, at, func(i: int) -> void:
				_configure(int(funcs[i].get("code", 0)), true))
		"list":
			var events := GuiSiteData.macro_events(number)
			var i := roundi(value) - 1
			if i >= 0 and i < events.size():
				_show_event(events[i])
		"add":
			if GuiSiteData.insert_macro_event(number, GuiSiteData.MAX_EVENTS + 1, event()) == OK:
				_show_list(GuiSiteData.macro_events(number).size())
		"insert":
			if picked >= 1 and GuiSiteData.insert_macro_event(number, picked, event()) == OK:
				_show_list(picked)
		"edit":
			if picked >= 1 and GuiSiteData.set_macro_event(number, picked, event()) == OK:
				_show_list(picked)
		"delete":
			if picked >= 1 and GuiSiteData.remove_macro_event(number, picked) == OK:
				_show_list(mini(picked, GuiSiteData.macro_events(number).size()))
		"clear":
			GuiSiteData.clear_macro(number)
			_autosave()
			for t in _with("list"):
				t.table_reset()
			_show_title()
		"save":
			var err := GuiSiteData.save_macros()
			if err != OK:
				push_warning("Macros not saved (%s): %s" % [error_string(err), GuiSiteData.folder()])
		"load":
			GuiSiteData.load_macros()
			for t in _with("list"):
				t.table_reset()
			_show_title()
		_:
			return false
	return true


## The macros changed: written at once when a "save" button has storeAuto.
func _autosave() -> void:
	for v in _with("save"):
		if bool(v.data.get("storeAuto", false)):
			var err := GuiSiteData.save_macros()
			if err != OK:
				push_warning("Macros not saved (%s): %s" % [error_string(err), GuiSiteData.folder()])
			return


## The picked row of the event list (1-based), 0 = none.
func _picked_event() -> int:
	var lists := _with("list")
	return roundi(lists[0].get_value()) if not lists.is_empty() else 0


## The event lists redraw; [param number] (1-based) is shown picked, 0 = none.
func _show_list(number: int) -> void:
	_autosave()  # only edits that took come here
	for t in _with("list"):
		if number >= 1:
			t.table_show(number)
		else:
			t.set_value(0.0)
			t.queue_redraw()


func _show_title() -> void:
	var title := str(GuiSiteData.macro(current()).get("title", ""))
	for v in _with("title"):
		if v.is_text_input():
			v.set_text_value(title)


## Sets FUNCTION to the function with [param code]: each field takes the
## kind and range the function gives it, or hides. With [param reset] the
## fields go to the function's defaults.
func _configure(code: int, reset: bool) -> void:
	var f := GuiSiteData.macro_func(code)
	if f.is_empty():
		code = _first_code()
		f = GuiSiteData.macro_func(code)
	_state["func"] = code
	for v in _with("func"):
		v.overrides["text"] = str(f.get("name", ""))
		v.queue_redraw()
	_show_funcs()
	for field: String in FIELDS:
		var spec: Variant = f.get(field)
		var used := spec is Dictionary
		for cap in _with(field + "_cap"):
			cap.role_hidden = not used
			if used:
				cap.overrides["text"] = str(spec.get("label", field.to_upper()))
			cap.queue_redraw()
		for v in _with(field):
			v.role_hidden = not used
			if used:
				_shape(v, spec, reset)
			v.queue_redraw()
	_view.refresh_engaged()


## Field [param v] as [param spec] says: text, pick or number.
func _shape(v: GuiWidgetView, spec: Dictionary, reset: bool) -> void:
	var opts := GuiSiteData.macro_field_options(spec)
	v.overrides.erase("text")
	if bool(spec.get("text", false)):
		v.overrides["input"] = "text"
		v.overrides.erase("options")
		v.overrides.erase("value")
		if reset:
			v.set_text_value("")
	elif not opts.is_empty():
		v.overrides["input"] = ""
		v.overrides["options"] = opts
		v.overrides["value"] = {"min": 0, "max": opts.size() - 1, "step": 1, "default": 0}
		var keep := roundi(v.get_value())
		if reset or keep < 0 or keep >= opts.size():
			v.set_value(0.0)
	else:
		var lo := int(spec.get("min", 0))
		var hi := int(spec.get("max", 99))
		v.overrides["input"] = "number"
		v.overrides.erase("options")
		v.overrides["value"] = {"min": lo, "max": hi, "step": 1, "default": int(spec.get("default", lo))}
		var keep := roundi(v.get_value())
		if reset or keep < lo or keep > hi:
			v.set_value(float(clampi(int(spec.get("default", lo)), lo, hi)))


## Puts [param e] in FUNCTION and the fields.
func _show_event(e: Dictionary) -> void:
	_configure(int(e.get("func", -1)), false)
	var f := GuiSiteData.macro_func(int(_state.get("func", -1)))
	for field: String in FIELDS:
		var spec: Variant = f.get(field)
		if not spec is Dictionary:
			continue
		for v in _with(field):
			if bool(spec.get("text", false)):
				v.set_text_value(str(e.get("data", "")))
			else:
				v.set_value(float(int(e.get(field, 0))))


## The event FUNCTION and the fields make now.
func event() -> Dictionary:
	var code := int(_state.get("func", _first_code()))
	var f := GuiSiteData.macro_func(code)
	var e := {"func": code, "slot": 0, "port": 0, "set": 0, "velocity": 0, "data": ""}
	for field: String in FIELDS:
		var spec: Variant = f.get(field)
		var views := _with(field)
		if not spec is Dictionary or views.is_empty():
			if spec is Dictionary and not bool(spec.get("text", false)):
				e[field] = int(spec.get("default", 0))
			continue
		if bool(spec.get("text", false)):
			e["data"] = views[0].text_value
		else:
			e[field] = roundi(views[0].get_value())
	e["action"] = GuiSiteData.macro_action(e)
	return e
