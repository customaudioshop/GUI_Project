class_name GuiTimerEdit
extends RefCounted
## The timer editor on a page: buttons with a "timer" role work together,
## without scripts, on the timer lists of the site data (GuiSiteData).
##
##   "name"      its text is the timer's 예약이름
##   "start_h", "start_m", "end_h", "end_m"
##               number buttons (input: number): 예약 시작 / 종료, hour and minute.
##               Changing the start sets the end END_AFTER (5) minutes later,
##               but not past midnight: a start after 23:54 ends at 0:00.
##               The end can then still be changed by hand.
##   "func"      an options button (타이머 / 매크로): its value picks
##               GuiSiteData.FUNCS (0 = timer, 1 = macro)
##   "source"    the 음원/MACRO: the picked option of an options button
##               (Bell-01.mp3 …), else its text; nothing picked = none
##   "group"     a toggle with a "group" number: lit = the timer plays there.
##               The lit ones make the timer's 32-bit group mask.
##   "add"       추가하기: adds the timer made from the fields above to the
##               picked weekday's list (at most MAX_TIMERS).
##   "edit"      수정하기: the picked row of the timer list becomes the
##               fields' timer.
##               After either the list is sorted by start, then end time, and
##               the timer is shown picked at its new place.
##   "delete"    개별삭제: removes the picked row only.
##   "clear_day" 요일삭제: removes every timer of the picked weekday.
##   "clear_all" 전체삭제: removes every timer of every weekday.
##   "copy"      요일복사: shows 일요일 … 토요일 as a list under the button;
##               the one picked gets a copy of the picked weekday's timers
##               (its own are replaced).
##   "save"      저장하기: writes the current timers to the file
##               (data/timers.json).
##   "load"      불러오기: reads the file again over the current timers.
##
##   "hol_month", "hol_day"  number buttons: the 공휴일 editor's date
##   "hol_add"   공휴일 추가하기: the editor's date goes in the holiday list
##               (date order, once only) and is shown picked there
##   "hol_delete" 지우기: removes the picked holiday
##
## Picking a row of a holiday list (a table with "source": "holidays") puts
## its date in the hol_month / hol_day fields.
##
## Only 저장하기 writes the file: until then 불러오기 brings back what was
## saved, e.g. after a mistaken 전체삭제.
##
## Picking a row of a timer list (a table with "source": "timers") puts that
## timer's values in the fields above: name, times, function, source, and
## the group toggles lit by its mask's bits.

## Minutes from 예약 시작 to the 예약 종료 it sets.
const END_AFTER := 5

var _view: GuiPageView
var _showing := false  ## show_entry() is filling the fields


func _init(page_view: GuiPageView) -> void:
	_view = page_view


static func role_of(view: GuiWidgetView) -> String:
	var role := str(view.data.get("timer", ""))
	return "" if role == "none" else role


## A value change of [param widget_id]: a new start time moves the end.
func changed(widget_id: String) -> void:
	var view := _view.get_view(widget_id)
	if view == null or _showing or not role_of(view) in ["start_h", "start_m"]:
		return
	var h := 0
	var m := 0
	for v: GuiWidgetView in _view.views():
		match role_of(v):
			"start_h": h = roundi(v.get_value())
			"start_m": m = roundi(v.get_value())
	# Never past midnight: a start after 23:54 ends at 0:00.
	var end := mini(h * 60 + m + END_AFTER, 24 * 60) % (24 * 60)
	for v: GuiWidgetView in _view.views():
		match role_of(v):
			"end_h": v.set_value(float(floori(end / 60.0)))
			"end_m": v.set_value(float(end % 60))


## A press on [param widget_id] ([param value]: its value with the press; a
## timer list's picked row). Returns true when it was a timer button or list.
func handle(widget_id: String, event: String, value: float) -> bool:
	var view := _view.get_view(widget_id)
	if view == null or event != "press":
		return false
	if view.data.get("type") == "table" and str(view.data.get("source", "")) == "holidays":
		var days := GuiSiteData.holidays()
		var n := roundi(value)
		if n >= 1 and n <= days.size():
			var md := GuiSiteData.holiday_date(days[n - 1])
			for v: GuiWidgetView in _view.views():
				match role_of(v):
					"hol_month": v.set_value(float(md[0]))
					"hol_day": v.set_value(float(md[1]))
		return true
	if view.data.get("type") == "table" and str(view.data.get("source", "")) == "timers":
		var list := GuiSiteData.timers(view.table_day)
		var number := roundi(value)
		if number >= 1 and number <= list.size():
			show_entry(list[number - 1])
		return true
	var list_view := _list_view()
	var day := _view.picked_weekday()
	var picked := roundi(list_view.get_value()) if list_view != null else 0
	match role_of(view):
		"add":
			add()
		"edit":
			if picked >= 1 and GuiSiteData.set_timer(day, picked, entry()) == OK:
				_view.show_timer(GuiSiteData.last_timer_number())
		"delete":
			if picked >= 1 and GuiSiteData.remove_timer(day, picked) == OK:
				_list_changed(false)
		"clear_day":
			GuiSiteData.clear_day(day)
			_list_changed(true)
		"clear_all":
			GuiSiteData.clear_timers()
			_list_changed(true)
		"hol_add":
			var md := [1, 1]
			for v: GuiWidgetView in _view.views():
				match role_of(v):
					"hol_month": md[0] = roundi(v.get_value())
					"hol_day": md[1] = roundi(v.get_value())
			var err := GuiSiteData.add_holiday(md[0], md[1])
			if err == OK:
				for t in _tables("holidays"):
					t.table_show(GuiSiteData.holiday_number())
			else:
				push_warning("Holiday %d/%d not added: %s" % [md[0], md[1], error_string(err)])
		"hol_delete":
			for t in _tables("holidays"):
				if roundi(t.get_value()) >= 1 and GuiSiteData.remove_holiday(roundi(t.get_value())) == OK:
					t.set_value(0.0)
					t.queue_redraw()
				break
		"copy":
			view.open_option_list(GuiSiteData.WEEKDAY_LABELS, -1, func(i: int) -> void:
				GuiSiteData.copy_day(day, GuiSiteData.WEEKDAYS[i]))
		"save":
			var err := GuiSiteData.save_timers()
			if err != OK:
				push_warning("Timers not saved (%s): %s" % [error_string(err), GuiSiteData.folder()])
		"load":
			GuiSiteData.load_timers()
			_list_changed(true)
		_:
			return false
	return true


