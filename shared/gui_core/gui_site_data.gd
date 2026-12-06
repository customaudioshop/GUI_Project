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
##   zones.json   {"version": 1, "zones": {"<number>": {"name": "로비 천장"}}}
##   outputs.json {"version": 1, "outputs": {"<number>": {"name": "1층 앰프"}}}
##   accounts.json  login ids and password hashes (see "accounts" below)
##
## Entries are keyed by number as text, so a missing number is simply not
## there and new parameters can be added to an entry without breaking old
## files. Every read and write of these files goes through this class.
##
##   timers.json  the timer lists, one per weekday (see "timers" below)
##   <store>.json the stored settings of a page (see "stored page settings")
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


## --- stored page settings -----------------------------------------------------
##
##   <name>.json  {"version": 1, "<name>": {"values": {id: value},
##                 "texts": {id: text}, "engaged": {id: one-of button id}}}
##
## Widgets with the same "store" name are saved together (e.g. every setting
## of the 화재/매크로 page as data/fire_macro.json). Keyed by widget id.

## A store name made safe as a file name ("" when nothing is left).
static func store_kind(store_name: String) -> String:
	var out := ""
	for c in store_name.strip_edges():
		out += c if c.is_valid_identifier() or c.is_valid_int() or c in "-" else "_"
	return out


## Whether store [param store_name] has been saved.
static func store_exists(store_name: String) -> bool:
	var kind := store_kind(store_name)
	return not kind.is_empty() and not folder().is_empty() and FileAccess.file_exists(_file(kind))


## What was saved as [param store_name], read from the file again.
static func store_read(store_name: String) -> Dictionary:
	var kind := store_kind(store_name)
	if kind.is_empty():
		return {}
	_loaded.erase(kind)
	return _data(kind)[kind]


## Saves [param content] as [param store_name].
static func store_write(store_name: String, content: Dictionary) -> Error:
	var kind := store_kind(store_name)
	if kind.is_empty():
		return ERR_INVALID_PARAMETER
	_data(kind)[kind] = content
	return save(kind)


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
	return _name("groups", number)


## Names group [param number] and saves; an empty name removes it.
static func set_group_name(number: int, group_name_text: String) -> Error:
	return _set_name("groups", number, group_name_text)


## The name of entry [param number] in [param kind] (groups, zones, outputs).
static func _name(kind: String, number: int) -> String:
	return str(_data(kind)[kind].get(str(number), {}).get("name", ""))


## Names entry [param number] of [param kind] and saves the file at once;
## an empty name removes it.
static func _set_name(kind: String, number: int, text_in: String) -> Error:
	var all: Dictionary = _data(kind)[kind]
	var key := str(number)
	var entry: Dictionary = all.get(key, {})
	var text := text_in.strip_edges()
	if text.is_empty():
		entry.erase("name")
	else:
		entry["name"] = text
	if entry.is_empty():
		all.erase(key)
	else:
		all[key] = entry
	return save(kind)


## --- zone names ---------------------------------------------------------------
##
##   zones.json  {"version": 1, "zones": {"<number>": {"name": "로비 천장"}}}
##
## Only the names for now; the rest of a zone (output, groups, map place)
## is still in the package's "zones".

## Zone [param number]'s name, "" when it has none.
static func zone_name(number: int) -> String:
	return _name("zones", number)


## Zone [param number] as shown: its name, else "ZONE <number>".
static func zone_label(number: int) -> String:
	var n := zone_name(number)
	return n if not n.is_empty() else "ZONE %d" % number


## Names zone [param number] and saves; an empty name removes it.
static func set_zone_name(number: int, zone_name_text: String) -> Error:
	return _set_name("zones", number, zone_name_text)


## --- output names -------------------------------------------------------------
##
##   outputs.json  {"version": 1, "outputs": {"<number>": {"name": "1층 앰프"}}}
##
## The output (CH) names; the outputs' colours are still in the package.

## Output [param number]'s name, "" when it has none.
static func output_name(number: int) -> String:
	return _name("outputs", number)


## Names output [param number] and saves; an empty name removes it.
static func set_output_name(number: int, output_name_text: String) -> Error:
	return _set_name("outputs", number, output_name_text)


## --- input names --------------------------------------------------------------
##
##   inputs.json  {"version": 1, "inputs": {"<channel>": {"name": "MIC 1",
##                 "icon": "icons/icon_03.png"}}}
##
## The names of the input channels (channel strips), by their unique number.

