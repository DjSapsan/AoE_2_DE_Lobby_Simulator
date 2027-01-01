extends Node

signal playersChanged(ids: Array)	# loaded from the disk or from the server
signal playersFailed(reason: String)

const PLAYERS_PATH := "user://players.dat"
const PLAYERS_EXPIRE_SEC := 30 * 24 * 3600
const GONE_TIMEOUT := 120.0	# seconds a lobby that left the open list may take to show up as ongoing

var PLAYERS: Dictionary = {}
var pendingPlayers: Dictionary = {}	# ids of the players that are being loaded

var LOBBIES: Dictionary = {}	# open lobbies
var SPECS: Dictionary = {}	# ongoing matches
var GONE: Dictionary = {}	# lobbies that left the open list, until their match shows up as ongoing or they expire

var OPENED_LOBBY: LobbyClass

var savePlayers := true
var loadThread := Thread.new()

func _ready():
	addAIPlayers()
	loadThread.start.call_deferred(PLAYERS_load)	# after the main scene is ready

func _exit_tree():
	PLAYERS_onLoaded()	# closed while still loading
	if savePlayers:
		PLAYERS_save()

# the opened lobby keeps its object even after it was dropped
func LOBBIES_find(id: int) -> LobbyClass:
	var lobby: LobbyClass = LOBBIES.get(id, GONE.get(id))
	if not lobby and OPENED_LOBBY and OPENED_LOBBY.id == id:
		lobby = OPENED_LOBBY
	return lobby

#from the fresh data, may have duplicates
func LOBBIES_add(source: Array, steamIDs: Dictionary):
	var id: int
	var lobby: LobbyClass
	for s in source:
		id = int(s.id)
		if SPECS.has(id):	# already started
			continue

		lobby = LOBBIES_find(id)
		if lobby and not lobby.isOngoging:
			lobby.setSource(s)
		else:
			lobby = LobbyClass.new(s)
		GONE.erase(id)
		LOBBIES[id] = lobby
		lobby.steam_id = steamIDs.get(id, "")
		lobby.fresh = true

# lobbies missing from the last refresh wait in GONE for their match to show up as ongoing
func LOBBIES_sweep():
	var now := Time.get_unix_time_from_system()
	var lobby: LobbyClass
	for id in LOBBIES.keys():
		lobby = LOBBIES[id]
		if lobby.fresh:
			continue
		LOBBIES.erase(id)
		if lobby.isObservable:	# others never show up as ongoing
			lobby.goneTime = now
			GONE[id] = lobby

# the source always has all ongoing matches. Known ones stay as they are (only finished
# ones are removed), new ones are added, open lobbies that started become ongoing.
func SPECS_refresh(source: Dictionary):
	var id: int
	var lobby: LobbyClass
	for key in source:
		id = int(key)
		lobby = SPECS.get(id)
		if lobby:
			if lobby.loadingLevel < 3:
				lobby.sourceCache = source[key]	# the next loading levels take the newest data
			continue
		lobby = LOBBIES_find(id)
		if lobby:
			LOBBIES.erase(id)
			GONE.erase(id)
			lobby.setSpecSource(source[key])
		else:
			lobby = LobbyClass.new(source[key], true)
		SPECS[id] = lobby
	for spec_id in SPECS.keys():
		if not source.has(str(spec_id)):
			SPECS.erase(spec_id)
	var expired := Time.get_unix_time_from_system() - GONE_TIMEOUT
	for gone_id in GONE.keys():
		if GONE[gone_id].goneTime < expired:
			GONE.erase(gone_id)

func PLAYERS_save():
	var file := FileAccess.open_compressed(PLAYERS_PATH, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file:
		file.store_var(PLAYERS, true)

# runs in loadThread
func PLAYERS_load() -> Dictionary:
	var file := FileAccess.open_compressed(PLAYERS_PATH, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var saved = file.get_var(true) if file else null
	if not saved is Dictionary:
		saved = {}
	PLAYERS_onLoaded.call_deferred()
	playersChanged.emit.call_deferred(saved.keys())
	return saved

# players that are already in use keep their objects and take the saved Elo
func PLAYERS_onLoaded():
	if not loadThread.is_started():
		return
	var saved: Dictionary = loadThread.wait_to_finish()
	var player: CorePlayerClass
	var old: CorePlayerClass
	for id in PLAYERS:
		player = PLAYERS[id]
		old = saved.get(id)
		if old and player.isEloOutdated():
			player.stat = old.stat
			player.notRanked = old.notRanked
			player.lastTimeElo = maxf(player.lastTimeElo, old.lastTimeElo)
	saved.merge(PLAYERS, true)
	PLAYERS = saved

func PLAYERS_removeExpired():
	var expired := Time.get_unix_time_from_system() - PLAYERS_EXPIRE_SEC
	for id in PLAYERS.keys():
		if PLAYERS[id].lastTimeElo < expired and not PLAYERS[id].isAI:
			PLAYERS.erase(id)

# Adds new players from the data, updates the outdated ones
func PLAYERS_add(source: Array):
	var player: CorePlayerClass
	for p in source:
		player = PLAYERS_addOne(p)
		if player.isEloOutdated():
			player.setSource(p)

# the only way to get players from the server, asks for the unknown and the outdated ones
func PLAYERS_request(ids: Array):
	ids = ids.filter(func(id): return id > 0 and not pendingPlayers.has(id) and (not PLAYERS.has(id) or PLAYERS[id].isEloOutdated()))
	if ids.is_empty():
		return
	for id in ids:
		pendingPlayers[id] = true
	var answer: Dictionary = await AoeApi.getPlayers(ids)
	for id in ids:
		pendingPlayers.erase(id)
	if answer.error:
		playersFailed.emit(answer.error)
		return
	PLAYERS_add(answer.players)
	for id in ids:	# unranked players have no stats, but they were checked too
		var player: CorePlayerClass = PLAYERS.get(id)
		if player:
			player.lastTimeElo = Time.get_unix_time_from_system()
			for stat in answer.stats.get(id, []):
				player.updateElo(stat)
	playersChanged.emit(answer.players.map(func(p): return int(p.profile_id)))
	if savePlayers and not loadThread.is_started():	# the editor's stop button kills the app without the saving on exit
		PLAYERS_save()

# Returns the player, adds it if it's new
func PLAYERS_addOne(p) -> CorePlayerClass:
	var player: CorePlayerClass = PLAYERS.get(int(p.profile_id))
	if not player:
		player = CorePlayerClass.new(p)
		PLAYERS[player.id] = player
	elif player.isEloOutdated():
		player.restartExpiration()
	return player

# Move this to a separate utility script if needed for more lists
func LIST_findInIndex(search: String, list: Dictionary) -> LobbyClass:
	search = search.to_lower()
	for id in list:
		var lobby = list[id] as LobbyClass
		if lobby.index.contains(search):
			return lobby
	return null

func addAIPlayers():
	#var AIs: Dictionary
	var ai = {
	"profile_id" : -1,
	"alias" : "AI",
	"country" : "AI",
	}
	var new = Storage.PLAYERS_addOne(ai)
	new.isAI = true
