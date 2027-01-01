extends MenuButton

const ID_SAVE_PLAYERS := 0
const ID_GITHUB := 1
const ID_CREDITS := 2
const ID_VERSION := 3	# does nothing

@onready var popup: PopupMenu = get_popup()
@onready var settings = %Settings
@onready var credits: PopupPanel = %Credits

func _ready():
	popup.set_item_text(ID_VERSION, "Ⓒ v%s by DjSapsan" % Global.VERSION)
	popup.id_pressed.connect(_on_popup_id_pressed)
	about_to_popup.connect(func(): popup.set_item_checked(ID_SAVE_PLAYERS, Storage.savePlayers))
	credits.get_node("Text").meta_clicked.connect(func(meta): OS.shell_open(meta))

func _on_popup_id_pressed(id: int):
	match id:
		ID_SAVE_PLAYERS:
			settings.setSavePlayers(not Storage.savePlayers)
		ID_GITHUB:
			OS.shell_open(Global.URL_GITHUB)
		ID_CREDITS:
			credits.popup_centered()
