class_name GuiRemoteEdit
extends RefCounted
## The remote editor on a page: widgets with a "remote" role work together,
## without scripts, on the remotes of the site data (GuiSiteData,
## data/remotes.json). What each remote button does is set by dragging.
##
##   "item"      a palette button: what it puts on a remote, its
##               "remoteItem": "group:3", "zone:12", "func:1" … "func:8",
##               "macro:5" ($params work: "group:$grp" in a repeat). Dragged
##               onto an empty slot, the slot does that. A group item shows
##               the group's name, a zone item the zone's name (when it
##               has one), a macro item the macro's title.
##   "slot"      the remote's buttons on the page shown: the Nth of them, in
##               page order, is slot N. A set slot looks like its palette
##               button (colours, text); an empty one keeps its own look.
##               Dragged onto an empty slot it moves there; dropped outside
##               every slot it is taken off. Dropped on a set slot, nothing.
##   "id_prev", "id_next"     ▲ ▼: the remote before / after (A, B, 1 … 4)
##   "id_name"   shows the remote's name
##   "page_prev", "page_next" ◀ ▶: the remote's page before / after (1 … 4)
##   "page_name" shows the page number
##   "sleep"     an options button: the remote's sleep time. Each option's
##               number is its minutes ("10분" = 10; "없음" = 0).
##   "save"      writes the remotes to data/remotes.json; with "storeAuto"
##               every change is written at once
##   "load"      reads the file again over the current remotes
##
## The remote and page shown stay across page switches (setup_state).

var _view: GuiPageView
var _state: Dictionary
var _drag := {}


func _init(page_view: GuiPageView, setup_state: Dictionary) -> void:
	_view = page_view
	_state = setup_state.get_or_add("remote", {})


static func role_of(view: GuiWidgetView) -> String:
	var role := str(view.data.get("remote", ""))
	return "" if role == "none" else role


func _with(role: String) -> Array[GuiWidgetView]:
	var out: Array[GuiWidgetView] = []
	for v: GuiWidgetView in _view.views():
		if role_of(v) == role:
			out.append(v)
	return out


func _present() -> bool:
	for v: GuiWidgetView in _view.views():
		if not role_of(v).is_empty():
			return true
	return false


## The remote shown ("A" …) and its page (0-based).
func remote_id() -> String:
	var ids := GuiSiteData.REMOTE_IDS
	return ids[clampi(int(_state.get("id", 0)), 0, ids.size() - 1)]


func page() -> int:
	return clampi(int(_state.get("page", 0)), 0, GuiSiteData.REMOTE_PAGES - 1)


## A palette button's code: its "remoteItem" with the $params put in.
static func item_code(view: GuiWidgetView) -> int:
	return GuiSiteData.remote_code(view.expand(str(view.data.get("remoteItem", ""))))


## The page was built (interactive): palette buttons and slots can be
## dragged, and everything shows the remote.
func start() -> void:
	if not _present():
		return
	for v: GuiWidgetView in _view.views():
		if role_of(v) in ["item", "slot"]:
			v.set_drag_forwarding(_drag_data.bind(v), _can_drop.bind(v), _drop.bind(v))
	refresh()


## Everything shows the remote and page now picked.
func refresh() -> void:
	if not _present():
		return
	for v in _with("item"):
		# Groups, zones and macros show their names (groups.json, zones.json,
		# macro titles).
		var code := item_code(v)
		match GuiSiteData.remote_kind(code):
			"group":
				v.overrides["text"] = GuiSiteData.group_label(code - GuiSiteData.REMOTE_KINDS["group"])
			"zone":
				var zone_name := GuiSiteData.zone_name(code - GuiSiteData.REMOTE_KINDS["zone"])
				if zone_name.is_empty():
					v.overrides.erase("text")
				else:
					v.overrides["text"] = zone_name
			"macro":
				v.overrides["text"] = GuiSiteData.macro_label(code - GuiSiteData.REMOTE_KINDS["macro"])
		v.queue_redraw()
	var slots := _with("slot")
	for i in slots.size():
		_show_slot(slots[i], GuiSiteData.remote_slot(remote_id(), page(), i))
	for v in _with("id_name"):
		v.overrides["text"] = remote_id()
		v.queue_redraw()
	for v in _with("page_name"):
		v.overrides["text"] = str(page() + 1)
		v.queue_redraw()
	var minutes := GuiSiteData.remote_sleep(remote_id())
	for v in _with("sleep"):
		var opts := v.options()
		var at := 0
		for i in opts.size():
			if str(opts[i]).to_int() == minutes:
				at = i
		v.set_value_silently(float(at))


## Style keys a set slot takes from its palette button.
const _LOOK := ["background", "color", "textColor", "fontSize", "fontWeight", "look", "radius",
		"icon", "iconColor", "textOutline", "textOutlineColor"]


## Slot [param v] showing [param code]: like the palette button of that
## code, or its own look and the item's name when the page has none.
func _show_slot(v: GuiWidgetView, code: int) -> void:
	for key in _LOOK:
		v.overrides.erase(key)
	v.overrides.erase("text")
	if code != 0:
		var source := _source(code)
		if source != null:
			for key in _LOOK:
				var value: Variant = source.overrides.get(key, source.data.get("style", {}).get(key))
				if value != null:
					v.overrides[key] = value
			v.overrides["text"] = source._button_text()
		else:
			v.overrides["text"] = _name(code)
	v.queue_redraw()