## Input channel [param number]'s name, "" when it has none.
static func input_name(number: int) -> String:
	return _name("inputs", number)


## Names input channel [param number] and saves; an empty name removes it.
static func set_input_name(number: int, input_name_text: String) -> Error:
	return _set_name("inputs", number, input_name_text)


## Input channel [param number]'s own icon picture (a path), "" when none.
static func input_icon(number: int) -> String:
	return str(_data("inputs")["inputs"].get(str(number), {}).get("icon", ""))


## Gives input channel [param number] the icon picture [param path] and
## saves; an empty path removes it.
static func set_input_icon(number: int, path: String) -> Error:
	var all: Dictionary = _data("inputs")["inputs"]
	var entry: Dictionary = all.get(str(number), {})
	if path.is_empty():
		entry.erase("icon")
	else:
		entry["icon"] = path
	if entry.is_empty():
		all.erase(str(number))
	else:
		all[str(number)] = entry
	return save("inputs")


## --- accounts -----------------------------------------------------------------
##
##   accounts.json  {"version": 1, "accounts": {"<slot>": {"id": "kim",
##                   "pw": "pbkdf2$10000$<salt>$<hash>"}}}
##
## Login accounts by slot (1 = the first row of the account table). A
## password is never kept as text: only a salted PBKDF2-HMAC-SHA256 hash
## of it ("pbkdf2$<rounds>$<salt base64>$<hash base64>").

const PW_ROUNDS := 10000


## Slot [param slot]'s login id, "" when it has none.
static func account_id(slot: int) -> String:
	return str(_data("accounts")["accounts"].get(str(slot), {}).get("id", ""))


static func account_has_pw(slot: int) -> bool:
	return not str(_data("accounts")["accounts"].get(str(slot), {}).get("pw", "")).is_empty()


## Sets slot [param slot]'s id and saves. "" when done, else why not (in
## words for the user): another slot has it already.
static func set_account_id(slot: int, id: String) -> String:
	var all: Dictionary = _data("accounts")["accounts"]
	for key: String in all:
		if key != str(slot) and str(all[key].get("id", "")).to_lower() == id.to_lower():
			return "이미 사용 중인 아이디입니다."
	all.get_or_add(str(slot), {})["id"] = id
	return "" if save("accounts") == OK else "저장에 실패했습니다."


## Sets slot [param slot]'s password (kept as a hash) and saves.
static func set_account_pw(slot: int, pw: String) -> String:
	_data("accounts")["accounts"].get_or_add(str(slot), {})["pw"] = password_hash(pw)
	return "" if save("accounts") == OK else "저장에 실패했습니다."


## True when some slot has both an id and a password (someone can log in).
static func any_account() -> bool:
	var all: Dictionary = _data("accounts")["accounts"]
	for key: String in all:
		if not str(all[key].get("id", "")).is_empty() and not str(all[key].get("pw", "")).is_empty():
			return true
	return false


## The slot whose id and password these are, 0 when none (for a login).
static func account_check(id: String, pw: String) -> int:
	var all: Dictionary = _data("accounts")["accounts"]
	for key: String in all:
		if str(all[key].get("id", "")) == id and password_matches(pw, str(all[key].get("pw", ""))):
			return int(key)
	return 0


## "pbkdf2$rounds$salt$hash" of [param pw] with a new random salt.
static func password_hash(pw: String, rounds := PW_ROUNDS) -> String:
	var salt := Crypto.new().generate_random_bytes(16)
	return "pbkdf2$%d$%s$%s" % [rounds, Marshalls.raw_to_base64(salt),
			Marshalls.raw_to_base64(_pbkdf2(pw.to_utf8_buffer(), salt, rounds))]


static func password_matches(pw: String, stored: String) -> bool:
	var parts := stored.split("$")
	if parts.size() != 4 or parts[0] != "pbkdf2" or not parts[1].is_valid_int():
		return false
	var want := Marshalls.base64_to_raw(parts[3])
	var got := _pbkdf2(pw.to_utf8_buffer(), Marshalls.base64_to_raw(parts[2]), clampi(parts[1].to_int(), 1, 1000000))
	# Compared in full, not stopping at the first difference.
	var diff := want.size() ^ got.size()
	for i in mini(want.size(), got.size()):
		diff |= want[i] ^ got[i]
	return diff == 0


