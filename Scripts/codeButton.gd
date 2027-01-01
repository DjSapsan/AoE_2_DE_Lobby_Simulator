extends MenuButton

const ID_RESET  := 0
const ID_COPY_LOBBY  := 1
const ID_SAVE_AS  := 2
const ID_DELETE  := 3
const ID_FILTER  := 4

@onready var popup: PopupMenu = get_popup()
@onready var check_tab: PanelContainer = %Check
@onready var code_field: OptionButton = %CodeField

# shows only the lobbies that match the check tab
var isFiltering := true:
	set(value):
		isFiltering = value
		popup.set_item_checked(ID_FILTER, value)
		check_tab.applyFilter()

var isConfirming := false:	# the next click on the delete item deletes
	set(value):
		isConfirming = value
		popup.set_item_text(ID_DELETE, "Confirm delete" if value else "Delete saved")

func _ready() -> void:
	# Connect once.
	popup.id_pressed.connect(_on_popup_id_pressed)
	popup.hide_on_item_selection = false	# stays open to confirm
	about_to_popup.connect(_on_about_to_popup)

func _on_about_to_popup() -> void:
	isConfirming = false
	popup.set_item_disabled(ID_DELETE, not code_field.isSavedSelected())

func _on_popup_id_pressed(id: int) -> void:
	match id:
		ID_RESET:
			reset_settings()
		ID_COPY_LOBBY:
			copy_lobby()
		ID_SAVE_AS:
			code_field.startNaming()
		ID_DELETE:
			if not isConfirming:
				isConfirming = true
				return
			code_field.deleteSelected()
		ID_FILTER:
			isFiltering = !isFiltering
	popup.hide()

func reset_settings() -> void:
	check_tab.resetSettings()

func copy_lobby() -> void:
	check_tab.copyLobby()
