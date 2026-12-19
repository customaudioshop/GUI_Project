class_name GuiNetwork
extends RefCounted
## A TCP connection to a device, without scripts. Widgets get it by role
## ("net", on a button or a led):
##
##   button "net": "connect"   connects, and while connected (or trying)
##                             disconnects: it shows "Disconnect" then.
##                             "netHost": id of the text input with the
##                             address, "netPort": id of the number input
##                             with the port. "netAuto": true connects by
##                             itself once when the app starts (after the
##                             login, if there is one), with the address and
##                             port saved in site data (the inputs' "store").
##                             "netAutoWith": id of a check button; the
##                             automatic connect happens only while it is on.
##   led    "net": "status"    lit while connected.
##   button "net": "status"    (display only, e.g. with the "network" icon)
##                             its icon takes "netOnColor" (yellow) while
##                             connected, else its own icon colour.
##
## The connection is kept across page switches (static); every running page
## view polls it.
##
## Receiving: frames are STX (0x02) + text + ETX (0x03). Known commands:
##
##   VU_I<ch:3><value:3>   input VU level, e.g. "\x02VU_I001003\x03" = channel 1,
##                         level 3. Every channel strip (any scroll area, any
##                         copy) of that channel shows it on its meter part.
##   VU_I000<d><d>...      channel "000" means all channels: one digit per
##                         channel, the first digit is channel 1.
##   VU_O...               the same for the outputs: shown on the OUTPUT page
##                         (a page's "vu": "output" / "input" can say it).
##
## Sending: the script command `net "text"` (e.g. in a button's press
## script) sends the text as written, while connected. Whether it has STX/ETX,
## how many digits a number has: all written in the script.

enum State { OFF, CONNECTING, ON }

const TIMEOUT_SEC := 5.0

static var _peer := StreamPeerTCP.new()
static var _state := State.OFF
static var _since := 0.0
## Why the last try failed, "" when nothing failed that was not yet told.
static var _failed := ""
## The automatic connect was tried (or is not wanted) since the app started.
static var _auto_done := false
## Received bytes that do not make a whole frame yet.
static var _rx := PackedByteArray()
## Frames received and not yet applied by a page view (Strings, STX/ETX cut).
static var _inbox: Array[String] = []
## Last input VU level of each channel (channel -> value), so a page built
## later shows the levels at once.
static var _vu_in := {}
## The same for the outputs (VU_O).
static var _vu_out := {}

var _view: GuiPageView
var _pkg: Dictionary
var _shown := -1


func _init(page_view: GuiPageView, pkg: Dictionary) -> void:
	_view = page_view
	_pkg = pkg


## Current state (State).
static func state() -> int:
	return _state


## Starts connecting to [param host]:[param port]. Returns "" or why it cannot.
static func open(host: String, port: int) -> String:
	close()
	if host.strip_edges().is_empty():
		return "주소를 입력하세요."
	if port < 1 or port > 65535:
		return "포트는 1~65535 이어야 합니다."
	_peer = StreamPeerTCP.new()
	if _peer.connect_to_host(host.strip_edges(), port) != OK:
		return "연결을 시작할 수 없습니다."
	_state = State.CONNECTING
	_since = Time.get_ticks_msec() / 1000.0
	return ""


## The app starts: closes the connection and lets the automatic connect run
## again. Hosts call it when a package is opened.
static func restart() -> void:
	close()
	_auto_done = false


## Closes the connection (also when it is still being made).
static func close() -> void:
	_peer.disconnect_from_host()
	_state = State.OFF


