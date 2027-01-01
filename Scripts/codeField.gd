extends OptionButton

# Lists the saved codes and shows the name of the one that is set on the check tab

@onready var checkTab = %Check
@onready var settings = %SettingsPanel
@onready var status: Label = %Status
@onready var saveName: LineEdit = %SaveName

func refresh():
	clear()
	add_item("-")
	for title in settings.savedCodes:
		add_item(title)
	showSelected()

func showSelected():
	select(([""] + settings.savedCodes.values()).find(checkTab.currentCode))	# "-" is the empty code
	if selected == -1:
		text = "custom"

func _on_item_selected(index: int):
	if index == 0:
		checkTab.resetSettings()
	else:
		checkTab.onCodeInserted(settings.savedCodes[get_item_text(index)])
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
