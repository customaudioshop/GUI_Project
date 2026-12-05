class_name GuiPackage
extends RefCounted
## The package model shared by the Builder and the Player.
##
## A package is kept as plain Dictionaries and Arrays, shaped exactly like
## package.json (docs/Package-format.md), so saving and loading are just
## JSON.stringify and JSON.parse with nothing to map in between.
##
## A package holds one or more layouts (tablet, phone, foldable folded and
## unfolded …). Each layout has its own screen size and pages; devices are
## shared. A widget id names the same control in every layout, so the Player
## can switch layouts (a foldable opening, a phone turning) and keep values.
##
## Functions that take a "layout" also accept anything with "screen" and
## "pages" keys.
##
## Widgets are blocks on a grid: "col", "row" for the top-left cell and
## "cw", "ch" for the size in cells. Pixels are worked out by GuiGrid.
##
## Rough frame: packages are saved as a single .json file for now. The zip
## container (.guipkg with assets/) comes with image and font support.

const FORMAT := "guipkg"
## 2: widgets placed in grid cells. 1 (pixels) is converted on load.
const FORMAT_VERSION := 2

const MIN_SCREEN := 320
const MAX_SCREEN := 7680


static func create(width: int, height: int, orientation := "landscape",
		layout_name := "Layout") -> Dictionary:
	return {
		"format": FORMAT,
		"formatVersion": FORMAT_VERSION,
		"meta": {
			"name": "Untitled",
			"version": "1.0.0",
			"author": "",
			"created": Time.get_datetime_string_from_system(true) + "Z",
		},
		"theme": {},
		"styles": {},
		"devices": {},
		"layouts": [new_layout("layout1", layout_name, width, height, orientation)],
	}


## Columns of a new layout's grid. The column/row link starts on, so the
## rows follow from the screen shape and the cells are square.
const NEW_LAYOUT_COLS := 24


static func new_layout(id: String, layout_name: String, width: int, height: int,
		orientation: String) -> Dictionary:
	var layout := {
		"id": id,
		"name": layout_name,
		"screen": {
			"width": clampi(width, MIN_SCREEN, MAX_SCREEN),
			"height": clampi(height, MIN_SCREEN, MAX_SCREEN),
			"orientation": orientation,
			"fit": "keep",
			"background": "#1E1E1E",
		},
		"grid": {"cols": NEW_LAYOUT_COLS, "rows": 1, "square": true},
		"pages": [new_page("main", "Main")],
	}
	layout["grid"]["rows"] = GuiGrid.square_rows(GuiTheme.DEFAULT, layout, NEW_LAYOUT_COLS)
	return layout


## A new layout made from [param source], rescaled to the new screen, with the
## same widget ids so it controls the same things. Appended to [param pkg].
static func copy_layout(pkg: Dictionary, source: Dictionary, layout_name: String,
		width: int, height: int, orientation: String) -> Dictionary:
	var layout: Dictionary = source.duplicate(true)
	var used := {}
	for l: Dictionary in pkg["layouts"]:
		used[l["id"]] = true
	layout["id"] = _next_free(used, "layout")
	layout["name"] = layout_name
	rescale(layout, width, height)
	layout["screen"]["orientation"] = orientation
	pkg["layouts"].append(layout)
	return layout


## The layout whose shape is closest to a screen of [param screen] pixels.
## Shapes are compared as ratios, so 2:1 is as far from 1:1 as 1:1 is from 1:2.
static func pick_layout(pkg: Dictionary, screen: Vector2) -> Dictionary:
	var want := log(screen.x / maxf(1.0, screen.y))
	var best: Dictionary = pkg["layouts"][0]
	var best_gap := INF
	for layout: Dictionary in pkg["layouts"]:
		var s := screen_size(layout)
		var gap := absf(log(float(s.x) / s.y) - want)
		if gap < best_gap - 0.001:
			best = layout
			best_gap = gap
	return best


## Adds an empty page to every layout, so `page "<id>"` works whichever
## layout is showing.
static func add_page(pkg: Dictionary) -> String:
	var id := unique_id(pkg, "page")
	for layout: Dictionary in pkg["layouts"]:
		layout["pages"].append(new_page(id, id.capitalize()))
	return id


## Removes the page at [param index] from every layout (they share their
## pages). The last page cannot be removed. Returns false then.
## Buttons that jumped to the page lose that action.
static func remove_page(pkg: Dictionary, index: int) -> bool:
	var pages: Array = pkg["layouts"][0]["pages"]
	if pages.size() <= 1 or index < 0 or index >= pages.size():
		return false
	var id: String = pages[index]["id"]
	for layout: Dictionary in pkg["layouts"]:
		for page: Dictionary in layout["pages"]:
			_clear_jumps(page["widgets"], id)
	for layout: Dictionary in pkg["layouts"]:
		var list: Array = layout["pages"]
		for i in range(list.size() - 1, -1, -1):
			if list[i]["id"] == id:
				list.remove_at(i)
	return true


static func _clear_jumps(list: Array, page_id: String) -> void:
	for w: Dictionary in list:
		var action: Dictionary = w.get("action", {})
		if action.get("type") == "page" and action.get("page") == page_id:
			w.erase("action")
		_clear_jumps(w.get("children", []), page_id)


## How many buttons jump to page [param page_id] (counted in the first layout).
static func jump_count(pkg: Dictionary, page_id: String) -> int:
	var n := 0
	for page: Dictionary in pkg["layouts"][0]["pages"]:
		n += _count_jumps(page["widgets"], page_id)
	return n


static func _count_jumps(list: Array, page_id: String) -> int:
	var n := 0
	for w: Dictionary in list:
		var action: Dictionary = w.get("action", {})
		if action.get("type") == "page" and action.get("page") == page_id:
			n += 1
		n += _count_jumps(w.get("children", []), page_id)
	return n


## Moves the page at [param index] one place earlier ([param step] -1) or later
## (+1) in every layout. Returns false at either end.
static func move_page(pkg: Dictionary, index: int, step: int) -> bool:
	var to := index + step
	var count: int = pkg["layouts"][0]["pages"].size()
	if index < 0 or index >= count or to < 0 or to >= count:
		return false
	var id: String = pkg["layouts"][0]["pages"][index]["id"]
	for layout: Dictionary in pkg["layouts"]:
		var list: Array = layout["pages"]
		for i in list.size():
			if list[i]["id"] == id:
				var page: Dictionary = list[i]
				list.remove_at(i)
				list.insert(clampi(i + step, 0, list.size()), page)
				break
	return true