## PBKDF2-HMAC-SHA256, one 32-byte block.
static func _pbkdf2(pw: PackedByteArray, salt: PackedByteArray, rounds: int) -> PackedByteArray:
	var crypto := Crypto.new()
	var u := crypto.hmac_digest(HashingContext.HASH_SHA256, pw, salt + PackedByteArray([0, 0, 0, 1]))
	var out := u.duplicate()
	for _i in rounds - 1:
		u = crypto.hmac_digest(HashingContext.HASH_SHA256, pw, u)
		for j in out.size():
			out[j] ^= u[j]
	return out


## --- macros -------------------------------------------------------------------
##
##   macros.json  {"version": 1, "macros": {"<number>": {"title": "M1",
##                 "events": [event, …]}}}
##   event        {"func": 19, "slot": 8, "port": 1, "set": 2, "velocity": 0,
##                 "data": "", "action": "SET BAUD, SLOT 8, PORT 1, 19200 BPS"}
##
## Macro 1 … MAX_MACROS, each a list of at most MAX_EVENTS events run in
## order (as the device runs them). "func" is the device's function code
## and "action" the event as the list shows it, both from the function
## catalog (macro_funcs()).
##
## Like timers, macros are edited in memory: save_macros() writes the file
## (저장하기), load_macros() reads it back (불러오기).

const MAX_MACROS := 20
const MAX_EVENTS := 20


## Macro [param number] (1-based): {"title", "events"}; made when missing.
static func macro(number: int) -> Dictionary:
	var all: Dictionary = _data("macros")["macros"]
	var m: Variant = all.get(str(number))
	if not m is Dictionary:
		m = {}
		all[str(number)] = m
	if not m.get("events") is Array:
		m["events"] = []
	if not m.get("title") is String:
		m["title"] = ""
	return m


## The events of macro [param number], at most MAX_EVENTS.
static func macro_events(number: int) -> Array:
	return (macro(number)["events"] as Array).slice(0, MAX_EVENTS)


static func set_macro_title(number: int, title: String) -> void:
	macro(number)["title"] = title.strip_edges()


## Puts [param event] in macro [param number] at [param at] (1-based; past
## the end = added last). Refused (ERR_OUT_OF_MEMORY) when it is full.
static func insert_macro_event(number: int, at: int, event: Dictionary) -> Error:
	var list: Array = macro(number)["events"]
	if list.size() >= MAX_EVENTS:
		return ERR_OUT_OF_MEMORY
	list.insert(clampi(at - 1, 0, list.size()), event.duplicate(true))
	return OK


## Replaces event [param at] (1-based) of macro [param number].
static func set_macro_event(number: int, at: int, event: Dictionary) -> Error:
	var list: Array = macro(number)["events"]
	if at < 1 or at > list.size():
		return ERR_INVALID_PARAMETER
	list[at - 1] = event.duplicate(true)
	return OK


static func remove_macro_event(number: int, at: int) -> Error:
	var list: Array = macro(number)["events"]
	if at < 1 or at > list.size():
		return ERR_INVALID_PARAMETER
	list.remove_at(at - 1)
	return OK


## 전체삭제: macro [param number] loses its events and title.
static func clear_macro(number: int) -> void:
	_data("macros")["macros"].erase(str(number))


## 저장하기: writes the current macros to data/macros.json.
static func save_macros() -> Error:
	return save("macros")


## 불러오기: reads data/macros.json again; what was not saved is gone.
static func load_macros() -> void:
	_data("macros")
	_loaded.erase("macros")


## The list table's cells for event [param number] (1-based): 순번, action.
static func macro_event_cells(event: Dictionary, number: int) -> PackedStringArray:
	return PackedStringArray([str(number), str(event.get("action", ""))])


## --- macro function catalog -----------------------------------------------------
##
##   macro_funcs.json  {"version": 1, "macro_funcs": {"list": [function, …]}}
##
## What the macro editor offers, one entry per function:
##   "code"    the device's function code (the event's "func")
##   "name"    its name (FUNCTION shows it); "menu" the list's text for it
##   "slot", "port", "set", "velocity"
##             its fields; a field left out is not used (hidden). Each has a
##             "label" (SLOT NO …) and is one of:
##               a number: "min", "max", "default"
##               a pick:   "options": ["OFF", "ON"] (value = index), or
##                         "options": "@groups" (the speaker groups' names)
##               a text:   "text": true (kept as the event's "data")
##   "action"  the list's text: {slot} {port} {set} {velocity} {data} are
##             the field values, a pick's as its option text.
##
## Without the file the built-in list below (the SAMA PA functions) is used.
## The file replaces it whole, so functions can be added, changed or taken
## out per installation.

