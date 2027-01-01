extends HBoxContainer

# A slot of the check tab. The field is a dropdown, it shows the name of the player and their id while it's edited

const MAX_RECENT := 10

@onready var nameLabel: LineEdit = $pName
@onready var popup: PopupMenu = $pMenu
@onready var settings = %Settings
@onready var checkTab = %Check

# as it is in the code: "0" = AI, "" = anyone
var id := "":
	set(value):
		id = value
		showName()

func _ready():
	nameLabel.right_icon = get_theme_icon("arrow", "OptionButton")
	Storage.playersChanged.connect(showName.unbind(1))

func showName():
	if not nameLabel.is_editing():
		nameLabel.text = nameOf(id)

# unknown players stay with their id. AI is -1 in the storage
func nameOf(someone: String) -> String:
	var player: CorePlayerClass = Storage.PLAYERS.get(-1 if someone == "0" else int(someone))
	return player.getName() if player else someone

func enter(entered: String):
	id = entered
	checkTab.onSettingsChanged()
	await Storage.PLAYERS_request([int(entered)])
	if Storage.PLAYERS.has(int(entered)):	# neither AI nor anyone
		var recent: Array = settings.recentPlayers
		recent.erase(entered)
		recent.push_front(entered)
		settings.recentPlayers = recent.slice(0, MAX_RECENT)

func fillMenu():
	popup.clear()
	for someone in ["0"] + settings.recentPlayers:
		popup.add_item(nameOf(someone), int(someone))

func showMenu():
	fillMenu()
	var rect := nameLabel.get_global_rect()
	popup.popup(Rect2i(rect.position.x, rect.end.y, rect.size.x, 0))
	nameLabel.select_all()	# typing replaces the id
	await Storage.PLAYERS_request(settings.recentPlayers.map(func(someone): return int(someone)))
	fillMenu()

# the field handles the click first. An open menu gets closed by it
func _on_name_gui_input(event: InputEvent):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not popup.visible:
		showMenu.call_deferred()

# the same as typing the id
func _on_menu_id_pressed(pressed: int):
	nameLabel.text = str(pressed)
	nameLabel.release_focus()

# the open menu gets the keys, typing closes it and goes on in the field
func _on_menu_window_input(event: InputEvent):
	if popup.visible and event is InputEventKey and event.pressed and not event.is_action("ui_up") and not event.is_action("ui_down"):
		popup.hide()
		get_viewport().push_input(event)

func _on_name_editing_toggled(on: bool):
	if on:
		nameLabel.text = id
		return
	var entered := str(int(nameLabel.text)) if nameLabel.text.is_valid_int() else ""
	if entered == id:
		showName()
	else:
		enter(entered)

# the signal comes late, the field can already have the name
func _on_name_text_changed(new_text: String):
	if nameLabel.is_editing():
		nameLabel._on_text_changed(new_text)

# most of the window doesn't take the focus, so a click anywhere else has to end the editing
func _input(event: InputEvent):
	if nameLabel.is_editing() and event is InputEventMouseButton and event.pressed and not nameLabel.get_global_rect().has_point(event.position):
		nameLabel.release_focus()

func _on_remove_pressed():
	checkTab.removeSlot(get_index())