## How many widgets (at any depth) are on the page with this id, in all layouts.
static func page_widget_count(pkg: Dictionary, index: int) -> int:
	var id: String = pkg["layouts"][0]["pages"][index]["id"]
	var count := 0
	for layout: Dictionary in pkg["layouts"]:
		for page: Dictionary in layout["pages"]:
			if page["id"] == id:
				count = maxi(count, _count_widgets(page["widgets"]))
	return count


static func _count_widgets(list: Array) -> int:
	var n := 0
	for w: Dictionary in list:
		n += 1 + _count_widgets(w.get("children", []))
	return n


static func new_page(id: String, page_name: String) -> Dictionary:
	return {"id": id, "name": page_name, "widgets": []}


## A new widget of [param type] with its top-left cell at ([param col],
## [param row]), its default size and an id that is unique in [param pkg].
## It is not added to any page.
static func new_widget(pkg: Dictionary, type: String, col: int, row: int) -> Dictionary:
	var w := {"id": unique_id(pkg, type), "type": type, "col": col, "row": row}
	w.merge(GuiWidgetTypes.defaults(type))
	return w


## [param base] followed by the first number that makes it unused, e.g. fader1.
static func unique_id(pkg: Dictionary, base: String) -> String:
	return _next_free(_used_ids(pkg), base)


## Widget, page and device names share one namespace, so a script or a
## receive rule can never be ambiguous about what a name means.
static func id_in_use(pkg: Dictionary, id: String) -> bool:
	return _used_ids(pkg).has(id)


static func _used_ids(pkg: Dictionary) -> Dictionary:
	var used := {}
	for layout: Dictionary in pkg.get("layouts", []):
		for page: Dictionary in layout.get("pages", []):
			used[page.get("id", "")] = true
			walk(page.get("widgets", []), func(w: Dictionary) -> void: used[w.get("id", "")] = true)
	for device_name: String in pkg.get("devices", {}):
		used[device_name] = true
	return used


static func is_valid_id(id: String) -> bool:
	if id.is_empty() or id.length() > 32:
		return false
	var re := RegEx.create_from_string("^[A-Za-z][A-Za-z0-9_]*$")
	return re.search(id) != null


static func screen_size(layout: Dictionary) -> Vector2i:
	var s: Dictionary = layout.get("screen", {})
	return Vector2i(int(s.get("width", 1280)), int(s.get("height", 800)))


## Gives the layout a new base resolution. Blocks keep their cells, so the
## layout keeps its arrangement and the cells grow or shrink with the screen.
## Font sizes follow the smaller of the two ratios.
static func rescale(layout: Dictionary, width: int, height: int) -> void:
	var old := screen_size(layout)
	var sf := minf(float(width) / old.x, float(height) / old.y)
	for page: Dictionary in layout.get("pages", []):
		walk(page.get("widgets", []), func(w: Dictionary) -> void:
			var style: Dictionary = w.get("style", {})
			if style.has("fontSize"):
				style["fontSize"] = maxi(6, roundi(style["fontSize"] * sf)))
	layout["screen"]["width"] = width
	layout["screen"]["height"] = height


## --- hierarchy -----------------------------------------------------------------
##
## A container widget (panel, group) holds other widgets in "children",
## placed on its own inner grid. A group's "params" (e.g. {"ch": 1}) are readable as $ch in the scripts
## of everything inside it, so every copy of a channel strip can share the same
## scripts. See docs/Package-format.md 5.7.

## Calls [param fn] with every widget in [param widgets], groups before their
## children.
static func walk(widgets: Array, fn: Callable) -> void:
	for w: Dictionary in widgets:
		fn.call(w)
		if w.has("children"):
			walk(w["children"], fn)


## Where widget [param id] is on [param page]: {"widget", "list" (the Array
## holding it), "parent" (its container or {})}. Empty when not found.
static func locate(page: Dictionary, id: String) -> Dictionary:
	return _locate_in(page.get("widgets", []), id, {})


static func _locate_in(list: Array, id: String, parent: Dictionary) -> Dictionary:
	for w: Dictionary in list:
		if w.get("id") == id:
			return {"widget": w, "list": list, "parent": parent}
		if w.has("children"):
			var found := _locate_in(w["children"], id, w)
			if not found.is_empty():
				return found
	return {}


## Wraps sibling widgets [param ids] in a new group covering their cells.
## Returns the group, or {} when they are not all in the same list.
##
## Everything inside gets the group's name in front of its id (button1 ->
## group1_button1), so duplicating the group renumbers the whole set
## (group2, group2_button1) instead of scattering new numbers.
static func group_widgets(pkg: Dictionary, page: Dictionary, ids: Array) -> Dictionary:
	if ids.is_empty():
		return {}
	var first := locate(page, ids[0])
	if first.is_empty():
		return {}
	var list: Array = first["list"]
	var members: Array[Dictionary] = []
	for w: Dictionary in list:
		if w["id"] in ids:
			members.append(w)
	if members.size() != ids.size():
		return {}
	var box := GuiGrid.cells_of(members[0])
	for w in members:
		box = box.merge(GuiGrid.cells_of(w))
	# The group spans exactly its members' cells and has no grid of its own,
	# so its inner cells line up with the outer ones and nothing moves.
	var group := new_widget(pkg, "group", box.position.x, box.position.y)
	group["cw"] = box.size.x
	group["ch"] = box.size.y
	# Every new group is channel 1: Duplicate makes 2, 3 …, "$ch" in a text
	# shows the number and scroll bank buttons read "1–8" from it.
	group["params"] = {"ch": 1}
	var at := list.find(members[0])
	for w in members:
		list.erase(w)
		w["col"] -= box.position.x
		w["row"] -= box.position.y
		group["children"].append(w)
	list.insert(mini(at, list.size()), group)
	_prefix_ids(pkg, group["id"], group["children"])
	return group


