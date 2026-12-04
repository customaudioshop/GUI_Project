class_name GuiSiteData
extends RefCounted
## The installation's own data (names and parameters of groups, zones …),
## kept apart from the GUI package: one GUI design serves many sites, and
## this is what changes per site and goes to and from the device.
##
## Files are JSON in the "data" folder beside the package
## (GuiAssets.base_dir/data), one file per kind:
##
##   groups.json  {"version": 1, "groups": {"<number>": {"name": "로비"}}}
##
## Entries are keyed by number as text, so a missing number is simply not
## there and new parameters can be added to an entry without breaking old
## files. Every read and write of these files goes through this class.
##
##   timers.json  the timer lists, one per weekday (see "timers" below)
##
## Rough frame: groups and timers, for now. Zones and outputs follow.

const VERSION := 1

## Cache: kind -> its file's Dictionary, read once per data folder.
static var _loaded := {}
static var _loaded_dir := ""


## The data folder, "" when no package is open (nothing is then saved).
static func folder() -> String:
	return "" if GuiAssets.base_dir.is_empty() else GuiAssets.base_dir.path_join("data")


static func _file(kind: String) -> String:
	return folder().path_join(kind + ".json")


## The whole file of [param kind] ({"version", kind: {...}}), read once.
static func _data(kind: String) -> Dictionary:
	if _loaded_dir != folder():
		_loaded.clear()
		_loaded_dir = folder()
	if not _loaded.has(kind):
		var d: Dictionary = {}
		if not folder().is_empty() and FileAccess.file_exists(_file(kind)):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_file(kind)))
			if parsed is Dictionary:
				d = parsed
		if not d.get(kind) is Dictionary:
			d[kind] = {}
		_loaded[kind] = d
	return _loaded[kind]


## Writes [param kind] to its file: first to a temporary file, then moved
## over the old one, so a crash while saving never leaves half a file.
static func save(kind: String) -> Error:
	if folder().is_empty():
		return ERR_UNCONFIGURED
	var err := DirAccess.make_dir_recursive_absolute(folder())
	if err != OK:
		return err
	var d := _data(kind)
	d["version"] = VERSION
	var tmp := _file(kind) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(d, "  ", false) + "\n")
	f.close()
	return DirAccess.rename_absolute(tmp, _file(kind))


## Forgets what was read, so the next read comes from the files again.
static func reload() -> void:
	_loaded.clear()


## --- timers -------------------------------------------------------------------
##
##   timers.json  {"version": 1, "timers": {"sun": [entry, …], … "sat": [...]}}
##   entry        {"name": "방송예약이름", "start": "09:00", "end": "09:05",
##                 "func": "timer", "source": "bell-02.mp3", "groups": 3}
##
## A weekday's list is in 순번 order (1 = first). "groups" is a 32-bit mask
## of the groups the timer plays in: bit 0 = GRP 1 … bit 31 = GRP 32. Only
## the numbers are kept; the names shown come from groups.json when drawn,
## so renaming a group renames it in every timer.
##
## Timers are edited in memory (the current state): adding, changing and
## removing do not write the file. save_timers() writes it (저장하기) and
## load_timers() reads it back over the current state (불러오기), so what
## was changed since the last save can be thrown away.

## Timers changed since they were last saved or loaded.
static var _timers_dirty := false
## Where the timer last added or changed ended up after sorting (1-based).
static var _last_number := 0

const WEEKDAYS := ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
const WEEKDAY_LABELS := ["일요일", "월요일", "화요일", "수요일", "목요일", "금요일", "토요일"]
const MAX_TIMERS := 100   ## per weekday
const GROUP_BITS := 32
## The "func" codes in the order the 사용기능 button steps through them, and
## how each is shown.
const FUNCS := ["timer", "macro"]
const FUNC_LABELS := {"timer": "타이머", "macro": "매크로"}


## Weekday [param day]'s timers ("sun" … "sat"), at most MAX_TIMERS.
static func timers(day: String) -> Array:
	var list: Variant = _data("timers")["timers"].get(day, [])
	return (list as Array).slice(0, MAX_TIMERS) if list is Array else []


