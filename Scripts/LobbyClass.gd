class_name LobbyClass

# players keys
const CIV_KEY := "1"	# missing in some lobbies
const COLOR_KEY := "0"
const TEAM_KEY := "Team"

# lobby option keys that need special care, all settings are in Tables.SETTINGS
const GAME_TYPE_KEY := 5
const MAP_ID_KEY := 10
const MAP_RMS_KEY := 11
const SCENARIO_NAME_KEY := 38
const DATA_MOD_ID_KEY := 59
const DATA_MOD_NAME_KEY := 63
const VICTORY_CONDITION_KEY := 80
const VICTORY_KEY := 81
const HIDDEN_KEY := 85
# not in the game's options
const VISIBLE_KEY := 202
const OBSERVER_DELAY_KEY := 203
const OBSERVABLE_KEY := 204
const SERVER_KEY := 205

# aoe2lobby numbers these differently than the game, their values are matched by name
const SPEC_NAMED := ["mode", "size", "ai_difficulty", "resources", "speed", "reveal_map", "starting_age", "ending_age", "victory", "server"]

# aoe2lobby's value tables, as it sends them
static var specSchema: Dictionary = {}
# field -> {aoe2lobby's value: the game's value}, made once for each schema
static var specValues: Dictionary = {}

var id: int
var steam_id: String
var title: String = ""
var password: bool = false
var maxPlayers: int = 8

var startgametime: int
var fresh: bool = false
var goneTime: float	# when the lobby left the open list

var gameModeName: String
var map: String = "-"
var isScenario: bool:
	get:
		return gameModeName.ends_with("Scenario")	# aoe2lobby calls it "Custom Scenario"
var victory: String = "-"
var victoryCondition: int

# all the settings, see SettingsCode
var code: String = ""

var isObservable: bool = true
var dataModName: String = "AoE2 DE"
var dataModID: int
var isModded: bool = false

var totalPlayers: int = 1
var playerIDs: Array	# of everyone in the slots, 0 = AI
var isHideCivs: bool = false

var slots: Array [CorePlayerClass] = [null,null,null,null,null,null,null,null]
var teams: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]
var realTeams: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]
var civs: Array[int] = [65537, 65537, 65537, 65537, 65537, 65537, 65537, 65537]
var colors: Array[int] = [4294967295, 4294967295, 4294967295, 4294967295, 4294967295, 4294967295, 4294967295, 4294967295]
#var ready:  Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]
#var openedSlots: Array[bool] = [true, true, true, true, true, true, true, true]

# 0 - not checking, 1 = loading, 2 = done
var isCheckSmurfs := 0
var isOngoging := false

var index: String = ""	#text index for searching

#only temporarely to load the details iteratively
var sourceCache

var associatedNode: Control

# three levels of loading:
# 1 = listed and ready to join
# 2 = everything for the list, searching and filtering
# 3 = the players are in their slots, only for the opened lobby

var loadingLevel := 0

func _init(source, isSpec := false):
	if isSpec:
		id = int(source.matchid)
		setSpecSource(source)
	else:
		id = int(source.id)
		setSource(source)

# level 1 of loading, also refreshes a known lobby
func setSource(source: Dictionary):
	sourceCache = source
	isModded = false	# the options set it again
	dataModName = "AoE2 DE"
	title = source.description
	maxPlayers = source.maxplayers
	password = source.passwordprotected
	if index == "":	# a refreshed lobby stays as it was until the details are loaded again
		index = str(id) + title.to_lower()
	loadingLevel = 1

# level 1 for an ongoing match (aoe2lobby), also turns an open lobby into an ongoing one.
# Only the values the source provides override the old ones.
func setSpecSource(source: Dictionary):
	isOngoging = true
	sourceCache = source
	startgametime = int(source.start_time)
	if source.steam_lobbyid:
		steam_id = source.steam_lobbyid
	if source.password != null:
		password = source.password
	if source.data_mod:
		dataModName = source.data_mod
		isModded = true
	title = ("👁 🌟 " if isModded else "👁 ") + source.description
	if source.mode != null:
		gameModeName = specName("mode", int(source.mode), gameModeName)
	if source.scenario:
		map = source.scenario.trim_suffix(".aoe2scenario")
	elif source.custom_map:
		map = source.custom_map.trim_suffix(".rms")
	elif int(source.get("mapid", 0)) < 0:	# maps missing in aoe2lobby's table come as their game id
		map = Tables.MAPS_TABLE.get(-int(source.mapid), source.map_name)
	else:
		map = source.get("map_name", map)	# missing if the match came without settings
	# slots_taken/slots_total skip AI and are sometimes 0, so the slots are counted
	index = str(id) + title.to_lower() + map.to_lower()
	playerIDs = []
	for slot in source.slots.values():
		if slot.status == 2 or slot.status == 3:	# AI or player
			playerIDs.append(int(slot.profileid) if slot.status == 3 else 0)
			if slot.get("name"):
				index += slot.name.to_lower()
	totalPlayers = playerIDs.size()
	maxPlayers = maxi(int(source.slots_total), totalPlayers)
	loadingLevel = 1