## Puts sibling widgets [param ids] into a new scroll area, with a free row
## above them (or else below) for its arrows. The area is as wide as they are,
## cut off at the edge of their grid; what sticks out is reached by scrolling.
## They keep their ids, so scripts and receive rules still find them.
## Returns the area, or {} with [param error] filled in.
static func wrap_in_scroll(pkg: Dictionary, layout: Dictionary, page: Dictionary, ids: Array,
		error: Array[String] = []) -> Dictionary:
	var first: Dictionary = locate(page, ids[0]) if not ids.is_empty() else {}
	if first.is_empty():
		error.append("Select the widgets to put into a scroll area first.")
		return {}
	var list: Array = first["list"]
	var members := list.filter(func(w: Dictionary) -> bool: return w["id"] in ids)
	if members.size() != ids.size():
		error.append("The selected widgets must be on the same grid.")
		return {}
	var span := GuiGrid.cells_of(members[0])
	for w: Dictionary in members:
		span = span.merge(GuiGrid.cells_of(w))
	var box: Dictionary = GuiGrid.layout_page(GuiTheme.of(pkg), layout, page)[
			first["parent"].get("id", "")]
	var col := clampi(span.position.x, 0, box["cols"] - 1)
	var width := clampi(span.end.x - col, 1, box["cols"] - col)
	var area := Rect2i()
	var side := ""
	for option: Array in [["top", span.position.y - 1], ["bottom", span.position.y]]:
		var cells := Rect2i(col, option[1], width, span.size.y + 1)
		if GuiGrid.fits(box, list, cells, ids):
			area = cells
			side = option[0]
			break
	if side.is_empty():
		error.append("A scroll area needs one free row above or below the selection for its arrows.")
		return {}
	var scroll := new_widget(pkg, "scroll", area.position.x, area.position.y)
	scroll["cw"] = area.size.x
	scroll["ch"] = area.size.y
	scroll["bar"] = side
	# Twice the visible width, e.g. 32 channels behind 16.
	scroll["grid"] = {"cols": mini(maxi(span.end.x - col, width * 2), GuiGrid.MAX_SCROLL_COLS)}
	var at := list.find(members[0])
	for w: Dictionary in members:
		list.erase(w)
		w["col"] -= col
		w["row"] -= span.position.y
		scroll["children"].append(w)
	list.insert(mini(at, list.size()), scroll)
	return scroll


## Renames [param widget] to [param new_id]. For a panel or group, ids
## inside that start with the old name and "_" get the new name instead
## (group1_fader1 -> ch1_fader1), so a renamed strip still duplicates as a
## set. An inner id whose new name is taken keeps its old one.
static func rename_widget(pkg: Dictionary, widget: Dictionary, new_id: String) -> void:
	var old_prefix: String = widget["id"] + "_"
	widget["id"] = new_id
	var used := _used_ids(pkg)
	walk(widget.get("children", []), func(w: Dictionary) -> void:
		var id: String = w["id"]
		if not id.begins_with(old_prefix):
			return
		var renamed := new_id + "_" + id.substr(old_prefix.length())
		if renamed.length() <= 32 and not used.has(renamed):
			used.erase(id)
			used[renamed] = true
			w["id"] = renamed)


## Puts [param prefix] and "_" in front of every id in [param widgets] (and
## inside them) that lacks it.
static func _prefix_ids(pkg: Dictionary, prefix: String, widgets: Array) -> void:
	var used := _used_ids(pkg)
	walk(widgets, func(w: Dictionary) -> void:
		var id: String = w["id"]
		if id.begins_with(prefix + "_"):
			return
		var new_id: String = prefix + "_" + id
		if used.has(new_id) or new_id.length() > 32:
			new_id = _next_free(used, prefix + "_" + w["type"])
		used[new_id] = true
		w["id"] = new_id)


## Moves widget [param id] to position [param index] of container
## [param parent_id]'s list ("" is the page). Returns the widget's id
## afterwards, or "" with [param error] filled in when it cannot go there.
##
## Within the same list only the order changes. Into another container the
## block keeps its cells when they are free there, otherwise it takes the
## nearest free cells (sized to the container's rules); moving into a panel
## or group puts the container's name in front of its id, as a drop does.
static func move_widget(pkg: Dictionary, layout: Dictionary, page: Dictionary, id: String,
		parent_id: String, index: int, error: Array[String] = []) -> String:
	var at := locate(page, id)
	if at.is_empty():
		error.append("'%s' is not on this page." % id)
		return ""
	var w: Dictionary = at["widget"]
	var inside := {}
	walk([w], func(x: Dictionary) -> void: inside[x["id"]] = true)
	if inside.has(parent_id):
		error.append("A widget cannot go inside itself.")
		return ""
	var target: Array = page["widgets"]
	if not parent_id.is_empty():
		var parent: Dictionary = locate(page, parent_id).get("widget", {})
		if not parent.has("children"):
			error.append("'%s' cannot hold other widgets." % parent_id)
			return ""
		target = parent["children"]
		if parent["type"] == "repeat" and not is_same(target, at["list"]):
			error.append("A repeat area holds one block. Put the widget inside that block instead.")
			return ""
	var source: Array = at["list"]

	if is_same(source, target):
		var from := source.find(w)
		source.remove_at(from)
		if from < index:
			index -= 1
		source.insert(clampi(index, 0, source.size()), w)
		return id

	var box: Dictionary = GuiGrid.layout_page(GuiTheme.of(pkg), layout, page)[parent_id]
	var cells := GuiGrid.cells_of(w)
	if box["strict"]:
		cells.size = GuiWidgetTypes.nearest_size(w["type"], cells.size)
	if not GuiGrid.fits(box, target, cells):
		var spot := GuiGrid.free_spot(box, target, cells.size, cells.position)
		if spot.x < 0:
			error.append("There is no room for a %dx%d block in '%s'." % [cells.size.x, cells.size.y,
					parent_id if not parent_id.is_empty() else page.get("name", "the page")])
			return ""
		cells.position = spot
	source.erase(w)
	GuiGrid.set_cells(w, cells)
	target.insert(clampi(index, 0, target.size()), w)
	if not parent_id.is_empty():
		_prefix_ids(pkg, parent_id, [w])
	return w["id"]


## Replaces container [param id] by its children, keeping them where they
## are. When the container has a grid of its own, cells are scaled to the
## outer grid, so blocks may land a little off and are shown as conflicts.
static func ungroup(page: Dictionary, id: String) -> Array:
	var at := locate(page, id)
	if at.is_empty() or not at["widget"].has("children"):
		return []
	if not at["parent"].is_empty() and at["parent"]["type"] == "repeat":
		return []  # a repeat's block stays one block
	var group: Dictionary = at["widget"]
	var list: Array = at["list"]
	var index := list.find(group)
	list.remove_at(index)
	var g: Dictionary = group.get("grid", {})
	var scale := Vector2(float(group["cw"]) / int(g.get("cols", group["cw"])),
			float(group["ch"]) / int(g.get("rows", group["ch"])))
	var shift := Vector2i(group["col"], group["row"])
	if group["type"] == "scroll":
		# Its cells are the outer ones' size; only the arrows' row goes.
		scale = Vector2.ONE
		if group.get("bar", "top") == "top":
			shift.y += 1
	var children: Array = group["children"]
	for i in children.size():
		var w: Dictionary = children[i]
		var c := GuiGrid.cells_of(w)
		var pos := (Vector2(c.position) * scale).floor()
		var end := (Vector2(c.end) * scale).ceil()
		GuiGrid.set_cells(w, Rect2i(Vector2i(pos) + shift,
				Vector2i(end - pos).max(Vector2i.ONE)))
		list.insert(index + i, w)
	return children.map(func(w: Dictionary) -> String: return w["id"])