## Adds a timer to [param day]'s list, which is then sorted (see
## _sort_day); last_timer_number() says where it went. Refused
## (ERR_OUT_OF_MEMORY) when the day already has MAX_TIMERS.
static func add_timer(day: String, entry: Dictionary) -> Error:
	if not day in WEEKDAYS:
		return ERR_INVALID_PARAMETER
	var all: Dictionary = _data("timers")["timers"]
	var list: Array = all.get_or_add(day, [])
	if list.size() >= MAX_TIMERS:
		return ERR_OUT_OF_MEMORY
	var copy := entry.duplicate(true)
	list.append(copy)
	_last_number = _sort_day(list, copy)
	_timers_dirty = true
	return OK


## Replaces timer [param number] (1-based) of [param day]; the list is then
## sorted and last_timer_number() says where the timer went.
static func set_timer(day: String, number: int, entry: Dictionary) -> Error:
	var list: Array = _data("timers")["timers"].get(day, [])
	if number < 1 or number > list.size():
		return ERR_INVALID_PARAMETER
	var copy := entry.duplicate(true)
	list[number - 1] = copy
	_last_number = _sort_day(list, copy)
	_timers_dirty = true
	return OK


## The number (1-based) of the timer last added or changed, after sorting.
static func last_timer_number() -> int:
	return _last_number


## Sorts a weekday's [param list] in place by start time, then end time;
## timers alike in both keep their order. Returns the new number (1-based)
## of [param entry], the very Dictionary, or 0.
static func _sort_day(list: Array, entry: Dictionary) -> int:
	var keyed: Array = []
	for i in list.size():
		keyed.append([str(list[i].get("start", "")), str(list[i].get("end", "")), i, list[i]])
	keyed.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0] < b[0]
		if a[1] != b[1]:
			return a[1] < b[1]
		return a[2] < b[2])
	var found := 0
	for i in keyed.size():
		list[i] = keyed[i][3]
		if is_same(list[i], entry):
			found = i + 1
	return found


## Removes timer [param number] (1-based) of [param day]; the ones after it
## move up one.
static func remove_timer(day: String, number: int) -> Error:
	var list: Array = _data("timers")["timers"].get(day, [])
	if number < 1 or number > list.size():
		return ERR_INVALID_PARAMETER
	list.remove_at(number - 1)
	_timers_dirty = true
	return OK


## 요일삭제: removes every timer of [param day].
static func clear_day(day: String) -> void:
	_data("timers")["timers"].erase(day)
	_timers_dirty = true


## 요일복사: weekday [param to]'s timers become a copy of [param from]'s
## (what [param to] had is replaced). Copying a day onto itself does nothing.
static func copy_day(from: String, to: String) -> Error:
	if not from in WEEKDAYS or not to in WEEKDAYS:
		return ERR_INVALID_PARAMETER
	if from == to:
		return OK
	var all: Dictionary = _data("timers")["timers"]
	var list: Array = all.get(from, []).duplicate(true)
	if list.is_empty():
		all.erase(to)
	else:
		all[to] = list
	_timers_dirty = true
	return OK


## 전체삭제: removes every timer of every weekday (the holidays stay).
static func clear_timers() -> void:
	_data("timers")["timers"].clear()
	_timers_dirty = true


## --- holidays (공휴일), kept in timers.json with the timers ----------------------
##
##   "holidays": ["01-01", "03-01", …]   month-day, sorted
##
## Edited in memory like the timers: 저장하기 / 불러오기 save and load both.

