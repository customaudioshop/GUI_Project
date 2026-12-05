class_name GuiLoginForm
extends RefCounted
## A login page's widgets work together, without scripts (see GuiLogin):
##
##   button "login": "id"      a text input ("input": "text"): the login id
##   button "login": "pw"      a text input: the password, shown as dots
##   button "login": "submit"  logs in with them; Enter in the password
##                             field does too
##   label  "login": "message" shows why a login failed (else its own text)
##   label  "login": "project" shows the project's name and version
##
## Logged in, the page asked for before comes up (GuiLogin.after_page, else
## the layout's first page that is not the login page). The password is
## cleared after every try and never kept.

var _view: GuiPageView
var _pkg: Dictionary


func _init(page_view: GuiPageView, pkg: Dictionary) -> void:
	_view = page_view
	_pkg = pkg


func _with(role: String) -> Array[GuiWidgetView]:
	var out: Array[GuiWidgetView] = []
	for v: GuiWidgetView in _view.views():
		if str(v.data.get("login", "")) == role:
			out.append(v)
	return out


## The page was built (running): labels show the project; fields start empty.
func start() -> void:
	for v in _with("project"):
		v.overrides["text"] = GuiPackage.project_label(_pkg)
		v.queue_redraw()
	for v in _with("pw"):
		v.text_value = ""
		v.queue_redraw()


## A press: the submit button logs in. Returns true when it was one.
func handle(widget_id: String) -> bool:
	var view := _view.get_view(widget_id)
	if view == null or str(view.data.get("login", "")) != "submit":
		return false
	_try()
	return true


## A typed text: Enter in the password field logs in.
func text_changed(widget_id: String, text: String) -> void:
	var view := _view.get_view(widget_id)
	if view != null and str(view.data.get("login", "")) == "pw" and not text.is_empty():
		_try()


func _text(role: String) -> String:
	var list := _with(role)
	return list[0].text_value if not list.is_empty() else ""


func _try() -> void:
	if _with("id").is_empty():
		return
	var id := _text("id")
	var pw := _text("pw")
	for v in _with("pw"):
		v.set_text_value("")
	if id.strip_edges().is_empty():
		_say("아이디를 입력하세요.")
		return
	if pw.is_empty():
		_say("비밀번호를 입력하세요.")
		return
	var found := GuiSiteData.account_check(id, pw)
	if found <= 0:
		_say("아이디 또는 비밀번호가 틀렸습니다.")
		return
	GuiLogin.slot = found
	_say("")
	var next := GuiLogin.after_page
	var own := str(_view.page.get("id", ""))
	if next.is_empty() or next == own:
		next = ""
		for p: Dictionary in _view.layout.get("pages", []):
			if str(p.get("id", "")) != own:
				next = str(p.get("id", ""))
				break
	if not next.is_empty():
		_view.page_requested.emit(next)


func _say(message: String) -> void:
	for v in _with("message"):
		if message.is_empty():
			v.overrides.erase("text")
		else:
			v.overrides["text"] = message
		v.queue_redraw()