## Copies widget [param id] (with everything inside it) into the free spot
## nearest the original's right-hand side, in [param layout].
##
## Ids are renumbered from the original's trailing number: ch1 with ch1_fader
## and ch1_mute becomes ch2 with ch2_fader and ch2_mute. Every number in
## "params" goes up by the same amount, so a strip whose scripts use $ch talks
## to the next channel without any script being touched.
static func duplicate_widget(pkg: Dictionary, layout: Dictionary, page: Dictionary,
		id: String) -> Dictionary:
	var at := locate(page, id)
	if at.is_empty():
		return {}
	var original: Dictionary = at["widget"]
	var copy: Dictionary = original.duplicate(true)
	_renumber(copy, _used_ids(pkg))

	var list: Array = at["list"]
	var box: Dictionary = GuiGrid.layout_page(GuiTheme.of(pkg), layout, page)[
			at["parent"].get("id", "")]
	var c := GuiGrid.cells_of(original)
	var spot := GuiGrid.free_spot(box, list, c.size, c.position + Vector2i(c.size.x, 0))
	# No room: put it to the right anyway; the Builder shows the conflict.
	copy["col"] = spot.x if spot.x >= 0 else c.end.x
	copy["row"] = spot.y if spot.x >= 0 else c.position.y
	list.insert(list.find(original) + 1, copy)
	return copy


## Gives [param copy] (and everything inside it) ids not in [param used], from
## the next free trailing number: ch1 with ch1_fader becomes ch2 with
## ch2_fader, and every number in its "params" goes up by the same step.
## The new ids are added to [param used].
static func _renumber(copy: Dictionary, used: Dictionary) -> void:
	var id: String = copy["id"]
	var m := RegEx.create_from_string("^(.*?)(\\d+)$").search(id)
	var stem := m.get_string(1) if m else id
	var old_n := int(m.get_string(2)) if m else 0
	var new_n := old_n + 1
	while used.has(stem + str(new_n)):
		new_n += 1
	var step := new_n - old_n

	var old_tag := stem + str(old_n) if m else id
	var new_tag := stem + str(new_n)
	# Inner ids without the tag (a "dev" repeat inside "zones") get their own
	# next number, and what starts with them follows: dev -> dev1, dev_1 ->
	# dev1_1, so a pasted block keeps readable ids, not button13.
	var renamed := {}  ## old id -> new id
	walk([copy], func(w: Dictionary) -> void:
		var old: String = w["id"]
		var new_id := old.replace(old_tag, new_tag)
		if new_id == old:
			new_id = _follow_renamed(old, renamed)
		if new_id == old or used.has(new_id):
			new_id = _next_numbered(used, old)
		if new_id.length() > 32:
			new_id = _next_free(used, w["type"])
		used[new_id] = true
		renamed[old] = new_id
		w["id"] = new_id)
	var params: Dictionary = copy.get("params", {})
	for key: String in params:
		if params[key] is float or params[key] is int:
			params[key] += step


## --- assets ------------------------------------------------------------------------
##
## An asset is a block kept in the package to put on any page later: the
## device zone area, a channel strip … "assets": [{"name", "widgets"}], the
## widgets as they were (a repeat area as its template only). Putting one on a
## page is a paste with new ids (dev -> dev1), so each placed copy is a
## control of its own.

## Keeps widgets [param ids] of [param page] as asset [param name] (an asset
## with that name is replaced). Returns its index in "assets", or -1.
static func save_asset(pkg: Dictionary, page: Dictionary, ids: Array, name: String) -> int:
	var widgets := copy_widgets(page, ids)
	if widgets.is_empty() or name.strip_edges().is_empty():
		return -1
	_collapse(widgets)
	# A list table's rows are data, filled in where it is used: an asset keeps
	# only its columns and look.
	walk(widgets, func(w: Dictionary) -> void:
		if w.get("type") == "table":
			w.erase("items"))
	var assets: Array = pkg.get_or_add("assets", [])
	var asset := {"name": name.strip_edges(), "widgets": widgets}
	for i in assets.size():
		if assets[i].get("name") == asset["name"]:
			assets[i] = asset
			return i
	assets.append(asset)
	return assets.size() - 1


## Puts asset [param index] on [param page] at its old cells when free, else
## the nearest free cells. Returns the new top-level ids, or [] with
## [param error] filled in.
static func insert_asset(pkg: Dictionary, layout: Dictionary, page: Dictionary, index: int,
		error: Array[String] = []) -> Array[String]:
	var assets: Array = pkg.get("assets", [])
	if index < 0 or index >= assets.size():
		error.append("There is no such asset.")
		return []
	return insert_widgets(pkg, layout, page, assets[index].get("widgets", []), error)


## Puts an asset's [param widgets] on [param page] as insert_asset() does;
## also for the Builder's built-in assets, which are not in the package.
static func insert_widgets(pkg: Dictionary, layout: Dictionary, page: Dictionary, widgets: Array,
		error: Array[String] = []) -> Array[String]:
	var ids := paste_widgets(pkg, layout, page, widgets, false, error)
	refresh_repeats(pkg)
	return ids


## --- copy and paste --------------------------------------------------------------
##
## Paste puts copied widgets on the page in one of two ways:
##   new ids  renumbered as Duplicate does; separate controls.
##   linked   the same ids; the same control on several pages. Its value,
##            scripts, receive rules and look are shared (see sync_linked);
##            only its cells are its own. An id is never twice on one page.

## Fields a linked copy keeps for itself; every other field is shared.
const _OWN_KEYS := ["id", "col", "row", "cw", "ch", "children"]


## Deep copies of widgets [param ids] on [param page], in page order, for
## paste_widgets.
static func copy_widgets(page: Dictionary, ids: Array) -> Array:
	var out := []
	for id: String in ids:
		var at := locate(page, id)
		if not at.is_empty():
			out.append(at["widget"].duplicate(true))
	return out


