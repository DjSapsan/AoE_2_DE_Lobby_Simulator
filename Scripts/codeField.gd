extends OptionButton

# Lists the saved codes and shows the name of the one that is set on the check tab

# always in the list, a saved code with the same name replaces it
const PRESETS := {
	"Arena TG": "8E37A28HIJK41CD82A0AB4A57A81AB65B66B1A79A62A89A90A91A100A+KmFyZW5hKgoq",
	"BF TG": "8E37A28HIJK41CD0AB4A57A65B66B1A90A+KmJsYWNrIGZvcmVzdCoKKg==",
	"Nomad TG": "8E37A28HIJK41CD82A0AB4A57A81AB65B66B1A79A62A89A90A91A100A+Km5vbWFkKgoq",
	"Pro games": "y199325y251265y197388y196240y197964y198035y506898y347269",
}

@onready var checkTab = %Check
@onready var settings = %Settings
@onready var status: Label = %Status
@onready var saveName: LineEdit = %SaveName

func allCodes() -> Dictionary:
	return PRESETS.merged(settings.savedCodes, true)

func refresh():
	clear()
	add_item("-")
	for title in allCodes():
		add_item(title)
	showSelected()

func showSelected():
	select(([""] + allCodes().values()).find(checkTab.currentCode))	# "-" is the empty code
	if selected == -1:
		text = "custom"

func _on_item_selected(index: int):
	if index == 0:
		checkTab.resetSettings()
	else:
		checkTab.onCodeInserted(allCodes()[get_item_text(index)])
	showSelected()	# the code may be not accepted

# the name is typed right in place of the dropdown
func startNaming():
	if checkTab.currentCode == "":
		status.changeStatus("No settings to save", 1)
		return
	hide()
	saveName.clear()
	saveName.show()
	saveName.edit.call_deferred()	# after the menu is closed

func _on_save_name_editing_toggled(on: bool):
	if not on:
		saveName.hide()
		show()

# most of the window doesn't take the focus, so a click anywhere else has to cancel it
func _input(event: InputEvent):
	if saveName.visible and event is InputEventMouseButton and event.pressed and not saveName.get_global_rect().has_point(event.position):
		saveName.release_focus()

func _on_save_name_text_submitted(submitted: String):
	var title := submitted.strip_edges()
	if title:
		var codes: Dictionary = settings.savedCodes
		codes[title] = checkTab.currentCode
		settings.savedCodes = codes
		refresh()

func isSavedSelected() -> bool:
	return settings.savedCodes.find_key(checkTab.currentCode) != null

func deleteSelected():
	var codes: Dictionary = settings.savedCodes
	codes.erase(codes.find_key(checkTab.currentCode))
	settings.savedCodes = codes
	refresh()