const _ON_OFF := ["OFF", "ON"]
const _PLAY_STOP := ["STOP", "PLAY"]
const _SLOT := {"label": "SLOT NO", "min": 0, "max": 99, "default": 1}
const _PORT := {"label": "PORT NO", "min": 0, "max": 99, "default": 1}

const DEFAULT_MACRO_FUNCS := [
	{"code": 16, "name": "GPO BUILT-IN", "menu": "RELAY › GPO BUILT IN",
		"port": _PORT, "set": {"label": "설정값", "options": _ON_OFF},
		"action": "GPO BUILT-IN, PORT {port}, SET {set}"},
	{"code": 1, "name": "GPO16", "menu": "RELAY › GPO16",
		"slot": {"label": "SLOT NO", "min": 0, "max": 99, "default": 4}, "port": _PORT,
		"set": {"label": "설정값", "options": _ON_OFF},
		"action": "GPO16, SLOT {slot}, PORT {port}, SET {set}"},
	{"code": 2, "name": "RB02", "menu": "RELAY › RB02",
		"slot": {"label": "SLOT NO", "min": 0, "max": 99, "default": 4}, "port": _PORT,
		"set": {"label": "설정값", "options": _ON_OFF},
		"action": "RB02, SLOT {slot}, PORT {port}, SET {set}"},
	{"code": 3, "name": "SOMFY", "menu": "RELAY › SMF02",
		"slot": _SLOT, "port": _PORT, "set": {"label": "설정값", "options": ["STOP", "DOWN", "UP"]},
		"action": "SOMFY, SLOT {slot}, PORT {port}, SET {set}"},
	{"code": 4, "name": "MIX IN VOL", "menu": "MIXER › INPUT › Volume",
		"slot": {"label": "CH NO", "min": 1, "max": 64, "default": 1},
		"port": {"label": "VOL VALUE", "min": 0, "max": 100, "default": 0},
		"action": "MIX IN VOL, CH {slot}, VOL {port}"},
	{"code": 5, "name": "MIX IN MUTE", "menu": "MIXER › INPUT › Mute",
		"slot": {"label": "CH NO", "min": 1, "max": 64, "default": 1},
		"set": {"label": "설정값", "options": _ON_OFF},
		"action": "MIX IN MUTE, CH {slot}, SET {set}"},
	{"code": 6, "name": "MIX ROUTE", "menu": "MIXER › INPUT › Route",
		"slot": {"label": "CH IN NO", "min": 1, "max": 64, "default": 1},
		"port": {"label": "CH OUT NO", "min": 1, "max": 64, "default": 1},
		"set": {"label": "설정값", "options": _ON_OFF},
		"action": "MIX ROUTE, IN {slot}, OUT {port}, SET {set}"},
	{"code": 14, "name": "MIX OUT VOL", "menu": "MIXER › OUTPUT › Volume",
		"slot": {"label": "CH NO", "min": 1, "max": 64, "default": 1},
		"port": {"label": "VOL VALUE", "min": 0, "max": 100, "default": 0},
		"action": "MIX OUT VOL, CH {slot}, VOL {port}"},
	{"code": 15, "name": "MIX OUT MUTE", "menu": "MIXER › OUTPUT › Mute",
		"slot": {"label": "CH NO", "min": 1, "max": 64, "default": 1},
		"set": {"label": "설정값", "options": _ON_OFF},
		"action": "MIX OUT MUTE, CH {slot}, SET {set}"},
	{"code": 7, "name": "CHIME", "menu": "CHIME",
		"slot": {"label": "CHIME", "min": 1, "max": 99, "default": 1},
		"set": {"label": "설정값", "options": _PLAY_STOP},
		"action": "CHIME {slot}, {set}"},
	{"code": 8, "name": "PLAYER", "menu": "PLAYER › File",
		"slot": {"label": "MP3 FILE", "min": 1, "max": 999, "default": 1},
		"set": {"label": "설정값", "options": _PLAY_STOP},
		"action": "PLAYER {slot}, {set}"},
	{"code": 9, "name": "FOLDER PLAY", "menu": "PLAYER › Music Folder",
		"slot": {"label": "FOLDER", "options": ["MP3", "MUSIC", "USER"]},
		"set": {"label": "설정값", "options": _PLAY_STOP},
		"action": "FOLDER PLAY {slot}, {set}"},
	{"code": 19, "name": "SET BAUD", "menu": "TC04 › SET BAUD",
		"slot": _SLOT, "port": _PORT,
		"set": {"label": "BAUD RATE", "options": ["4800 BPS", "9600 BPS", "19200 BPS", "38400 BPS", "57600 BPS", "115200 BPS"]},
		"action": "SET BAUD, SLOT {slot}, PORT {port}, {set}"},
	{"code": 20, "name": "SET TYPE", "menu": "TC04 › SET TYPE",
		"slot": _SLOT, "port": _PORT, "set": {"label": "TYPE", "options": ["RS232", "RS422", "RS485"]},
		"action": "SET TYPE, SLOT {slot}, PORT {port}, SET {set}"},
	{"code": 21, "name": "SEND DATA", "menu": "TC04 › SEND DATA",
		"slot": _SLOT, "port": _PORT, "set": {"label": "DATA", "text": true},
		"action": "SEND DATA, SLOT {slot}, PORT {port}, SEND {data}"},
	{"code": 10, "name": "DMX", "menu": "DMX11",
		"slot": _SLOT, "port": {"label": "DMX CH", "min": 0, "max": 512, "default": 0},
		"set": {"label": "DMX DATA", "min": 0, "max": 255, "default": 0},
		"action": "DMX, SLOT {slot}, CH {port}, VALUE {set}"},
	{"code": 11, "name": "MIDI", "menu": "MIDI11",
		"slot": _SLOT, "port": {"label": "MIDI CH", "min": 0, "max": 15, "default": 0},
		"set": {"label": "NOTE", "min": 0, "max": 127, "default": 0},
		"velocity": {"label": "VELOCITY", "min": 0, "max": 127, "default": 0},
		"action": "MIDI, SLOT {slot}, CH {port}, NOTE {set}, VEL {velocity}"},
	{"code": 12, "name": "IR", "menu": "IR08",
		"slot": _SLOT, "port": _PORT, "set": {"label": "IR 값", "text": true},
		"action": "IR, SLOT {slot}, PORT {port}, COMMAND {data}"},
	{"code": 13, "name": "DELAY", "menu": "DELAY",
		"slot": {"label": "시간(ms)", "min": 0, "max": 60000, "default": 0},
		"action": "DELAY, {slot}ms"},
	{"code": 17, "name": "SPK GROUP", "menu": "SPEAKER › GROUP",
		"slot": {"label": "GROUP", "options": "@groups"},
		"set": {"label": "설정값", "options": _ON_OFF},
		"action": "SPK GROUP, {slot}, SET {set}"},
	{"code": 18, "name": "SPK ZONE", "menu": "SPEAKER › ZONE",
		"slot": {"label": "ZONE", "min": 1, "max": 999, "default": 1},
		"set": {"label": "설정값", "options": _ON_OFF},
		"action": "SPK ZONE, {slot}, SET {set}"},
]