## Puts copies of [param clips] (from copy_widgets) on [param page] at their
## old cells when free there, else at the nearest free cells. Returns the new
## top-level ids, or [] with [param error] filled in.
static func paste_widgets(pkg: Dictionary, layout: Dictionary, page: Dictionary, clips: Array,
		linked: bool, error: Array[String] = []) -> Array[String]:
	var copies := []
	for clip: Dictionary in clips:
		copies.append(clip.duplicate(true))
	if linked:
		var here := {}
		walk(page.get("widgets", []), func(w: Dictionary) -> void: here[w["id"]] = true)
		var clash: Array[String] = []
		walk(copies, func(w: Dictionary) -> void:
			if here.has(w["id"]):
				clash.append(w["id"]))
		if not clash.is_empty():
			error.append("Already on this page: %s.\nA linked paste goes to another page; use Paste (Ctrl+V) for new ids here." % ", ".join(clash))
			return []
	else:
		var used := _used_ids(pkg)
		for w: Dictionary in copies:
			_renumber(w, used)

	var list: Array = page["widgets"]
	var box: Dictionary = GuiGrid.layout_page(GuiTheme.of(pkg), layout, page)[""]
	var ids: Array[String] = []
	for w: Dictionary in copies:
		var cells := GuiGrid.cells_of(w)
		if box["strict"]:
			cells.size = GuiWidgetTypes.nearest_size(w["type"], cells.size)
		if not GuiWidgetTypes.is_back(w["type"]) and not GuiGrid.fits(box, list, cells):
			var spot := GuiGrid.free_spot(box, list, cells.size, cells.position)
			# No room: keep the old cells; the Builder shows the conflict.
			if spot.x >= 0:
				cells.position = spot
		GuiGrid.set_cells(w, cells)
		list.append(w)
		ids.append(w["id"])
	if linked:
		# The copy may be older than the widget it links to: take its fields now.
		walk(copies, func(w: Dictionary) -> void:
			for p: Dictionary in layout.get("pages", []):
				var source: Dictionary = locate(p, w["id"]).get("widget", {})
				if not is_same(p, page) and not source.is_empty():
					_copy_shared(source, w)
					return)
	return ids


## Names of the other pages of [param layout] that hold widget [param id].
static func linked_pages(layout: Dictionary, page: Dictionary, id: String) -> Array[String]:
	var out: Array[String] = []
	for p: Dictionary in layout.get("pages", []):
		if not is_same(p, page) and not locate(p, id).is_empty():
			out.append(p.get("name", p.get("id", "")))
	return out


## Copies [param widget]'s shared fields (everything but _OWN_KEYS) to the
## widgets with its id on the other pages of [param layout].
static func sync_linked(layout: Dictionary, page: Dictionary, widget: Dictionary) -> void:
	for p: Dictionary in layout.get("pages", []):
		if is_same(p, page):
			continue
		var other: Dictionary = locate(p, widget["id"]).get("widget", {})
		if not other.is_empty() and not is_same(other, widget):
			_copy_shared(widget, other)


## Makes [param to]'s shared fields (all but _OWN_KEYS) equal to [param from]'s.
static func _copy_shared(from: Dictionary, to: Dictionary) -> void:
	for key: String in to.keys():
		if not key in _OWN_KEYS and not from.has(key):
			to.erase(key)
	for key: String in from:
		if not key in _OWN_KEYS:
			var v: Variant = from[key]
			to[key] = v.duplicate(true) if v is Dictionary or v is Array else v


## Renames [param widget] as rename_widget does, and every other widget with
## the same id anywhere in [param pkg] (its linked copies on other pages and
## in other layouts) the same way, inner ids included.
static func rename_everywhere(pkg: Dictionary, widget: Dictionary, new_id: String) -> void:
	var old_id: String = widget["id"]
	var others: Array[Dictionary] = []
	for layout: Dictionary in pkg.get("layouts", []):
		for page: Dictionary in layout.get("pages", []):
			var w: Dictionary = locate(page, old_id).get("widget", {})
			if not w.is_empty() and not is_same(w, widget):
				others.append(w)
	var before := _ids_of(widget)
	rename_widget(pkg, widget, new_id)
	var after := _ids_of(widget)
	var renamed := {}
	for i in before.size():
		renamed[before[i]] = after[i]
	for other: Dictionary in others:
		walk([other], func(w: Dictionary) -> void:
			w["id"] = renamed.get(w["id"], w["id"]))


static func _ids_of(widget: Dictionary) -> Array[String]:
	var out: Array[String] = []
	walk([widget], func(w: Dictionary) -> void: out.append(w["id"]))
	return out


## --- repeat areas -------------------------------------------------------------
##
## A "repeat" widget holds one block, its template, and shows "count" copies
## of it, e.g. 64 device blocks of 16 zone buttons. Each copy is the template
## with its number in the group param "param" ($dev): "start", "start" + 1 …
## Only the template is saved (for_saving) and edited; the copies are made
## again from it whenever it or the repeat's fields change, so 1024 zone
## buttons are one button in the file and in the editor.
##
## Copies go in banks of "across" x "down" blocks, banks side by side, so in
## a scroll area as wide as one bank each bank button shows the next blocks:
## across 2, down 2 puts devices 1-4 on the first screen, 5-8 on the next.
## "spaceCols", "spaceRows" leave empty cells between blocks.
## "numbering" "continue" on a repeat inside another repeat's template
## numbers on through the outer copies (zones 1-16, 17-32, 33-48 …) so each
## number is used once; "restart" (the default) starts each copy at "start".
## "bankCols" (optional) makes each bank at least that many columns wide, so a
## bank of 4 x 2 zone buttons fills a 32-column scroll page on its own.
##
## "names" (optional) is a text per copy, read as $<param>Name ($zoneName):
## "1층 로비" on zone 1's button, and so on. A copy without a name reads its
## number. Being text, it is for texts only; scripts read numbers.
##
## The template is sized to what it holds (unless it has an inner grid), so
## widening the zone button widens the zone block, the zone repeat, the
## device block around it and the device repeat in one go.
##
## Ids: the template is "<repeat id>_<start>" (dev_1, dev_1_label) and copy
## n is the same with n (dev_7, dev_7_label). Copies of a repeat inside the
## template follow: dev_7_zone_16.

const MAX_REPEAT := 1024


## --- counts that follow a setting ("countFrom") ---------------------------------
##
## A repeat area may take how many copies it shows from another widget's
## value, a setting somewhere in the project: "countFrom" is that widget's
## id (on any page), and the copies shown are "countAdd" + "countScale" x
## its value, never more than "count" (the copies the design holds) and
## never less than 0. E.g. the speaker devices follow 연결장비 > 스피커매트릭스
## (countFrom "gen_smx"), the GPI slots 16 per GPI16 card (countFrom
## "gen_gpi", countScale 16). The value is the widget's stored one
## (its "store" file, GuiSiteData), else its default. Only a page that runs
## (Play, Player) follows it; the Builder shows the whole design.

## [param page] with every repeat area that has "countFrom" cut to the copies
## its setting asks for. The page itself is left as it is: a changed copy
## is returned (the same page when nothing follows a setting).
static func with_counts(pkg: Dictionary, page: Dictionary) -> Dictionary:
	if not _has_count_from(page.get("widgets", [])):
		return page
	var out := page.duplicate(true)
	_apply_counts(pkg, out.get("widgets", []))
	return out