#level 2 of loading - for the list, searching and filtering
func loadDetails():
	loadingLevel = 2	# goes first, unreadable data must not be retried every frame
	if isOngoging:
		loadSpecSettings()
		return
	# matchmembers skips AI, so the filled slots are taken, AI has -1 there
	playerIDs = parseSlots().filter(func(slot): return not isSlotEmpty(slot)).map(func(slot): return maxi(int(slot["profileInfo.id"]), 0))
	totalPlayers = playerIDs.size()
	loadSettings(parseOptionBytes(decode_options(sourceCache.options)))
	index = str(id) + sourceCache.description.to_lower() + map.to_lower()
	var player: CorePlayerClass
	for member in sourceCache.matchmembers:
		player = Storage.PLAYERS.get(int(member.profile_id))
		if player:
			index += player.alias.to_lower()

func loadSettings(options: Dictionary):
	var settings := {}
	for key in Tables.SETTINGS:
		if options.has(key):
			settings[key] = 1 if options[key] == "y" else int(options[key])
	isObservable = sourceCache.isobservable > 0
	settings[OBSERVABLE_KEY] = int(isObservable)
	settings[VISIBLE_KEY] = int(sourceCache.visible > 0)
	settings[OBSERVER_DELAY_KEY] = int(sourceCache.observerdelay)
	settings[SERVER_KEY] = sourceCache.relayserver_region

	gameModeName = Tables.GAME_TYPE_TABLE.get(settings.get(GAME_TYPE_KEY), "?")
	victory = Tables.LOBBY_VICTORY_TABLE.get(settings.get(VICTORY_KEY), "-")
	victoryCondition = settings.get(VICTORY_CONDITION_KEY, 0)
	isHideCivs = settings.get(HIDDEN_KEY) == 1

	map = Tables.MAPS_TABLE.get(int(options.get(MAP_ID_KEY, "")), "?")
	if options.get(SCENARIO_NAME_KEY, "") != "":	# an empty name comes with usual maps too
		map = options[SCENARIO_NAME_KEY].trim_suffix(".aoe2scenario")
	elif map == "?" and options.get(MAP_RMS_KEY, "") != "":	# so does an unused custom map
		map = options[MAP_RMS_KEY].left(-4)

	dataModID = int(options.get(DATA_MOD_ID_KEY, ""))
	dataModName = options.get(DATA_MOD_NAME_KEY, dataModName)
	if dataModID != 0 and not isModded:	# only applies on the first load
		isModded = true
		title = "🌟 " + title
	makeCode(settings)

func loadSpecSettings():
	if sourceCache.mode == null and code != "":
		return	# some matches come without settings, the open lobby's ones stay
	var settings := {VISIBLE_KEY: 1}
	var field: String
	for key in Tables.SETTINGS:
		field = Tables.SETTINGS[key][2]
		if sourceCache.get(field) != null:
			settings[key] = int(sourceCache[field])
			if specValues.has(field):
				settings[key] = specValues[field].get(settings[key])
	if sourceCache.observer_delay != null:
		settings[OBSERVER_DELAY_KEY] = int(sourceCache.observer_delay * 60)	# minutes in aoe2lobby
	if sourceCache.victory != null:
		victory = specName("victory", int(sourceCache.victory), victory)
	if sourceCache.victory_threshold != null:
		victoryCondition = int(sourceCache.victory_threshold)
	makeCode(settings)

# The code is the only form in which a lobby keeps its settings, the check tab shows, copies and filters by it
func makeCode(settings: Dictionary):
	var position: int
	settings[VICTORY_CONDITION_KEY] = "%s:%d" % [victory, victoryCondition]
	code = ""
	for key in Tables.SETTINGS:
		if isScenario and key in Tables.SCENARIO_HIDDEN:
			continue
		position = Tables.SETTINGS[key][1].keys().find(settings.get(key))
		if position >= 0:
			code += str(key) + SettingsCode.toLetter(position)
	# ongoing matches come only with the name of the mod
	code += SettingsCode.encodeSlots(playerIDs) + "+%s\n%s" % [map.replace(" ", ""), "?" if isModded and dataModID == 0 else str(dataModID)]

# lobbies without details fit anything
func fits(pattern: RegEx) -> bool:
	return code == "" or pattern.search(code) != null