## The page's tables showing [param source] ("timers", "holidays").
func _tables(source: String) -> Array[GuiWidgetView]:
	var out: Array[GuiWidgetView] = []
	for view: GuiWidgetView in _view.views():
		if view.data.get("type") == "table" and str(view.data.get("source", "")) == source:
			out.append(view)
	return out


## The page's timer list (a table with "source": "timers"), or null.
func _list_view() -> GuiWidgetView:
	for view: GuiWidgetView in _view.views():
		if view.data.get("type") == "table" and str(view.data.get("source", "")) == "timers":
			return view
	return null


## The timer lists' rows changed: they redraw with nothing picked; with
## [param to_top] they also start at the top (a new list), and so do the
## holiday lists (불러오기 brings new ones).
func _list_changed(to_top: bool) -> void:
	if to_top:
		for view in _tables("holidays"):
			view.table_reset()
	for view: GuiWidgetView in _view.views():
		if view.data.get("type") == "table" and str(view.data.get("source", "")) == "timers":
			if to_top:
				view.table_reset()
			else:
				view.set_value(0.0)
				view.queue_redraw()


## The timer the fields show now.
func entry() -> Dictionary:
	var times := {"start_h": 0, "start_m": 0, "end_h": 0, "end_m": 0}
	var e := {"name": "", "func": GuiSiteData.FUNCS[0], "source": "", "groups": 0}
	var groups: Array[int] = []
	for view: GuiWidgetView in _view.views():
		var role := role_of(view)
		match role:
			"name":
				e["name"] = view._button_text().strip_edges()
			"start_h", "start_m", "end_h", "end_m":
				times[role] = roundi(view.get_value())
			"func":
				e["func"] = GuiSiteData.FUNCS[clampi(roundi(view.get_value()), 0, GuiSiteData.FUNCS.size() - 1)]
			"source":
				if view.is_cycle():
					e["source"] = view.picked_option()  # "" while none is picked
				else:
					# Its own text is the "nothing chosen" label (차임파일).
					var shown := view._button_text().strip_edges()
					e["source"] = "" if shown == view.expand(str(view.data.get("style", {}).get("text", ""))) else shown
			"group":
				var n := int(view.data.get("group", 0))
				if n > 0 and view.get_value() > 0.5:
					groups.append(n)
	e["start"] = "%02d:%02d" % [times["start_h"], times["start_m"]]
	e["end"] = "%02d:%02d" % [times["end_h"], times["end_m"]]
	e["groups"] = GuiSiteData.mask_of(groups)
	return e


## Puts timer [param e] in the fields. Each field changes as if set by hand
## (a "change"), so hosts keep the values across page switches.
func show_entry(e: Dictionary) -> void:
	var start := str(e.get("start", "00:00")).split(":")
	var end := str(e.get("end", "00:00")).split(":")
	var times := {
		"start_h": start[0], "start_m": start[1] if start.size() > 1 else "0",
		"end_h": end[0], "end_m": end[1] if end.size() > 1 else "0",
	}
	var mask := int(e.get("groups", 0))
	_showing = true  # the timer's own end time stays
	for view: GuiWidgetView in _view.views():
		var role := role_of(view)
		match role:
			"name":
				if view.is_text_input():
					view.set_text_value(str(e.get("name", "")))
				else:
					var n := str(e.get("name", ""))
					if n.is_empty():
						view.overrides.erase("text")
					else:
						view.overrides["text"] = n
					view.queue_redraw()
			"start_h", "start_m", "end_h", "end_m":
				view.set_value(float(str(times[role]).to_int()))
			"func":
				view.set_value(float(maxi(0, GuiSiteData.FUNCS.find(str(e.get("func", ""))))))
			"source":
				if view.is_cycle():
					# Not one of the options (or none): nothing picked.
					view.set_value(float(view.options().find(str(e.get("source", "")))))
			"group":
				var g := int(view.data.get("group", 0))
				var on := g >= 1 and g <= GuiSiteData.GROUP_BITS and mask & (1 << (g - 1)) != 0
				view.set_value(1.0 if on else 0.0)
	_showing = false


## 추가하기: the fields' timer goes at the end of the picked weekday's list.
func add() -> Error:
	var day := _view.picked_weekday()
	var err := GuiSiteData.add_timer(day, entry())
	if err == ERR_OUT_OF_MEMORY:
		push_warning("%s: already %d timers, no more can be added" % [day, GuiSiteData.MAX_TIMERS])
	elif err == OK:
		_view.show_timer(GuiSiteData.last_timer_number())
	return err
