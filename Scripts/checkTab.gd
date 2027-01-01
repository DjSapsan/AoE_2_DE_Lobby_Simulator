extends Node

@onready var realPlayersList := %RealPlayersList
@onready var presencePlayersList := %PresencePlayersList
@onready var realPlayersHeader: Label = $"VBoxContainer/TopCheck/LobbyReal/Headers and list/DarkerHeaders/LobbyHeaders/L_name"
@onready var teamingMenu: OptionButton = $"VBoxContainer/TopCheck/LobbyCheck/Headers and list/DarkerHeaders/LobbyHeaders/F_Teaming"
@onready var presenceMenu: OptionButton = $"VBoxContainer/TopCheck/LobbyCheck/Headers and list/DarkerHeaders/LobbyHeaders/F_Presence"	# of all, of any

@onready var lobbyLabelCheck: Label = %RealLobbyLabel
@onready var checkCodeLabel: LineEdit = $VBoxContainer/CheckTitlesContainer/CheckCodeLabel
@onready var searchField: LineEdit = %SearchField
@onready var codeButton: MenuButton = %CodeButton
@onready var codeField: OptionButton = %CodeField
@onready var status: Label = %Status

@onready var realElements = get_tree().get_nodes_in_group("REAL_ELEMENTS")
@onready var checkElements = get_tree().get_nodes_in_group("CHECK_ELEMENTS")

# made from the inputs, see SettingsCode
var currentCode := ""

var checkByKey: Dictionary = {}	# setting key -> check input
var realByKey: Dictionary = {}	# setting key -> lobby display element

# ids of the shown slots as they are in the code: "0" = AI, "" = anyone
var slotIDs: Array:
	get:
		return presencePlayersList.get_children().filter(func(slot): return slot.visible).map(func(slot): return slot.id)
	set(value):
		for slot in presencePlayersList.get_children():
			slot.visible = slot.get_index() < value.size()
			slot.id = value[slot.get_index()] if slot.visible else ""


func _ready() -> void:
	slotIDs = []
	mapElementsByKey()
	connectChangeSignals()
	applyCheckModeConstraints()

func mapElementsByKey() -> void:
	var keys := {"F_Location": LobbyClass.MAP_ID_KEY, "F_Data": LobbyClass.DATA_MOD_ID_KEY}
	for key in Tables.SETTINGS:
		keys[Tables.SETTINGS[key][0]] = key

	for element in checkElements:
		if keys.has(String(element.name)):
			checkByKey[keys[String(element.name)]] = element

	for element in realElements:
		if keys.has(String(element.name)):
			realByKey[keys[String(element.name)]] = element

func connectChangeSignals():
	for element in checkByKey.values():
		if element is OptionButton:
			element.connect("item_selected", onSettingsChanged)
		elif element is LineEdit:
			element.connect("text_changed", onSettingsChanged)
		elif element is Button:
			element.connect("state_changed", onSettingsChanged)
	presenceMenu.item_selected.connect(onSettingsChanged)

func setText(element: Control, value) -> void:
	element.text = str(value)

func setTooltip(element: Control, value) -> void:
	element.tooltip_text = str(value)

func onSettingsChanged(_value = null) -> void:
	refreshCode.call_deferred()

func isScenarioMode() -> bool:
	return checkByKey[LobbyClass.GAME_TYPE_KEY].text == "Scenario"	# only this one is ticked

const OUTLINE_SIZE_ENABLED := 2
const OUTLINE_SIZE_DISABLED := 0

# Text outline is removed while an element is disabled, restored when enabled.
func setOutline(element: Control, enabled: bool) -> void:
	element.add_theme_constant_override("outline_size", OUTLINE_SIZE_ENABLED if enabled else OUTLINE_SIZE_DISABLED)

# Greys out (or restores) a lobby-side display element to mirror a disabled check.
func setRealGreyed(element: Control, greyed: bool) -> void:
	element.self_modulate = 0xffffff64 if greyed else 0xffffffff
	element.mouse_filter = Control.MOUSE_FILTER_IGNORE if greyed else Control.MOUSE_FILTER_PASS
	setOutline(element, not greyed)