const MAX_HOLIDAYS := 100
## Days in each month; February counts 29 so 2/29 can be a holiday.
const MONTH_DAYS := [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
## Where the holiday last added is in the sorted list (1-based).
static var _last_holiday := 0


static func _holiday_list() -> Array:
	var d := _data("timers")
	if not d.get("holidays") is Array:
		d["holidays"] = []
	return d["holidays"]


## The holidays as "MM-DD", in date order.
static func holidays() -> Array:
	return _holiday_list().slice(0, MAX_HOLIDAYS)


## Adds month [param month] day [param day] and sorts; a date already there
## is not added twice. holiday_number() then says where it is. Refused when
## the date does not exist (ERR_INVALID_PARAMETER) or the list is full
## (ERR_OUT_OF_MEMORY).
static func add_holiday(month: int, day: int) -> Error:
	if month < 1 or month > 12 or day < 1 or day > MONTH_DAYS[month - 1]:
		return ERR_INVALID_PARAMETER
	var list := _holiday_list()
	var key := "%02d-%02d" % [month, day]
	if not key in list:
		if list.size() >= MAX_HOLIDAYS:
			return ERR_OUT_OF_MEMORY
		list.append(key)
		list.sort()
		_timers_dirty = true
	_last_holiday = list.find(key) + 1
	return OK


## The number (1-based) of the holiday last added.
static func holiday_number() -> int:
	return _last_holiday


## Removes holiday [param number] (1-based).
static func remove_holiday(number: int) -> Error:
	var list := _holiday_list()
	if number < 1 or number > list.size():
		return ERR_INVALID_PARAMETER
	list.remove_at(number - 1)
	_timers_dirty = true
	return OK


## [month, day] of "MM-DD".
static func holiday_date(key: String) -> Array[int]:
	var parts := key.split("-")
	return [parts[0].to_int(), parts[1].to_int() if parts.size() > 1 else 1]


## The list table's cells for holiday [param key], number [param number].
static func holiday_cells(key: String, number: int) -> PackedStringArray:
	var md := holiday_date(key)
	return PackedStringArray([str(number), "%d월 %d일" % [md[0], md[1]]])


## 저장하기: writes the current timers to data/timers.json.
static func save_timers() -> Error:
	var err := save("timers")
	if err == OK:
		_timers_dirty = false
	return err


## 불러오기: reads data/timers.json again; what was not saved is gone. A
## missing file gives no timers.
static func load_timers() -> void:
	_data("timers")  # the data folder may have changed: let _data notice
	_loaded.erase("timers")
	_timers_dirty = false


## Whether the timers changed since they were last saved or loaded.
static func timers_dirty() -> bool:
	return _timers_dirty


## The list table's cells for [param entry], timer [param number] of its day:
## 순번, 예약이름, 예약시간, 예약종료, 사용기능, 음원/MACRO, 지역설정.
static func timer_cells(entry: Dictionary, number: int) -> PackedStringArray:
	var func_code := str(entry.get("func", ""))
	return PackedStringArray([
		str(number),
		str(entry.get("name", "")),
		_time_text(entry.get("start", "")),
		_time_text(entry.get("end", "")),
		str(FUNC_LABELS.get(func_code, func_code)),
		str(entry.get("source", "")),
		groups_text(int(entry.get("groups", 0))),
	])


## "09:00" -> "09 : 00", as the list shows times.
static func _time_text(t: Variant) -> String:
	return str(t).replace(":", " : ")


## --- group bit masks -------------------------------------------------------------

## The mask with the bits of group numbers [param groups] (1 … 32) set.
static func mask_of(groups: Array) -> int:
	var mask := 0
	for g: Variant in groups:
		var n := int(g)
		if n >= 1 and n <= GROUP_BITS:
			mask |= 1 << (n - 1)
	return mask


## The group numbers whose bits are set in [param mask], lowest first.
static func groups_of(mask: int) -> Array[int]:
	var out: Array[int] = []
	for bit in GROUP_BITS:
		if mask & (1 << bit):
			out.append(bit + 1)
	return out


## Group [param number] as shown: its name, else "GRP <number>".
static func group_label(number: int) -> String:
	var n := group_name(number)
	return n if not n.is_empty() else "GRP %d" % number


## The groups of [param mask] by their current names: "1층,2층".
static func groups_text(mask: int) -> String:
	return ",".join(groups_of(mask).map(func(n: int) -> String: return group_label(n)))


## --- groups -------------------------------------------------------------------

## Group [param number]'s name, "" when it has none.
static func group_name(number: int) -> String:
	return str(_data("groups")["groups"].get(str(number), {}).get("name", ""))


## Names group [param number] and saves; an empty name removes it.
static func set_group_name(number: int, group_name_text: String) -> Error:
	var groups: Dictionary = _data("groups")["groups"]
	var key := str(number)
	var entry: Dictionary = groups.get(key, {})
	var text := group_name_text.strip_edges()
	if text.is_empty():
		entry.erase("name")
	else:
		entry["name"] = text
	if entry.is_empty():
		groups.erase(key)
	else:
		groups[key] = entry
	return save("groups")