static func _has_count_from(list: Array) -> bool:
	for w: Dictionary in list:
		if w.get("type") in ["repeat", "scroll"] and not str(w.get("countFrom", "")).strip_edges().is_empty():
			return true
		if _has_count_from(w.get("children", [])):
			return true
	return false


## Returns true when a repeat in [param list] (or deeper) was cut.
static func _apply_counts(pkg: Dictionary, list: Array) -> bool:
	var cut := false
	for w: Dictionary in list:
		var source := str(w.get("countFrom", "")).strip_edges()
		if w.get("type") == "repeat" and not source.is_empty():
			var most := int(w.get("count", 1))
			var want := int(w.get("countAdd", 0)) + int(w.get("countScale", 1)) * roundi(setting_value(pkg, source))
			var n := clampi(want, 0, most)
			if n < most:
				cut = true
				w["count"] = n
				var kids: Array = w.get("children", [])
				# A repeat keeps its template even at 0 (then it shows nothing).
				w["children"] = kids.slice(0, maxi(1, n))
				# As wide as the copies left, in whole banks.
				var end := 1
				for k: Dictionary in w["children"]:
					end = maxi(end, int(k.get("col", 0)) + int(k.get("cw", 1)))
				var bank := int(w.get("bankCols", 0))
				if bank > 0:
					end = ceili(float(end) / bank) * bank
				w["cw"] = mini(int(w.get("cw", end)), end)
		if w.get("type") == "scroll" and str(w.get("setup", "")) == "map" and not source.is_empty():
			GuiZoneSetup.fit_map_pages(pkg, w)
		var inner_cut := _apply_counts(pkg, w.get("children", []))
		if inner_cut and w.get("type") == "scroll":
			# Its pages end with its last block now, not at the design's "cols".
			var used := 1
			for k: Dictionary in w.get("children", []):
				if not GuiWidgetTypes.is_back(k.get("type", "")) and not is_empty_repeat(k):
					used = maxi(used, int(k.get("col", 0)) + int(k.get("cw", 1)))
			var page := int(w.get("bank", 0))
			if page <= 0:
				page = maxi(1, int(w.get("cw", 1)))
			var grid: Dictionary = w.get_or_add("grid", {})
			grid["cols"] = mini(int(grid.get("cols", used)), ceili(float(used) / page) * page)
		cut = cut or inner_cut
	return cut


## The project's version ("meta.version", e.g. "1.0.3"), "" when it has none.
static func project_version(pkg: Dictionary) -> String:
	return str(pkg.get("meta", {}).get("version", "")).strip_edges()


## The project's name and version for title bars: "P-96 (V 1.0.3)", or
## the name alone without a version.
static func project_label(pkg: Dictionary) -> String:
	var project_name := str(pkg.get("meta", {}).get("name", "")).strip_edges()
	var version := project_version(pkg)
	if version.is_empty():
		return project_name
	return ("%s (V %s)" % [project_name, version]).strip_edges()


## The value of widget [param id] as the project has it now: its stored
## value (GuiSiteData, its "store"), else its "value.default", else 0.
static func setting_value(pkg: Dictionary, id: String) -> float:
	for layout: Dictionary in pkg.get("layouts", []):
		for p: Dictionary in layout.get("pages", []):
			var found := locate(p, id)
			if found.is_empty():
				continue
			var w: Dictionary = found["widget"]
			var store := str(w.get("store", "")).strip_edges()
			if not store.is_empty() and GuiSiteData.store_exists(store):
				var values: Variant = GuiSiteData.store_read(store).get("values", {})
				if values is Dictionary and (values.get(id) is float or values.get(id) is int):
					return float(values[id])
			return float(w.get("value", {}).get("default", 0))
	return 0.0


## True for a repeat area set to 0 copies: it keeps its template (so it can
## be set back) but shows nothing and takes no room, e.g. no onboard GPIs.
static func is_empty_repeat(w: Dictionary) -> bool:
	return w.get("type") == "repeat" and int(w.get("count", 1)) <= 0


## Makes the copies of every repeat area in [param pkg] again where its
## template or settings changed since the last time. Returns true when any
## copies were made, i.e. views of those pages need rebuilding.
static func refresh_repeats(pkg: Dictionary) -> bool:
	var changed := false
	for layout: Dictionary in pkg.get("layouts", []):
		for page: Dictionary in layout.get("pages", []):
			changed = _refresh_list(page.get("widgets", [])) or changed
	return changed


static func _refresh_list(list: Array) -> bool:
	var changed := false
	for w: Dictionary in list:
		if not w.has("children"):
			continue
		if w["type"] == "repeat":
			changed = _refresh_repeat(w) or changed
		else:
			changed = _refresh_list(w["children"]) or changed
	return changed


static func _refresh_repeat(w: Dictionary) -> bool:
	var kids: Array = w["children"]
	if kids.is_empty():
		return false
	var template: Dictionary = kids[0]
	# Repeats inside the template first: the copies are made from the result.
	var changed := _refresh_list([template])
	if not template.has("children"):
		# A plain block becomes a group, which can hold the copy's number.
		var group := {"id": template["id"], "type": "group", "col": 0, "row": 0,
			"cw": template.get("cw", 1), "ch": template.get("ch", 1), "params": {}}
		template["col"] = 0
		template["row"] = 0
		group["children"] = [template]
		template = group
		kids[0] = template
	var count := clampi(int(w.get("count", 1)), 1, MAX_REPEAT)
	var param := str(w.get("param", "n"))
	if not is_valid_id(param):
		param = "n"
	var start := int(w.get("start", 1))
	var across := maxi(1, int(w.get("across", count)))
	var down := maxi(1, int(w.get("down", 1)))
	var space := Vector2i(maxi(0, int(w.get("spaceCols", 0))), maxi(0, int(w.get("spaceRows", 0))))
	var bank_cols := maxi(0, int(w.get("bankCols", 0)))
	var names: Array = w.get("names", [])
	var name_key := param + "Name"

	var tag := "%s_%d" % [w["id"], start]
	_retag(template, tag)
	var params: Dictionary = template.get_or_add("params", {})
	if w.get("_param", param) != param:
		params.erase(w["_param"])  # renamed: the old name goes
		params.erase(w["_param"] + "Name")
	w["_param"] = param
	params[param] = start
	params[name_key] = _copy_name(names, 0, start)
	template["col"] = 0
	template["row"] = 0
	if not template.has("grid"):
		_fit_to_children(template)

	# The count as set (0 = none) too: going from 1 to 0 makes the same one
	# copy but must still redraw, now showing nothing.
	var source := JSON.stringify([template, count, int(w.get("count", 1)), param, start, across, down,
			space.x, space.y, names, bank_cols])
	if not changed and w.get("_src") == source and kids.size() == count:
		return false
	w["_src"] = source

	var block := cells_of_template(template)
	var per := across * down
	# A bank is "bankCols" wide when that is more than its blocks take, so each
	# bank fills a scroll page and the next bank starts on the next page.
	var stride := maxi(across * (block.x + space.x), bank_cols)
	var out := [template]
	var extent := block
	for i in range(1, count):
		var copy: Dictionary = template.duplicate(true)
		var copy_tag := "%s_%d" % [w["id"], start + i]
		walk([copy], func(x: Dictionary) -> void:
			var id: String = x["id"]
			if id == tag or id.begins_with(tag + "_"):
				x["id"] = copy_tag + id.substr(tag.length()))
		copy["params"][param] = start + i
		copy["params"][name_key] = _copy_name(names, i, start + i)
		_continue_numbers(copy, i)
		@warning_ignore("integer_division")
		var bank := i / per
		var k := i % per
		@warning_ignore("integer_division")
		var line := k / across
		var at := Vector2i(bank * stride + (k % across) * (block.x + space.x),
				line * (block.y + space.y))
		copy["col"] = at.x
		copy["row"] = at.y
		extent = extent.max(at + block)
		out.append(copy)
	if bank_cols > 0:
		@warning_ignore("integer_division")
		extent.x = maxi(extent.x, ((count - 1) / per + 1) * stride)
	w["children"] = out
	w["cw"] = extent.x
	w["ch"] = extent.y
	w.erase("grid")  # inner cells line up with the outer ones
	return true