# Disables (or restores) a check-side input.
func setCheckDisabled(element: Button, disabled: bool) -> void:
	element.disabled = disabled
	element.mouse_filter = Control.MOUSE_FILTER_IGNORE if disabled else Control.MOUSE_FILTER_STOP
	setOutline(element, not disabled)

# Mirrors the game UI on the CHECK side: the check F_Mode dropdown decides
# which check inputs are fixed by Scenario mode, so they get disabled and ignored.
func applyCheckModeConstraints() -> void:
	var scenario := isScenarioMode()

	for key in Tables.SCENARIO_HIDDEN:
		setCheckDisabled(checkByKey[key], scenario)

	listConditions()
	if checkByKey[LobbyClass.VICTORY_CONDITION_KEY].listed.is_empty():
		setCheckDisabled(checkByKey[LobbyClass.VICTORY_CONDITION_KEY], true)

# The conditions list has only the ones of the ticked victories
func listConditions() -> void:
	var victories: PackedStringArray = checkByKey[LobbyClass.VICTORY_KEY].text.split(", ")
	checkByKey[LobbyClass.VICTORY_CONDITION_KEY].listed = Tables.LOBBY_CONDITIONS_TABLE.keys().filter(
		func(key): return key.get_slice(":", 0) in victories)

# Mirrors the game UI on the LOBBY side: the opened lobby's own game mode decides
# which lobby-side display fields are greyed out (Scenario fixes them).
func applyLobbyModeConstraints(lobby: LobbyClass) -> void:
	for key in Tables.SCENARIO_HIDDEN:
		# The conditions display follows the victory selection via changeVictoryConditions();
		# Scenario forces it greyed regardless.
		if lobby.isScenario or key != LobbyClass.VICTORY_CONDITION_KEY:
			setRealGreyed(realByKey[key], lobby.isScenario)

# The ticked values of an input as letters of the code, disabled inputs are ignored.
func getLetters(key: int) -> String:
	return "" if checkByKey[key].disabled else checkByKey[key].letters

func setLetters(key: int, letters: String) -> void:
	if key == LobbyClass.VICTORY_CONDITION_KEY:
		listConditions()	# of the victories that were just set
	checkByKey[key].letters = letters

# makes the code from the inputs and marks what differs in the opened lobby
func refreshCode() -> void:
	applyCheckModeConstraints()

	var code := ""
	for key in Tables.SETTINGS:
		var letters := getLetters(key)
		var part := str(key) + letters if letters else ""
		markDifference(realByKey[key], part)
		code += part

	var slots := SettingsCode.encodeSlots(slotIDs, presenceMenu.selected == 0)
	markDifference(realPlayersHeader, slots)
	code += slots

	var map: String = checkByKey[LobbyClass.MAP_ID_KEY].text.strip_edges()
	var mod: String = checkByKey[LobbyClass.DATA_MOD_ID_KEY].text.strip_edges()
	markDifference(realByKey[LobbyClass.MAP_ID_KEY], SettingsCode.encodeTexts(map, ""))
	markDifference(realByKey[LobbyClass.DATA_MOD_ID_KEY], SettingsCode.encodeTexts("", mod))
	code += SettingsCode.encodeTexts(map, mod)

	if code != currentCode:
		currentCode = code
		checkCodeLabel.text = code
		codeField.showSelected()
		applyFilter()

func markDifference(element: Control, part: String) -> void:
	var lobby := Storage.OPENED_LOBBY
	var fits := lobby == null or lobby.fits(SettingsCode.toPattern(part))
	element.modulate = 0xffffffff if fits else 0xff0000ff

func applyFilter() -> void:
	searchField.settingsFilter = SettingsCode.toPattern(currentCode) if currentCode and codeButton.isFiltering else null

# sets all the inputs, settings that are not given get unticked
func setChecks(settings: String, map := "", mod := "") -> void:
	var letters := SettingsCode.readLetters(settings)
	for key in Tables.SETTINGS:
		setLetters(key, letters.get(key, ""))
	slotIDs = SettingsCode.readSlots(settings)
	presenceMenu.select(int(settings.contains("y")))
	Storage.PLAYERS_request(slotIDs.map(func(id): return int(id)))
	checkByKey[LobbyClass.MAP_ID_KEY].text = "" if map == "*" else map
	checkByKey[LobbyClass.DATA_MOD_ID_KEY].text = mod if mod.is_valid_int() else ""	# can be * or ?
	refreshCode()
	checkCodeLabel.text = currentCode	# even if only the text was edited