## The macro functions: data/macro_funcs.json's list, else the built-in one.
static func macro_funcs() -> Array:
	var list: Variant = _data("macro_funcs")["macro_funcs"].get("list")
	return list if list is Array and not (list as Array).is_empty() else DEFAULT_MACRO_FUNCS


## The function with code [param code], {} when there is none.
static func macro_func(code: int) -> Dictionary:
	for f: Variant in macro_funcs():
		if f is Dictionary and int(f.get("code", -1)) == code:
			return f
	return {}


## A field's options: its "options" list, or "@groups" -> the speaker
## groups' names (GRP 1 … GROUP_BITS).
static func macro_field_options(field: Dictionary) -> Array:
	var o: Variant = field.get("options", [])
	if str(o) == "@groups":
		var out: Array = []
		for n in range(1, GROUP_BITS + 1):
			out.append(group_label(n))
		return out
	return o if o is Array else []


## The list text of [param event]: its function's "action" with the
## field values put in.
static func macro_action(event: Dictionary) -> String:
	var f := macro_func(int(event.get("func", -1)))
	var text := str(f.get("action", f.get("name", "")))
	for key in ["slot", "port", "set", "velocity"]:
		var shown := str(int(event.get(key, 0)))
		var field: Variant = f.get(key)
		if field is Dictionary:
			var opts := macro_field_options(field)
			var i := int(event.get(key, 0))
			if not opts.is_empty() and i >= 0 and i < opts.size():
				shown = str(opts[i])
		text = text.replace("{%s}" % key, shown)
	return text.replace("{data}", str(event.get("data", "")))


