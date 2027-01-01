extends Node

#@onready var b_smurfs: CheckBox = %B_Smurfs
@onready var tabsNode = %TabsNode
@onready var lobbyPlayersList := %LobbyPlayersList
@onready var checkTab: PanelContainer = %Check

@onready var balanceButton = %BalanceButton
@onready var map_and_mode: Label = %MapAndMode
@onready var lobbyLabel: Label = %LobbyLabel
@onready var main = get_node("/root/Control")
@onready var status = %Status

func _ready():
	Storage.playersChanged.connect(on_players_changed)
	Storage.playersFailed.connect(on_players_failed)

func closeCurrentLobby():
	lobbyLabel.text = "no lobby"
	main.removeTeamDisplay()
	lobbyPlayersList.reset()

# set before switching the tab, the tab change refreshes the opened lobby
func openSelectedLobby(selected):
	if Storage.OPENED_LOBBY != selected:
		closeCurrentLobby()
		Storage.OPENED_LOBBY = selected
	if tabsNode.current_tab == 0:
		tabsNode.current_tab = 1
	else:
		refreshLobby()
		checkTab.refreshLobby()

func refreshLobby():
	if Storage.OPENED_LOBBY and (tabsNode.current_tab > 0):
		populateLobby()
		balanceButton.startBalancing()

func populateLobby():
	var lobby = Storage.OPENED_LOBBY
	if not lobby:
		return

	lobby.loadInternalDetails()

	lobbyLabel.text = ">%s< " % lobby.title
	map_and_mode.text = "%s (%s)" % [lobby.map, lobby.gameModeName]

	lobbyPlayersList.changePlayersInSlots()

	Storage.PLAYERS_request(lobby.slots.filter(func(p): return p).map(func(p): return p.id))

	#b_smurfs.reset(lobby.isCheckSmurfs)
	lobbyPlayersList.refreshAllOtherInfo()
	lobbyPlayersList.refreshAllElo()
	#lobbyPlayersList.refreshAllSmurfs()

func on_players_changed(ids: Array):
	var lobby := Storage.OPENED_LOBBY
	if lobby and lobby.slots.any(func(p): return p and p.id in ids):
		lobbyPlayersList.refreshAllElo()
		balanceButton.startBalancing()

func on_players_failed(reason: String):
	status.changeStatus("Error loading players: " + reason, 1)

#func on_smurfs_updated():
	#lobbyPlayersList.refreshAllSmurfs()