## Repeats inside outer copy [param i] whose "numbering" is "continue" go
## on from the copies before: device 2's zones are 17-32, not 1-16 again.
## Only the numbers ($zone) move on; ids keep the number within the copy.
static func _continue_numbers(copy: Dictionary, i: int) -> void:
	walk(copy["children"], func(x: Dictionary) -> void:
		if x.get("type") != "repeat" or x.get("numbering", "restart") != "continue":
			return
		var p := str(x.get("_param", x.get("param", "n")))
		var n_start := int(x.get("start", 1))
		var shift: int = i * x["children"].size()
		var inner_names: Array = x.get("names", [])
		for k in x["children"].size():
			var params: Dictionary = x["children"][k].get_or_add("params", {})
			params[p] = n_start + shift + k
			params[p + "Name"] = _copy_name(inner_names, shift + k, n_start + shift + k))


## Copy [param i]'s name: its entry in [param names], else its number.
static func _copy_name(names: Array, i: int, number: int) -> String:
	var n := str(names[i]).strip_edges() if i < names.size() else ""
	return n if not n.is_empty() else str(number)


## Sets [param group]'s size to the cells its children cover.
static func _fit_to_children(group: Dictionary) -> void:
	var end := Vector2i.ONE
	for c: Dictionary in group.get("children", []):
		end = end.max(Vector2i(int(c.get("col", 0)) + int(c.get("cw", 1)),
				int(c.get("row", 0)) + int(c.get("ch", 1))))
	group["cw"] = end.x
	group["ch"] = end.y


static func cells_of_template(template: Dictionary) -> Vector2i:
	return Vector2i(maxi(1, int(template.get("cw", 1))), maxi(1, int(template.get("ch", 1))))


## Renames [param w] to [param tag] and everything inside it to tag_<rest>:
## ids that started with w's old id keep their rest (group1_button1 ->
## dev_1_button1), others get the tag in front.
static func _retag(w: Dictionary, tag: String) -> void:
	var old: String = w["id"]
	if old == tag:
		walk(w.get("children", []), func(x: Dictionary) -> void:
			if not (x["id"] as String).begins_with(tag + "_"):
				x["id"] = tag + "_" + x["id"])
		return
	walk([w], func(x: Dictionary) -> void:
		var id: String = x["id"]
		if id == old:
			x["id"] = tag
		elif id.begins_with(old + "_"):
			x["id"] = tag + id.substr(old.length())
		elif not id.begins_with(tag + "_"):
			x["id"] = tag + "_" + id)


## True when widget [param id] is a copy made by a repeat area, or inside
## one. Copies cannot be edited: their template can.
static func is_repeat_copy(page: Dictionary, id: String) -> bool:
	var current := id
	while true:
		var at := locate(page, current)
		if at.is_empty() or at["parent"].is_empty():
			return false
		if at["parent"]["type"] == "repeat" and (at["list"] as Array).find(at["widget"]) > 0:
			return true
		current = at["parent"]["id"]
	return false


## The blocks of [param w] that can be picked and edited: a repeat area's
## template only, every child of other containers.
static func editable_children(w: Dictionary) -> Array:
	var kids: Array = w.get("children", [])
	return kids.slice(0, 1) if w.get("type") == "repeat" else kids


## Puts the selected widgets [param ids] into a new repeat area. Several
## widgets, or one that holds nothing, are grouped first. The repeat starts
## at the block's cells, numbered by the block's first number param (else
## "n"), with 4 copies in a row; the inspector sets the rest.
## Returns the repeat, or {} with [param error] filled in.
static func make_repeat(pkg: Dictionary, page: Dictionary, ids: Array,
		error: Array[String] = []) -> Dictionary:
	if ids.is_empty():
		error.append("Select the block to repeat first, e.g. a device group.")
		return {}
	var block: Dictionary = locate(page, ids[0]).get("widget", {})
	if ids.size() > 1 or not block.has("children"):
		block = group_widgets(pkg, page, ids)
	if block.is_empty():
		error.append("The selected widgets must be on the same grid.")
		return {}
	var at := locate(page, block["id"])
	if not at["parent"].is_empty() and at["parent"]["type"] == "repeat":
		error.append("This is already the block of a repeat area: select the area to change it.")
		return {}
	var list: Array = at["list"]
	var repeat := new_widget(pkg, "repeat", block["col"], block["row"])
	var param := "n"
	for key: String in block.get("params", {}):
		if block["params"][key] is int or block["params"][key] is float:
			param = key
			repeat["start"] = int(block["params"][key])
			break
	repeat["param"] = param
	list.insert(list.find(block), repeat)
	list.erase(block)
	block["col"] = 0
	block["row"] = 0
	repeat["children"] = [block]
	_refresh_repeat(repeat)
	return repeat


## [param pkg] as it is written to a file: each repeat area keeps only its
## template, and the editor's bookkeeping is left out. A deep copy.
static func for_saving(pkg: Dictionary) -> Dictionary:
	var out := pkg.duplicate(true)
	for layout: Dictionary in out.get("layouts", []):
		for page: Dictionary in layout.get("pages", []):
			_collapse(page.get("widgets", []))
	for asset: Dictionary in out.get("assets", []):
		_collapse(asset.get("widgets", []))
	return out


