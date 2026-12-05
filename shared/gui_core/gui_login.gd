class_name GuiLogin
extends Control
## The login window shown over the first page when the app starts, until
## an id and password of data/accounts.json are entered (GuiSiteData).
##
## It is asked for when the package has a "login switch" (a button with
## "loginSwitch": true, e.g. 로그인 사용 in 일반설정) that is on, and at
## least one account has both an id and a password: so a project without
## accounts can never lock itself out.
##
## The host (Player, Play) calls guard() after every page it builds; the
## window comes back until someone has logged in, also after a layout
## switch. The slot logged in is kept in [member slot] (0 = nobody), for
## menus that depend on who it is.

signal logged_in(slot: int)
signal quit_pressed

## The slot logged in now (1 = the first row of the account table), 0 = none.
static var slot := 0

var _theme: Dictionary
var _id_edit := LineEdit.new()
var _pw_edit := LineEdit.new()
var _message := Label.new()


## True when [param pkg] asks for a login now (its login switch is on and
## some account can log in).
static func needed(pkg: Dictionary) -> bool:
	var id := switch_id(pkg)
	if id.is_empty() or GuiPackage.setting_value(pkg, id) < 0.5:
		return false
	return GuiSiteData.any_account()


## The id of [param pkg]'s login switch, "" when it has none.
static func switch_id(pkg: Dictionary) -> String:
	for layout: Dictionary in pkg.get("layouts", []):
		for page: Dictionary in layout.get("pages", []):
			var found := _find_switch(page.get("widgets", []))
			if not found.is_empty():
				return found
	return ""


static func _find_switch(list: Array) -> String:
	for w: Dictionary in list:
		if bool(w.get("loginSwitch", false)):
			return str(w.get("id", ""))
		var inner := _find_switch(w.get("children", []))
		if not inner.is_empty():
			return inner
	return ""


## Forgets who logged in: the next guard() asks again. Hosts call it when
## a package is opened (the app started).
static func log_out() -> void:
	slot = 0


## Over [param page_view] (just built), shows the login window when
## [param pkg] needs one and nobody has logged in. [param on_quit] runs on
## 종료. Returns the window, or null when none was needed.
static func guard(page_view: GuiPageView, pkg: Dictionary, on_quit: Callable) -> GuiLogin:
	if slot > 0 or not needed(pkg):
		return null
	var w := GuiLogin.new()
	w.name = "GuiLogin"
	w._theme = page_view.pkg_theme
	w._build(page_view.size)
	w.quit_pressed.connect(on_quit)
	page_view.add_child(w)
	w._id_edit.grab_focus.call_deferred()
	return w


func _color(path: String) -> Color:
	return GuiTheme.to_color(GuiTheme.value(_theme, path))


func _build(area: Vector2) -> void:
	size = area
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.88)  # the page behind is not to be read
	dim.size = area
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var unit := clampf(area.y / 40.0, 12.0, 40.0)
	var box := PanelContainer.new()
	var look := StyleBoxFlat.new()
	look.bg_color = _color("surface").darkened(0.25)
	look.border_color = _color("primary")
	look.set_border_width_all(2)
	look.set_corner_radius_all(int(unit * 0.5))
	look.set_content_margin_all(unit * 1.6)
	box.add_theme_stylebox_override("panel", look)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(unit * 0.8))
	box.add_child(column)

	var title := _label("로그인", unit * 1.4, "bold")
	column.add_child(title)
	column.add_child(_row("아이디", _id_edit, unit))
	column.add_child(_row("비밀번호", _pw_edit, unit))
	_pw_edit.secret = true
	_message.text = " "
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.add_theme_font_size_override("font_size", int(unit * 0.8))
	_message.add_theme_color_override("font_color", _color("danger"))
	column.add_child(_message)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", int(unit))
	buttons.add_child(_button("로그인", true, unit, _try))
	buttons.add_child(_button("종료", false, unit, func() -> void: quit_pressed.emit()))
	column.add_child(buttons)

	_id_edit.text_submitted.connect(func(_t: String) -> void: _pw_edit.grab_focus())
	_pw_edit.text_submitted.connect(func(_t: String) -> void: _try())

	add_child(box)
	box.reset_size()
	box.position = ((area - box.get_combined_minimum_size()) / 2.0).floor()


func _label(text: String, font_size: float, weight := "normal") -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", GuiFonts.of(weight))
	l.add_theme_font_size_override("font_size", int(font_size))
	l.add_theme_color_override("font_color", _color("text"))
	return l


func _row(caption: String, edit: LineEdit, unit: float) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(unit * 0.8))
	var l := _label(caption, unit)
	l.custom_minimum_size.x = unit * 5.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(l)
	edit.custom_minimum_size = Vector2(unit * 14.0, unit * 2.0)
	edit.add_theme_font_override("font", GuiFonts.of("normal"))
	edit.add_theme_font_size_override("font_size", int(unit))
	row.add_child(edit)
	return row


func _button(text: String, main: bool, unit: float, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(unit * 6.0, unit * 2.4)
	b.add_theme_font_override("font", GuiFonts.of("bold"))
	b.add_theme_font_size_override("font_size", int(unit))
	b.add_theme_color_override("font_color", _color("text"))
	for state in ["normal", "hover", "pressed", "focus"]:
		var face := StyleBoxFlat.new()
		face.bg_color = _color("primary") if main else _color("surface")
		if state == "hover":
			face.bg_color = face.bg_color.lightened(0.15)
		elif state == "pressed":
			face.bg_color = face.bg_color.darkened(0.2)
		face.set_corner_radius_all(int(unit * 0.3))
		b.add_theme_stylebox_override(state, face)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


func _try() -> void:
	var id := _id_edit.text
	if id.strip_edges().is_empty():
		_message.text = "아이디를 입력하세요."
		_id_edit.grab_focus()
		return
	var found := GuiSiteData.account_check(id, _pw_edit.text)
	if found <= 0:
		_message.text = "아이디 또는 비밀번호가 틀렸습니다."
		_pw_edit.clear()
		_pw_edit.grab_focus()
		return
	slot = found
	queue_free()
	logged_in.emit(found)