#level 3 of loading - only when opening the lobby
func loadInternalDetails():
	if loadingLevel < 2 or not sourceCache:	# browseList loads level 2 first
		return
	if isOngoging:
		putSpecPlayersInSlots(sourceCache.slots)
	else:
		putPlayersInSlotsWithInfo(parseSlots())
	loadingLevel = 3
	sourceCache = null

# aoe2lobby slots are "s1".."s8"; status 2 = AI, 3 = player, others are open/closed.
# Civs are not hidden: they are revealed once the game runs.
func putSpecPlayersInSlots(source: Dictionary):
	var s: Dictionary
	var pos: int
	var t: int
	slots.fill(null)
	civs.fill(65537)
	totalPlayers = 0
	for key in source:
		s = source[key]
		pos = int(key.substr(1)) - 1
		if pos < 0 or pos > 7 or (s.status != 2 and s.status != 3):
			continue
		totalPlayers += 1
		slots[pos] = Storage.PLAYERS[-1] if s.status == 2 else getSpecPlayer(s)
		civs[pos] = int(s.civilization)
		colors[pos] = int(s.color) if s.color != null else 4294967295
		t = int(s.team) - 1 if s.team != null else 5	# aoe2lobby: 1 = no team, 2-5 = teams 1-4
		realTeams[pos] = t if t >= 0 and t < 5 else 5
		teams[pos] = realTeams[pos]

func getSpecPlayer(s: Dictionary) -> CorePlayerClass:
	var country = s.get("country")
	return Storage.PLAYERS_addOne({
		"profile_id": int(s.profileid),
		"alias": s.name if s.get("name") else str(int(s.profileid)),
		"country": country if country and country.length() == 2 else "NO",
	})

static func setSpecSchema(schema: Dictionary):
	if is_same(schema, specSchema):
		return
	specSchema = schema
	specValues.clear()
	for setting in Tables.SETTINGS.values():
		if not setting[2] in SPEC_NAMED:
			continue
		var values := {}
		for number in schema.get(setting[2], {}):
			for value in setting[1]:
				if shortName(setting[1][value]) == shortName(schema[setting[2]][number]):
					values[int(number)] = value
		specValues[setting[2]] = values

# "Huge [240]" and aoe2lobby's "Huge", "Scenario" and its "Custom Scenario" are the same
static func shortName(text: String) -> String:
	return text.get_slice(" (", 0).get_slice(" [", 0).trim_prefix("Custom ")

static func specName(table: String, value: int, missing := "") -> String:
	return specSchema.get(table, {}).get(str(value), missing)

func civName(slot: int) -> String:
	var civ := civs[slot]
	if isOngoging:
		if civ >= 0:
			return specName("civilization", civ, Tables.CIVS_TABLE.get(civ, "other"))
		civ = -civ - 1	# civs missing in aoe2lobby's table come negative and off by one: -63 is the game's 62
	return Tables.CIVS_TABLE.get(civ, "other")

func decode_options(input: String) -> PackedByteArray:
	var decoded: PackedByteArray = Marshalls.base64_to_raw(input)
	var unzipped: PackedByteArray = decoded.decompress(16384, FileAccess.COMPRESSION_DEFLATE)

	# unzipped is a UTF-8 string that contains base64 text (your `txt`)
	var txt := unzipped.get_string_from_utf8().replace('"', '')

	# this becomes the binary stream with [u32len][ascii "k:v"]...
	var bin := Marshalls.base64_to_raw(txt)
	return bin

# Function to decode options (as already implemented)
func decode_slots(input: String) -> String:
	var decoded: PackedByteArray = Marshalls.base64_to_raw(input)
	var unzipped: PackedByteArray = decoded.decompress(16384, 1)
	return unzipped.get_string_from_ascii()

func parseSlots() -> Array:
	return JSON.parse_string("["+decode_slots(sourceCache.slotinfo)+"]")[1]

func isSlotEmpty(slot: Dictionary) -> bool:
	return slot.metaData == "IkFBPT0i" or slot.metaData == ""

