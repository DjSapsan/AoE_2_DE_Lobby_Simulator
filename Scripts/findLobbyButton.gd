extends MenuButton

@onready var api = %AoeApi
@onready var specFeed = %SpecFeed
@onready var specSwitch = %LobbyOrSpec

@onready var searchField: LineEdit = %SearchField
@onready var browser = %Browser
@onready var status = %Status
@onready var lobbyTab: PanelContainer = %Lobby
@onready var lobbyTabCheck: PanelContainer = %Check
@onready var tabs_node: TabContainer = %TabsNode
@onready var popup: PopupMenu = get_popup()

static var regex_lobby: RegEx

const TAB_LOBBY := 1
const TAB_CHECK := 2
const TAB_BROWSE := 0
const RELOAD_ICON := preload("res://img/icons8-reload-64.png")
const DEFAULT_ICON := preload("res://img/icons8-search-64.png")
const MAX_PAGES := 50	# in case the server never sends an empty page

var isAutorefresh: bool = false:
	set(value):
		isAutorefresh = value
		popup.set_item_checked(0, value)
		icon = RELOAD_ICON if value else DEFAULT_ICON
		autorefresh_time = 0.0
		set_process(value)
var autorefresh_time := 0.0

func _ready() -> void:
	regex_lobby = RegEx.new()
	regex_lobby.compile("^(\\d{9,}|aoe2de://[01]/\\d+)$")

	popup.id_pressed.connect(_on_popup_id_pressed)
	onLeftClick()
	set_process(false)
	removeExpiredWhenIdle()

func removeExpiredWhenIdle():
	await get_tree().create_timer(10.0).timeout
	while isBusy():
		await get_tree().create_timer(1.0).timeout
	Storage.PLAYERS_removeExpired()

func isBusy() -> bool:
	return disabled or not lobbyTab.eloPending.is_empty() or browser.is_processing() or specFeed.isLoading() or Storage.loadThread.is_started()

func _on_popup_id_pressed(_id:int) -> void:
	isAutorefresh = !isAutorefresh

static func find_cases(s: String) -> String:
	if s.length() == 0:
		return "empty"
	if regex_lobby.search(s) != null:
		return "lobby_id"
	return "general"

func requestLobbies():
	showStatus("Loading lobbies...")
	for lobby in Storage.LOBBIES.values():
		lobby.fresh = false

	for page in MAX_PAGES:
		var answer: Dictionary = await api.getLobbies(page)
		if answer.error:
			showStatus("Error loading lobbies: " + answer.error, 1)
			return
		if answer.lobbies.is_empty():
			break
		Storage.PLAYERS_add(answer.players)
		Storage.LOBBIES_add(answer.lobbies, answer.steamIDs)
		browser.refreshItems()

	Storage.LOBBIES_sweep()
	browser.refreshItems()
	if not Storage.GONE.is_empty():
		specSwitch.requestSpecs()	# lobbies that left may have started
	showStatus(str(Storage.LOBBIES.size()) + " lobbies loaded")

# the download runs in both modes, the status shows only in the lobbies mode
func showStatus(txt: String, code: int = 0):
	if Global.ACTIVE_BROWSER_ID == 0:
		status.changeStatus(txt, code)

func downloadAllLobbies():
	await requestLobbies()

func refreshActiveTab() -> void:
	if tabs_node.current_tab == TAB_CHECK:
		lobbyTabCheck.refreshLobby()
	elif tabs_node.current_tab == TAB_LOBBY:
		lobbyTab.refreshLobby()
		lobbyTabCheck.refreshLobby()

func openLobby(justRefresh: bool = true):
	var txt = searchField.text

	if justRefresh or (Storage.OPENED_LOBBY and txt.is_empty()):
		refreshActiveTab()
		return

	var list: Dictionary = Storage.SPECS if Global.ACTIVE_BROWSER_ID == 1 else Storage.LOBBIES
	var lobby
	match find_cases(txt):
		"general":
			lobby = Storage.LIST_findInIndex(txt, list)
		"lobby_id":
			var id = int(Global.GetDigits(txt))
			lobby = list.get(id)
		_:
			return

	if lobby == null:
		status.changeStatus("No lobby found")
		return

	lobbyTab.openSelectedLobby(lobby)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton

		if mb.button_index == MOUSE_BUTTON_RIGHT:
			show_popup()
			accept_event()
			return

		if mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			onLeftClick()
			return


func onLeftClick() -> void:
	
	if disabled:
		return

	# ongoing matches refresh by themselves, the button only jumps to one
	if Global.ACTIVE_BROWSER_ID == 1:
		if tabs_node.current_tab == TAB_BROWSE:
			specSwitch.requestSpecs()
			return
	else:
		disabled = true
		await downloadAllLobbies()
		disabled = false

	openLobby(tabs_node.current_tab == TAB_BROWSE)
	if tabs_node.current_tab > TAB_BROWSE:
		searchField.text = ""
		searchField.text_changed.emit("")	# setting the text doesn't emit it, the tabs keep their own copy

func _process(delta: float) -> void:
	autorefresh_time += delta
	if autorefresh_time >= 10.0 and Global.ACTIVE_BROWSER_ID == 0:
		autorefresh_time = 0.0
		onLeftClick()

# hotkey
func _unhandled_input(event):
	if event.is_action_pressed("StartSearch"):
		onLeftClick()