## Moves the connection on; call it often (every frame).
static func poll() -> void:
	if _state == State.OFF:
		_rx.clear()
		return
	_peer.poll()
	match _peer.get_status():
		StreamPeerTCP.STATUS_CONNECTED:
			_state = State.ON
			var n := _peer.get_available_bytes()
			if n > 0:
				var got := _peer.get_data(n)
				if got[0] == OK:
					_rx.append_array(got[1])
					_split_frames()
		StreamPeerTCP.STATUS_CONNECTING:
			if Time.get_ticks_msec() / 1000.0 - _since > TIMEOUT_SEC:
				_peer.disconnect_from_host()
				_state = State.OFF
				_failed = "연결 시간이 초과되었습니다."
		_:
			_failed = "연결에 실패했습니다." if _state == State.CONNECTING else "연결이 끊어졌습니다."
			_peer.disconnect_from_host()
			_state = State.OFF


## Moves whole STX..ETX frames from the receive buffer to the inbox.
static func _split_frames() -> void:
	while true:
		var start := _rx.find(0x02)
		if start < 0:
			_rx.clear()  # no frame begins here: noise
			return
		var end := _rx.find(0x03, start + 1)
		if end < 0:
			_rx = _rx.slice(start)
			if _rx.size() > 4096:
				_rx.clear()  # never ends: not a frame
			return
		# A second STX before the ETX means the first frame was cut: start over.
		var again := _rx.find(0x02, start + 1)
		if again >= 0 and again < end:
			_rx = _rx.slice(again)
			continue
		_inbox.append(_rx.slice(start + 1, end).get_string_from_ascii())
		_rx = _rx.slice(end + 1)


## Sends [param data] when connected. Returns whether it was sent.
static func send(data: PackedByteArray) -> bool:
	if _state != State.ON:
		return false
	return _peer.put_data(data) == OK


## The script command `net "text"`: sends the text as it is, one byte per
## character (\\x02 is the byte 2), while connected.
static func send_text(text: String) -> bool:
	var bytes := PackedByteArray()
	for i in text.length():
		bytes.append(text.unicode_at(i) & 0xFF)
	return send(bytes)


## Applies the frames that came in.
func _apply_received() -> void:
	var frames := _inbox.duplicate()
	_inbox.clear()
	for frame: String in frames:
		# VU_I / VU_O, then the channel (3 digits)
		if frame.length() < 8 or not (frame.begins_with("VU_I") or frame.begins_with("VU_O")):
			continue
		var kind := frame[3]
		var levels: Dictionary = _vu_in if kind == "I" else _vu_out
		var rest := frame.substr(4)
		if not rest.is_valid_int():
			continue
		if rest.begins_with("000"):
			# all channels: one digit per channel, channel 1 first
			for i in rest.length() - 3:
				levels[i + 1] = float(rest.unicode_at(3 + i) - 48)
				_show_vu(kind, i + 1, levels[i + 1])
		elif rest.length() == 6:
			# one channel: 3 digits of level
			var ch := int(rest.substr(0, 3))
			levels[ch] = float(int(rest.substr(3, 3)))
			_show_vu(kind, ch, levels[ch])


## "I" for the input pages, "O" for the output page: which VU commands the
## page listens to. The page's "vu" key ("input" / "output") says it;
## without it a page named OUTPUT is the output one.
func _vu_kind() -> String:
	var page := _view.page
	var named := str(page.get("vu", ""))
	if named.is_empty():
		named = "output" if str(page.get("name", "")).to_upper() == "OUTPUT" else "input"
	return "O" if named == "output" else "I"


## Puts [param level] on the meter of every strip of channel [param ch],
## when this page listens to [param kind] ("I" or "O").
func _show_vu(kind: String, ch: int, level: float) -> void:
	if kind != _vu_kind():
		return
	for v: GuiWidgetView in _view.views():
		if not v.has_part("meter"):
			continue
		var n := v.channel_number()
		if n <= 0:
			n = int(v.params.get("ch", 0))
		if n == ch:
			v.set_level_silently(level, "meter")


func _with(role: String) -> Array[GuiWidgetView]:
	var out: Array[GuiWidgetView] = []
	for v: GuiWidgetView in _view.views():
		if str(v.data.get("net", "")) == role:
			out.append(v)
	return out