# Function to parse slot information and assign players to slots
func putPlayersInSlotsWithInfo(slotinfo: Array):
	var position := 0
	var profile_id := 0
	var player : CorePlayerClass
	var meta: Dictionary
	totalPlayers = 0
	for slot in slotinfo:
		profile_id = int(slot["profileInfo.id"])  # Extract profile ID

		if isSlotEmpty(slot):
			slots[position] = null
		#elif slot.metaData == null:
			#slots[position] = null
			##openedSlots[position] = true
		else:
			totalPlayers += 1
			if Storage.PLAYERS.has(profile_id):
				player = Storage.PLAYERS[profile_id]
				meta = decodeMetaData(slot["metaData"])

				slots[position] = player
				#ready[position] = int(slot["isReady"])

				if meta.size() > 0:
					if isHideCivs:
						civs[position] = -2
					else:
						civs[position] = int(meta.get(CIV_KEY, -1))	# -1 = unknown
					colors[position] = int(meta.get(COLOR_KEY, 4294967295))
					var t: String = meta.get(TEAM_KEY, "")
					var t_int: int = 0
					if t == "":
						realTeams[position] = 5
					else:
						t_int = int(t)-1
						if t_int >= 0 and t_int < 5:
							realTeams[position] = t_int
						else:
							realTeams[position] = 5
			else:
				slots[position] = null
				#print("warning! Got data but no player in the list ", profile_id)

		position = position + 1

func decodeMetaData(data) -> Dictionary:
	#if title == "test":
		#pass
	var decodedOne := Marshalls.base64_to_raw(data)
	var txt := decodedOne.get_string_from_utf8().replace('"', '')
	var decodedTwo := Marshalls.base64_to_raw(txt)

	var printable_array := PackedByteArray()

	for i in range(5, decodedTwo.size()):
		var byte := decodedTwo[i]
		if byte >= 32 and byte <= 126:  # ASCII printable range
			printable_array.append(byte)
		else:
			printable_array.append(9)  # tab

	var printable_string := printable_array.get_string_from_ascii()
	var parts := printable_string.split("\t", false)	# each key is followed by its value
	var result := {}
	for i in range(1, parts.size(), 2):
		result[parts[i - 1]] = parts[i]
	return result

func join() -> void:
	var url: String = ""
	if Global.OStype == "Windows":
		url = getRegularURL()
	elif Global.OStype == "Linux/BSD":
		url = getSteamURL()
	if url != "":
		OS.shell_open(url)

func getRegularURL() -> String:
	var type:int = 0
	if isOngoging:
		type = 1
	return "aoe2de://%d/%d" % [type, id]

# joinlobby always joins, spectating needs the aoe2de:// link
func getSteamURL() -> String:
	if isOngoging:
		return getRegularURL()
	return "steam://joinlobby/813780/" + steam_id
	
func _read_u32_le(data: PackedByteArray, offset: int) -> int:
	# little-endian: b0 + (b1<<8) + (b2<<16) + (b3<<24)
	return int(data[offset]) \
		| (int(data[offset + 1]) << 8) \
		| (int(data[offset + 2]) << 16) \
		| (int(data[offset + 3]) << 24)

# static var debug_baseline_by_lobby: Dictionary = {}

# the game's key -> raw value
func parseOptionBytes(data: PackedByteArray) -> Dictionary:
	# var debugStringK = ""
	# var debugStringV = ""
	#if title == "test":
		#pass
		
	var options := {}
	var i := 1

	while i + 4 <= data.size():
		var n := _read_u32_le(data, i)
		i += 4

		if n <= 0:
			continue
		if i + n > data.size():
			break  # truncated/corrupt or wrong endianness

		var s := data.slice(i, i + n).get_string_from_utf8()
		i += n

		var sep := s.find(":")
		if sep == -1:
			continue

		var key := int(s.substr(0, sep))
		var val_str := s.substr(sep + 1)
		
		# debugStringK += "%d, " % [key]
		# debugStringV += val_str + ", "

		options[key] = val_str
		
	# if id==457229479:
	# 	pass
	#if title == "test":
		#pass		
		#print("\nParsed options: ")
		#print("\n",debugStringK)
		#print("\n",debugStringV)
	# 	var debug_key := str(id)
	# 	var expected_debug: String = str(debug_baseline_by_lobby.get(debug_key, ""))
	# 	if expected_debug != "" and debugStringV != expected_debug:
	# 		var parsed_keys := debugStringK.split(",", false)
	# 		var parsed_values := debugStringV.split(",", false)
	# 		var expected_values := expected_debug.split(",", false)
	# 		var j := 0
	# 		for parsed_entry in parsed_values:
	# 			if j >= parsed_keys.size() or j >= expected_values.size():
	# 				break
	# 			var key_str := parsed_keys[j].strip_edges()
	# 			var parsed_value := parsed_entry.strip_edges()
	# 			var expected_value := expected_values[j].strip_edges()
	# 			if parsed_value != expected_value and key_str != "":
	# 				print("[%s] %s -> %s" % [key_str, parsed_value, expected_value])
	# 			j += 1
	# 	debug_baseline_by_lobby[debug_key] = debugStringV
	# 	#print("\nParsed options: ")
	# 	#print("\n",debugStringK)
	# 	#print("\n",debugStringV)

	return options
