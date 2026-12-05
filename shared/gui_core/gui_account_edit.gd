class_name GuiAccountEdit
extends RefCounted
## Login accounts on a page, without scripts: a table with an "account_id"
## and/or "account_pw" column shows the login of slot row+1 (site data,
## data/accounts.json). Running, a double-click on such a cell edits it in
## place: the id starts from the current one, the password from empty (it
## is kept only as a hash and cannot be shown). Enter checks the rules, asks
## 예 / 아니오, and only on 예 saves. Esc cancels.
##
## Rules, from the table's props:
##   "idMaxLength"  most letters of an id (18)
##   "pwMinLength"  fewest letters of a password (4)
##   "reservedIds"  ids that cannot be used, one per line (case ignored)
## An id must not be empty, start or end with a space, or be another
## slot's; a password must not start or end with a space.

const ID_MAX := 18
const PW_MIN := 4

var _view: GuiPageView


func _init(page_view: GuiPageView) -> void:
	_view = page_view


## A cell of table [param widget_id] was double-clicked.
func activate(widget_id: String, item: int, kind: String, cell: Rect2) -> void:
	var table := _view.get_view(widget_id)
	if table == null or not kind in ["account_id", "account_pw"]:
		return
	var slot := item + 1
	if kind == "account_id":
		table.open_inline_edit(GuiSiteData.account_id(slot), "아이디",
				_entered_id.bind(table, slot), cell)
	else:
		table.open_inline_edit("", "새 비밀번호", _entered_pw.bind(table, slot), cell, true)


func _entered_id(text: String, table: GuiWidgetView, slot: int) -> void:
	var id := text.strip_edges()
	if id == GuiSiteData.account_id(slot):
		return  # unchanged
	var why := check_id(table.data, id)
	if why.is_empty():
		for other in range(1, 1000):
			if other != slot and GuiSiteData.account_id(other).to_lower() == id.to_lower():
				why = "이미 사용 중인 아이디입니다."
				break
	if not why.is_empty():
		_alert(why)
		return
	_confirm("슬롯 %d 의 아이디를 \"%s\" (으)로 변경하시겠습니까?" % [slot, id], func() -> void:
		_done(GuiSiteData.set_account_id(slot, id), table))


func _entered_pw(text: String, table: GuiWidgetView, slot: int) -> void:
	if text.is_empty():
		return  # nothing typed: left as it was
	var why := check_pw(table.data, text)
	if not why.is_empty():
		_alert(why)
		return
	_confirm("슬롯 %d 의 비밀번호를 변경하시겠습니까?" % slot, func() -> void:
		_done(GuiSiteData.set_account_pw(slot, text), table))


## Why [param id] cannot be an id under table [param data]'s rules, "" if it can.
static func check_id(data: Dictionary, id: String) -> String:
	var most := int(data.get("idMaxLength", ID_MAX))
	if id.length() > most:
		return "아이디는 %d자 이하여야 합니다." % most
	var t := id.strip_edges()
	if t.is_empty():
		return "아이디를 입력하세요."
	if t != id:
		return "아이디 앞뒤 공백은 사용할 수 없습니다."
	for line: Variant in data.get("reservedIds", []):
		if str(line).strip_edges().to_lower() == t.to_lower() and not str(line).strip_edges().is_empty():
			return "사용할 수 없는 아이디입니다."
	return ""


## Why [param pw] cannot be a password, "" if it can.
static func check_pw(data: Dictionary, pw: String) -> String:
	if pw != pw.strip_edges():
		return "비밀번호 앞뒤에는 공백을 넣을 수 없습니다."
	var fewest := int(data.get("pwMinLength", PW_MIN))
	if pw.length() < fewest:
		return "비밀번호는 %d자 이상이어야 합니다." % fewest
	return ""


func _done(why: String, table: GuiWidgetView) -> void:
	table.queue_redraw()
	if not why.is_empty():
		_alert(why)


func _confirm(message: String, on_yes: Callable) -> void:
	GuiDialog.confirm(_view, _view.pkg_theme, message, on_yes)


func _alert(message: String) -> void:
	GuiDialog.alert(_view, _view.pkg_theme, message)