## The page was built (running): shows the state.
func start() -> void:
	_shown = -1
	refresh()
	var kind := _vu_kind()
	var levels: Dictionary = _vu_in if kind == "I" else _vu_out
	for ch: int in levels:
		_show_vu(kind, ch, levels[ch])


## Every frame while the page runs.
func tick() -> void:
	_auto_connect()
	poll()
	_apply_received()
	if not _failed.is_empty():
		var why := _failed
		_failed = ""
		GuiDialog.alert(_view, _view.pkg_theme, why)
	refresh()


## A press: the connect button connects or disconnects.
func handle(widget_id: String) -> bool:
	var view := _view.get_view(widget_id)
	if view == null or str(view.data.get("net", "")) != "connect":
		return false
	if _state != State.OFF:
		close()
	else:
		var host_view := _view.get_view(str(view.data.get("netHost", "")))
		var port_view := _view.get_view(str(view.data.get("netPort", "")))
		var host := host_view.text_value if host_view != null else ""
		var port := int(port_view.get_value()) if port_view != null else 0
		var why := open(host, port)
		if not why.is_empty():
			GuiDialog.alert(_view, _view.pkg_theme, why)
	refresh()
	return true


func refresh() -> void:
	if _state == _shown:
		return
	_shown = _state
	for v in _with("status"):
		if v.data.get("type") == "led":
			v.set_value_silently(1.0 if _state == State.ON else 0.0)
		if _state == State.ON:
			v.overrides["iconColor"] = str(v.data.get("netOnColor", "#FFD600"))
		else:
			v.overrides.erase("iconColor")
		v.queue_redraw()
	for v in _with("connect"):
		if _state == State.OFF:
			v.overrides.erase("text")
		else:
			v.overrides["text"] = "Disconnect"
		v.queue_redraw()


## Once per app start: connects when a connect button of the package has
## "netAuto", the login (if any) is done, and an address is saved.
func _auto_connect() -> void:
	if _auto_done or (GuiLogin.slot <= 0 and GuiLogin.needed(_pkg)):
		return
	_auto_done = true
	var button := _find(_pkg, func(w: Dictionary) -> bool:
		return str(w.get("net", "")) == "connect" and bool(w.get("netAuto", false)))
	if button.is_empty():
		return
	var with := str(button.get("netAutoWith", ""))
	if not with.is_empty() and _saved_number(with) < 1:
		return  # the user switched it off
	var host := _saved_text(button.get("netHost", ""))
	var port := _saved_number(str(button.get("netPort", "")))
	if host.is_empty() or port < 1:
		return  # nothing saved yet: the user connects by hand
	open(host, port)


func _saved_text(id: String) -> String:
	var w := _find(_pkg, func(x: Dictionary) -> bool: return str(x.get("id", "")) == id)
	if w.is_empty():
		return ""
	return str(GuiSiteData.store_read(str(w.get("store", ""))).get("texts", {}).get(id, "")).strip_edges()


func _saved_number(id: String) -> int:
	var w := _find(_pkg, func(x: Dictionary) -> bool: return str(x.get("id", "")) == id)
	if w.is_empty():
		return 0
	var saved: Dictionary = GuiSiteData.store_read(str(w.get("store", ""))).get("values", {})
	return int(saved.get(id, w.get("value", {}).get("default", 0)))


## The first widget of the package (any page, any depth) that [param accept] likes.
static func _find(pkg: Dictionary, accept: Callable) -> Dictionary:
	for layout: Dictionary in pkg.get("layouts", []):
		for page: Dictionary in layout.get("pages", []):
			var found := _find_in(page.get("widgets", []), accept)
			if not found.is_empty():
				return found
	return {}


static func _find_in(list: Array, accept: Callable) -> Dictionary:
	for w: Dictionary in list:
		if accept.call(w):
			return w
		var inner := _find_in(w.get("children", []), accept)
		if not inner.is_empty():
			return inner
	return {}