func _source(code: int) -> GuiWidgetView:
	for v in _with("item"):
		if item_code(v) == code:
			return v
	return null


static func _name(code: int) -> String:
	var kind := GuiSiteData.remote_kind(code)
	var n: int = code - int(GuiSiteData.REMOTE_KINDS.get(kind, 0))
	match kind:
		"group": return GuiSiteData.group_label(n)
		"zone": return GuiSiteData.zone_label(n)
		"func": return "FUNC %d" % n
		"macro": return GuiSiteData.macro_label(n)
	return ""


## A press on [param widget_id]. Returns true when it was one of the editor's.
func handle(widget_id: String) -> bool:
	var view := _view.get_view(widget_id)
	if view == null:
		return false
	match role_of(view):
		"id_prev":
			_state["id"] = maxi(0, int(_state.get("id", 0)) - 1)
		"id_next":
			_state["id"] = mini(GuiSiteData.REMOTE_IDS.size() - 1, int(_state.get("id", 0)) + 1)
		"page_prev":
			_state["page"] = maxi(0, page() - 1)
		"page_next":
			_state["page"] = mini(GuiSiteData.REMOTE_PAGES - 1, page() + 1)
		"save":
			var err := GuiSiteData.save_remotes()
			if err != OK:
				push_warning("Remotes not saved (%s): %s" % [error_string(err), GuiSiteData.folder()])
		"load":
			GuiSiteData.load_remotes()
		_:
			return false
	refresh()
	return true


## A value change of [param widget_id]: a sleep time picked.
func changed(widget_id: String) -> void:
	var view := _view.get_view(widget_id)
	if view == null or role_of(view) != "sleep":
		return
	var minutes := view.picked_option().to_int()
	if minutes != GuiSiteData.remote_sleep(remote_id()):
		GuiSiteData.set_remote_sleep(remote_id(), minutes)
		_autosave()


func _autosave() -> void:
	for v in _with("save"):
		if bool(v.data.get("storeAuto", false)):
			var err := GuiSiteData.save_remotes()
			if err != OK:
				push_warning("Remotes not saved (%s): %s" % [error_string(err), GuiSiteData.folder()])
			return


## --- dragging ---------------------------------------------------------------------

func _drag_data(at: Vector2, v: GuiWidgetView) -> Variant:
	var code := 0
	var from := -1
	match role_of(v):
		"item":
			code = item_code(v)
		"slot":
			from = _with("slot").find(v)
			code = GuiSiteData.remote_slot(remote_id(), page(), from)
	if code == 0:
		return null
	_drag = {"remote_code": code, "from": from}
	v.set_drag_preview(_preview(v, at))
	if from >= 0:
		v.modulate.a = 0.3  # it is leaving its place
	return _drag


## A see-through picture of the button under the pointer while it is
## dragged: a snapshot of how it looks now (colours, text, icon).
func _preview(v: GuiWidgetView, grab: Vector2) -> Control:
	var scale := v.get_global_transform().get_scale()
	var holder := Control.new()
	var picture := TextureRect.new()
	var screen := v.get_viewport().get_texture().get_image()
	var rect := Rect2i(v.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, v.size))
	rect = rect.intersection(Rect2i(Vector2i.ZERO, screen.get_size()))
	if rect.has_area():
		picture.texture = ImageTexture.create_from_image(screen.get_region(rect))
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.size = v.size * scale
	picture.position = -grab * scale
	picture.modulate.a = 0.8
	holder.add_child(picture)
	return holder


func _can_drop(_at: Vector2, data: Variant, target: GuiWidgetView) -> bool:
	if not data is Dictionary or not data.has("remote_code") or role_of(target) != "slot":
		return false
	var t := _with("slot").find(target)
	return t == data["from"] or GuiSiteData.remote_slot(remote_id(), page(), t) == 0


func _drop(at: Vector2, data: Variant, target: GuiWidgetView) -> void:
	if not _can_drop(at, data, target):
		return
	var t := _with("slot").find(target)
	if data["from"] >= 0:
		GuiSiteData.set_remote_slot(remote_id(), page(), data["from"], 0)
	GuiSiteData.set_remote_slot(remote_id(), page(), t, data["remote_code"])
	_drag["dropped"] = true
	refresh()
	_autosave()


## A drag ended. A slot dropped outside every slot is taken off; dropped
## on a set slot, it stays.
func drag_ended() -> void:
	var was := _drag
	_drag = {}
	if was.is_empty():
		return
	var slots := _with("slot")
	if was["from"] >= 0 and was["from"] < slots.size():
		slots[was["from"]].modulate.a = 1.0
	if was.get("dropped", false) or was["from"] < 0:
		return
	for s in slots:
		if s.visible and s.get_global_rect().has_point(s.get_global_mouse_position()):
			return  # on a slot that was taken: nothing changes
	GuiSiteData.set_remote_slot(remote_id(), page(), was["from"], 0)
	refresh()
	_autosave()
