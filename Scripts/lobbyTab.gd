extends Node

#@onready var b_smurfs: CheckBox = %B_Smurfs
@onready var tabsNode = %TabsNode
@onready var lobbyPlayersList := %LobbyPlayersList
@onready var checkTab: PanelContainer = %Check

@onready var balanceButton = %BalanceButton
@onready var map_and_mode: Label = %MapAndMode
@onready var lobbyLabel: Label = %LobbyLabel
@onready var main = get_node("/root/Control")
@onready var api = %AoeApi
@onready var status = %Status

var eloPending: Dictionary = {}	# ids of the players whose Elo is being loaded

func _ready():
	Storage.playersLoaded.connect(on_players_loaded)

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

	if lobby.loadingLevel > 2:
		lobby.loadInternalDetails()

	lobbyLabel.text = ">%s< " % lobby.title
	map_and_mode.text = "%s (%s)" % [lobby.map, lobby.gameModeName]

	lobbyPlayersList.changePlayersInSlots()

	requestElo(lobby.slots)

	#b_smurfs.reset(lobby.isCheckSmurfs)
	lobbyPlayersList.refreshAllOtherInfo()
	lobbyPlayersList.refreshAllElo()
	#lobbyPlayersList.refreshAllSmurfs()

func requestElo(players: Array):
	var requested := players.filter(func(p): return p and not p.isAI and p.isEloOutdated() and not eloPending.has(p.id))
	if requested.is_empty():
		return
	var ids := requested.map(func(p): return p.id)
	for id in ids:
		eloPending[id] = true
	var answer: Dictionary = await api.getElo(ids)
	for id in ids:
		eloPending.erase(id)
	if answer.error:
		status.changeStatus("Error loading Elo: " + answer.error, 1)
		return
	for p in requested:	# unranked players have no stats, but they were checked too
		p.lastTimeElo = Time.get_unix_time_from_system()
		for stat in answer.stats.get(p.id, []):
			p.updateElo(stat)
	if not answer.stats.is_empty():
		on_elo_updated()

# a lobby opened before the saved players were loaded
func on_players_loaded():
	if Storage.OPENED_LOBBY:
		on_elo_updated()

func on_elo_updated():
	lobbyPlayersList.refreshAllElo()
	balanceButton.startBalancing()

#func on_smurfs_updated():
	#lobbyPlayersList.refreshAllSmurfs()
