extends Control

const SECTION := "settings"

@onready var status: Label = %Status
@onready var listOfSettings = %ListOfSettings
@onready var codeField: OptionButton = %CodeField
@onready var savePlayersToggle: CheckBox = $MarginContainer/VBoxContainer/SavePlayers
@onready var loadButton: Button = %LoadButton
@onready var about: RichTextLabel = $MarginContainer/VBoxContainer/About

# key in the config: [node, property]
@onready var saved := {
	"sorting": [%SearchField, "sorting"],
	"hide_passwords": [%SearchField, "hidePasswords"],
	"filter_lobbies": [%CodeButton, "isFiltering"],
	"autorefresh_lobbies": [%FindButton, "isAutorefresh"],
	"autorefresh_spectate": [%LobbyOrSpec, "isAutorefresh"],
	"elo": [%L_elo, "selected"],
	"estimate_elo": [%EstimateEloSetts, "button_pressed"],
	"teams": [%NumberOfTeamsSetts, "selected"],
	"balancing": [%BalanceAlgSetts, "selected"],
	"short_names": [%ShortNamesSetts, "value"],
}

var config := ConfigFile.new()

# the saved codes of the check tab by their names, written at once
var savedCodes: Dictionary:
	get:
		return config.get_value("codes", "saved", {})
	set(value):
		config.set_value("codes", "saved", value)
		writeConfig()

func _ready():
	about.text = about.text % Global.VERSION

# called by main when everything is ready
func loadConfig():
	config.load(Global.SETTINGS_FILE_PATH)
	loadButton.disabled = not config.has_section(SECTION)
	Storage.savePlayers = config.get_value("players", "save", true)
	savePlayersToggle.set_pressed_no_signal(Storage.savePlayers)

	for key in saved:
		if config.has_section_key(SECTION, key):
			var node: Node = saved[key][0]
			node.set_block_signals(true)	# one refresh at the end instead of one for each setting
			node.set(saved[key][1], config.get_value(SECTION, key))
			node.set_block_signals(false)
	listOfSettings.refreshAll()
	codeField.refresh()

func saveConfig():
	for key in saved:
		config.set_value(SECTION, key, saved[key][0].get(saved[key][1]))
	if writeConfig():
		loadButton.disabled = false
		status.changeStatus("Settings saved")

func writeConfig() -> bool:
	var err := config.save(Global.SETTINGS_FILE_PATH)
	if err != OK:
		status.changeStatus("Settings could not be saved: " + error_string(err), 1)
	return err == OK

func _on_save_players_toggled(on: bool):
	Storage.savePlayers = on
	config.set_value("players", "save", on)
	writeConfig()

func _on_meta_clicked(meta):
	OS.shell_open(meta)
