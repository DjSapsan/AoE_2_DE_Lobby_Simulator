extends Node

# HTTP requests to the game's API and GitHub. Only returns data: the UI and the storage are up to the caller.
# Every answer has "error", empty on success.

const TIMEOUT := 15.0
const LOBBIES_PER_PAGE := 100
const ELO_CODES := [0, 3, 6]	# unknown players only: 200 with just {"result":{"code":3,"message":"UNREGISTERED_PROFILE_NAME"}} or code 6

var regexSteamID := RegEx.create_from_string(r'"id":(\d+),"steamlobbyid":(\d*)')

# data is the parsed answer, text the raw one
func fetch(url: String) -> Dictionary:
	# one node per request: a busy HTTPRequest refuses a new one
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT	# no use_threads: a silent server would block closing the app
	add_child(request)
	if request.request(url) != OK:
		request.queue_free()
		return {"error": "no connection"}
	var raw: Array = await request.request_completed
	request.queue_free()

	if raw[0] == HTTPRequest.RESULT_TIMEOUT:
		return {"error": "timed out"}
	if raw[0] != HTTPRequest.RESULT_SUCCESS:
		return {"error": "no connection"}
	if raw[1] != 200:
		return {"error": "HTTP %d" % raw[1]}
	var text: String = raw[3].get_string_from_utf8()
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {"error": "unreadable answer"}
	return {"error": "", "data": json.data, "text": text}

# the game's API reports its own errors with HTTP 200
func fetchGame(url: String, okCodes: Array) -> Dictionary:
	var answer := await fetch(url)
	if answer.error:
		return answer
	var result = answer.data.get("result")
	if not result is Dictionary or not result.has("code"):
		return {"error": "unreadable answer"}
	if not int(result.code) in okCodes:
		return {"error": "code %d" % int(result.code)}
	return answer

# lobbies are empty after the last page
func getLobbies(page: int) -> Dictionary:
	var answer := await fetchGame("%s/community/advertisement/findAdvertisements?title=age2&start=%d" % [Global.URL_AOE_API, page * LOBBIES_PER_PAGE], [0])
	if answer.error:
		return answer
	if not answer.data.has("matches"):
		return {"error": "unreadable answer"}
	return {
		"error": "",
		"lobbies": answer.data.matches,
		"players": answer.data.get("avatars", []),
		"steamIDs": extractSteamIDs(answer.text),
	}

# only Linux opens lobbies through Steam. The JSON parser would round these ids
func extractSteamIDs(text: String) -> Dictionary:
	var steamIDs := {}
	if Global.OStype != "Linux/BSD":
		return steamIDs
	var pos := 0
	while true:
		var m := regexSteamID.search(text, pos)
		if m == null:
			break
		steamIDs[int(m.get_string(1))] = m.get_string(2)
		pos = m.get_end(0) + 1000	# advance for next match
	return steamIDs

# stats: player id -> Array of leaderboard stats. Unranked players are missing there
func getPlayers(ids: Array) -> Dictionary:
	var answer := await fetchGame(Global.URL_HALF_ELO + "[%s]" % ",".join(ids.map(str)), ELO_CODES)
	if answer.error:
		return answer
	var players := []
	var playerIDs := {}
	for group in answer.data.get("statGroups", []):
		players.append(group.members[0])
		playerIDs[int(group.id)] = int(group.members[0].profile_id)
	var stats := {}
	for stat in answer.data.get("leaderboardStats", []):
		var id = playerIDs.get(int(stat.statgroup_id))
		if id != null:
			stats.get_or_add(id, []).append(stat)
	return {"error": "", "players": players, "stats": stats}

func getLatestVersion() -> Dictionary:
	var answer := await fetch(Global.URL_API_Updates)
	if answer.error:
		return answer
	return {"error": "", "version": str(answer.data.get("tag_name", ""))}