## --- remotes ------------------------------------------------------------------
##
##   remotes.json  {"version": 1, "remotes": {"A": {"slots": [1003, 0, …],
##                  "sleep": 10}, "B": {…}, "1": {…}}}
##
## Each remote (REMOTE_IDS: A, B, 1 … 4) has REMOTE_PAGES pages of
## REMOTE_SLOTS buttons; "slots" lists them all, page by page (page 1's 15,
## then page 2's …). A slot holds what its button does, as the device codes
## it: 0 = empty, 1000 + n = group n, 2000 + n = zone n, 3000 + n = fixed
## function n (1 … 8), 4000 + n = macro n. "sleep" is the remote's sleep
## time in minutes (0 = none).
##
## Edited in memory; save_remotes() writes the file, load_remotes() reads
## it back.

const REMOTE_IDS := ["A", "B", "1", "2", "3", "4"]
const REMOTE_PAGES := 4
const REMOTE_SLOTS := 15
## Item kinds as written on the palette buttons ("group:3") and their codes.
const REMOTE_KINDS := {"group": 1000, "zone": 2000, "func": 3000, "macro": 4000}


static func _remote(id: String) -> Dictionary:
	var all: Dictionary = _data("remotes")["remotes"]
	var r: Variant = all.get(id)
	if not r is Dictionary:
		r = {}
		all[id] = r
	var slots: Variant = r.get("slots")
	if not slots is Array:
		slots = []
	(slots as Array).resize(REMOTE_PAGES * REMOTE_SLOTS)
	for i in (slots as Array).size():
		(slots as Array)[i] = int((slots as Array)[i]) if (slots as Array)[i] != null else 0
	r["slots"] = slots
	return r


## Slot [param slot] (0-based) of page [param page] (0-based) of remote
## [param id]: its code, 0 when empty.
static func remote_slot(id: String, page: int, slot: int) -> int:
	if page < 0 or page >= REMOTE_PAGES or slot < 0 or slot >= REMOTE_SLOTS:
		return 0
	return int(_remote(id)["slots"][page * REMOTE_SLOTS + slot])


static func set_remote_slot(id: String, page: int, slot: int, code: int) -> void:
	if page < 0 or page >= REMOTE_PAGES or slot < 0 or slot >= REMOTE_SLOTS:
		return
	_remote(id)["slots"][page * REMOTE_SLOTS + slot] = code


static func remote_sleep(id: String) -> int:
	return int(_remote(id).get("sleep", 0))


static func set_remote_sleep(id: String, minutes: int) -> void:
	_remote(id)["sleep"] = minutes


static func save_remotes() -> Error:
	return save("remotes")


static func load_remotes() -> void:
	_data("remotes")
	_loaded.erase("remotes")


## A palette button's item ("group:3", "macro:12") as its code, 0 when it
## is not one.
static func remote_code(item: String) -> int:
	var parts := item.strip_edges().split(":")
	if parts.size() != 2 or not REMOTE_KINDS.has(parts[0].strip_edges()) or not parts[1].strip_edges().is_valid_int():
		return 0
	var n := parts[1].strip_edges().to_int()
	return int(REMOTE_KINDS[parts[0].strip_edges()]) + n if n >= 1 and n < 1000 else 0


## The kind of [param code] ("group" …), "" for none.
static func remote_kind(code: int) -> String:
	for kind: String in REMOTE_KINDS:
		var base: int = REMOTE_KINDS[kind]
		if code > base and code < base + 1000:
			return kind
	return ""


## Macro [param number]'s title, else "Macro <number>".
static func macro_label(number: int) -> String:
	# Read only: showing a title must not add an empty macro to the file.
	var m: Variant = _data("macros")["macros"].get(str(number))
	var title := str(m.get("title", "")) if m is Dictionary else ""
	return title if not title.is_empty() else "Macro %d" % number