func addSlot() -> void:
	slotIDs += [""]
	onSettingsChanged()

# the last one unless the slot itself asks for it
func removeSlot(index := -1) -> void:
	var ids := slotIDs
	ids.pop_at(index)
	slotIDs = ids
	onSettingsChanged()

# takes an empty slot if there is one. Only AI can be there several times
func addPlayer(player: CorePlayerClass) -> void:
	var id := "0" if player.isAI else str(player.id)
	if not player.isAI and id in slotIDs:
		return
	if not "" in slotIDs:
		slotIDs += [""]
	var index := slotIDs.find("")
	if index >= 0:	# all 8 can be taken
		presencePlayersList.get_child(index).enter(id)

func changeVictoryConditions(victory:String, condition:int = 0):
	var conditions := realByKey[LobbyClass.VICTORY_CONDITION_KEY] as Control
	var enabled := victory == "Time Limit" or victory == "Score"

	if enabled:
		setText(conditions, Tables.LOBBY_CONDITIONS_TABLE.get("%s:%d" % [victory, condition], condition))
	else:
		setText(conditions, "-")

	setRealGreyed(conditions, not enabled)

func fillRealElements(lobby: LobbyClass) -> void:
	var letters := SettingsCode.readLetters(lobby.code.get_slice("+", 0))
	for key in Tables.SETTINGS:
		var letter: String = letters.get(key, "")
		if realByKey[key] is CheckBox:
			realByKey[key].button_pressed = letter == "B"
		else:
			setText(realByKey[key], Tables.SETTINGS[key][1].values()[SettingsCode.toPosition(letter)] if letter else "-")

	setText(realByKey[LobbyClass.VICTORY_KEY], lobby.victory)
	changeVictoryConditions(lobby.victory, lobby.victoryCondition)
	setText(realByKey[LobbyClass.MAP_ID_KEY], lobby.map)
	setText(realByKey[LobbyClass.DATA_MOD_ID_KEY], lobby.dataModName)
	setTooltip(realByKey[LobbyClass.DATA_MOD_ID_KEY], lobby.dataModID)

	applyLobbyModeConstraints(lobby)

func refreshLobby():
	var lobby:LobbyClass = Storage.OPENED_LOBBY

	if not lobby:
		return

	lobby.loadInternalDetails()
	populateCheckLobby(lobby)
	fillRealElements(lobby)
	refreshCode()

func populateCheckLobby(lobby: LobbyClass):
	lobbyLabelCheck.text = lobby.title
	realPlayersList.changePlayersInSlots()
	realPlayersList.refreshAllNames()
	realPlayersList.showRealTeams()

func onModOpenInput(event: InputEvent) -> void:
	if not Storage.OPENED_LOBBY:
		return
	if (event is InputEventMouseButton and event.is_pressed()):
		var mod_id := Storage.OPENED_LOBBY.dataModID
		if mod_id == 0:
			return

		OS.shell_open(Global.URL_MODS + str(mod_id))

func resetSettings():
	teamingMenu.select(0)
	setChecks("")

# without the players, otherwise only this lobby would fit
func copyLobby():
	var lobby := Storage.OPENED_LOBBY
	if lobby and lobby.code:
		setChecks(lobby.code.get_slice("+", 0).get_slice("x", 0), lobby.map, lobby.code.get_slice("\n", 1))

func onCodeInserted(new_text: String) -> void:
	var code := new_text.strip_edges()
	var previous := currentCode
	loadCode(code)
	if currentCode != code:	# a part of it was not understood
		loadCode(previous)
		checkCodeLabel.clear()
		status.changeStatus("Unknown code", 1)

func loadCode(code: String) -> void:
	var halves := code.split("+", true, 1)
	var texts := (Marshalls.base64_to_utf8(halves[1]) if halves.size() > 1 else "") + "\n"
	setChecks(halves[0], texts.get_slice("\n", 0), texts.get_slice("\n", 1))