static func _collapse(list: Array) -> void:
	for w: Dictionary in list:
		w.erase("_src")
		w.erase("_param")
		if not w.has("children"):
			continue
		if w["type"] == "repeat" and w["children"].size() > 1:
			w["children"] = w["children"].slice(0, 1)
		_collapse(w["children"])


## [param id] with the longest already renamed id it starts with ("dev" for
## "dev_1_zone") swapped for that one's new name; [param id] when none.
static func _follow_renamed(id: String, renamed: Dictionary) -> String:
	var best := ""
	for old: String in renamed:
		if old.length() > best.length() and id.begins_with(old + "_"):
			best = old
	return id if best.is_empty() else renamed[best] + id.substr(best.length())


## [param id] with the next free number on its end: dev -> dev1, ch3 -> ch4.
static func _next_numbered(used: Dictionary, id: String) -> String:
	var m := RegEx.create_from_string("^(.*?)(\\d+)$").search(id)
	var stem := m.get_string(1) if m else id
	var n := int(m.get_string(2)) + 1 if m else 1
	while used.has(stem + str(n)):
		n += 1
	return stem + str(n)


static func _next_free(used: Dictionary, base: String) -> String:
	var n := 1
	while used.has(base + str(n)):
		n += 1
	return base + str(n)


## Merged params of every group around widget [param id], inner groups
## winning. These become read-only script variables for that widget.
static func params_for(page: Dictionary, id: String) -> Dictionary:
	var chain: Array[Dictionary] = []
	var current := id
	while true:
		var at := locate(page, current)
		if at.is_empty() or at["parent"].is_empty():
			break
		chain.push_front(at["parent"])
		current = at["parent"]["id"]
	var params := {}
	for g in chain:
		params.merge(g.get("params", {}), true)
	return params


## [param text] with every $name found in [param params] replaced by its
## value; whole numbers print without ".0" (1, not 1.0). Names not in
## [param params] stay as written.
static func expand_params(text: String, params: Dictionary) -> String:
	if params.is_empty() or not text.contains("$"):
		return text
	var out := ""
	var last := 0
	for m in RegEx.create_from_string("\\$([A-Za-z_][A-Za-z0-9_]*)").search_all(text):
		var key := m.get_string(1)
		if not params.has(key):
			continue
		out += text.substr(last, m.get_start() - last) + param_text(params[key])
		last = m.get_end()
	return out + text.substr(last)


## A param value as it reads in a text: 1.0 -> "1", 1.5 -> "1.5".
static func param_text(v: Variant) -> String:
	if v is float and is_equal_approx(v, roundf(v)):
		return str(int(roundf(v)))
	return str(v)


## --- files -------------------------------------------------------------------

## The package in [param path], or an empty Dictionary with [param error]
## filled in when it cannot be used.
static func load_file(path: String, error: Array[String] = []) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		error.append("Cannot read %s" % path)
		return {}
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary or data.get("format") != FORMAT:
		error.append("%s is not a GUI package" % path.get_file())
		return {}
	if int(data.get("formatVersion", 0)) > FORMAT_VERSION:
		error.append("%s was made by a newer GUI Builder. Please update." % path.get_file())
		return {}
	if int(data.get("formatVersion", 0)) < 2:
		_from_pixels(data)
	normalize(data)
	return data


static func save_file(pkg: Dictionary, path: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(_whole_numbers(for_saving(pkg)), "  ", false))
	return OK


## JSON hands numbers back as floats; write 5000 rather than 5000.0.
static func _whole_numbers(v: Variant) -> Variant:
	if v is float and v == floorf(v) and absf(v) < 1e15:
		return int(v)
	if v is Dictionary:
		var out := {}
		for key: Variant in v:
			out[key] = _whole_numbers(v[key])
		return out
	if v is Array:
		return v.map(_whole_numbers)
	return v


## JSON numbers come back as floats; cells and grids are integers.
static func normalize(pkg: Dictionary) -> void:
	_lift_single_screen(pkg)
	for layout: Dictionary in pkg.get("layouts", []):
		var s: Dictionary = layout.get("screen", {})
		for key in ["width", "height"]:
			s[key] = int(s.get(key, 0))
		if not layout.has("grid"):
			layout["grid"] = GuiGrid.default_grid(s["width"], s["height"])
		_ints(layout["grid"])
		for page: Dictionary in layout.get("pages", []):
			walk(page.get("widgets", []), func(w: Dictionary) -> void:
				GuiGrid.set_cells(w, GuiGrid.cells_of(w))
				if w.has("grid"):
					_ints(w["grid"]))
	for key in ["theme", "styles"]:
		if not pkg.get(key) is Dictionary:
			pkg[key] = {}
	if pkg.has("assets") and not pkg["assets"] is Array:
		pkg.erase("assets")
	refresh_repeats(pkg)


## Early drafts had one screen and its pages at the top level.
static func _lift_single_screen(pkg: Dictionary) -> void:
	if not pkg.has("layouts") and pkg.has("pages"):
		pkg["layouts"] = [{"id": "layout1", "name": "Layout",
			"screen": pkg["screen"], "pages": pkg["pages"]}]
		pkg.erase("screen")
		pkg.erase("pages")


static func _ints(d: Dictionary) -> void:
	for key: String in d:
		if d[key] is float:
			d[key] = int(d[key])


## Format 1 placed widgets in pixels. Each layout gets a grid whose cells are
## about TARGET_PITCH wide with no gap or padding, and every widget takes the
## cells nearest its old rectangle. Overlaps that rounding creates are left
## for the Builder to show.
static func _from_pixels(pkg: Dictionary) -> void:
	_lift_single_screen(pkg)
	for layout: Dictionary in pkg.get("layouts", []):
		var s := screen_size(layout)
		var grid := GuiGrid.default_grid(s.x, s.y)
		grid["gap"] = 0
		grid["padding"] = 0
		layout["grid"] = grid
		var cell := Vector2(float(s.x) / grid["cols"], float(s.y) / grid["rows"])
		for page: Dictionary in layout.get("pages", []):
			walk(page.get("widgets", []), func(w: Dictionary) -> void:
				if w.has("col") or not w.has("x"):
					return
				var pos := (Vector2(float(w["x"]), float(w["y"])) / cell).round()
				var size := (Vector2(float(w["w"]), float(w["h"])) / cell).round().max(Vector2.ONE)
				GuiGrid.set_cells(w, Rect2i(Vector2i(pos), Vector2i(size)))
				for key in ["x", "y", "w", "h", "orientation"]:
					w.erase(key))
	pkg.erase("editor")
	pkg["formatVersion"] = FORMAT_VERSION


static func deep_copy(pkg: Dictionary) -> Dictionary:
	return pkg.duplicate(true)
