class_name SettingsCode

# The code is "5A28HKx199325x0x+texts": setting 5 has its 1st value, setting 28 its 8th or 11th (see Tables.SETTINGS),
# each x is a slot with the id of a player, 0 = AI, nothing = anyone. With y one of the given players is enough.
# The texts are the map and the mod id in two lines, * for any. Settings that are not in the code can be anything.
# The check tab keeps the texts in base64, a lobby as they are

static var settingRegex := RegEx.create_from_string("(\\d+)([A-Z]+)")
static var slotRegex := RegEx.create_from_string("[xy](\\d*)")

static func toLetter(position: int) -> String:
	return char(65 + position)

static func toPosition(letter: String) -> int:
	return letter.unicode_at(0) - 65

# "5A28HK" -> {5: "A", 28: "HK"}
static func readLetters(settings: String) -> Dictionary:
	var letters := {}
	for part in settingRegex.search_all(settings):
		letters[int(part.get_string(1))] = part.get_string(2)
	return letters

# ["199325", "0", ""] -> "x199325x0x"
static func encodeSlots(ids: Array, isAll := true) -> String:
	return "".join(ids.map(func(id): return ("x" if isAll else "y") + str(id)))

static func readSlots(settings: String) -> Array:
	return slotRegex.search_all(settings).map(func(slot): return slot.get_string(1))

# the part of the code for the map and the mod id
static func encodeTexts(map: String, mod: String) -> String:
	if map == "" and mod == "":
		return ""
	return "+" + Marshalls.utf8_to_base64("%s\n%s" % [map if map else "*", mod if mod else "*"])

# One pattern for the whole code of a lobby: "28HK" becomes "setting 28 is H or K",
# the settings in between can be anything
static func toPattern(code: String) -> RegEx:
	var halves := code.split("+", true, 1)
	var letters := readLetters(halves[0])
	var pattern := "^" + rejectConditions(letters.get(LobbyClass.VICTORY_CONDITION_KEY, "")) + requireSlots(halves[0])
	letters.erase(LobbyClass.VICTORY_CONDITION_KEY)
	for key in letters:
		pattern += "[^+]*(?<!\\d)%d[%s]" % [key, letters[key]]
	if halves.size() > 1:
		var texts := Marshalls.base64_to_utf8(halves[1]).replace(" ", "")
		pattern += "[^+]*\\+(?i)\\Q" + texts.replace("*", "\\E.*\\Q") + "\\E$"
	return RegEx.create_from_string(pattern)

# Conditions matter only for their own victory: a ticked time limit rejects the other time limits,
# but not the lobbies with a score or without any conditions
static func rejectConditions(ticked: String) -> String:
	var victories := Tables.LOBBY_CONDITIONS_TABLE.keys().map(func(key): return key.get_slice(":", 0))
	var limited := []
	for letter in ticked:
		limited.append(victories[toPosition(letter)])
	var rejected := ""
	for i in victories.size():
		if victories[i] in limited and not toLetter(i) in ticked:
			rejected += toLetter(i)
	return "(?![^+]*(?<!\\d)%d[%s])" % [LobbyClass.VICTORY_CONDITION_KEY, rejected] if rejected else ""

# All: as many players as slots and everyone given is there. Any: one of the given is there
static func requireSlots(settings: String) -> String:
	var slots := readSlots(settings)
	var given := slots.filter(func(id): return id != "")
	if settings.contains("y"):
		return "(?=[^+]*x(?:%s)(?!\\d))" % "|".join(given) if given else ""
	var pattern := "(?=[^x+]*(?:x\\d+){%d}\\+)" % slots.size() if slots else ""
	for id in given:
		pattern += "(?=(?:[^+]*x%s(?!\\d)){%d})" % [id, given.count(id)]	# AI can be there several times
	return pattern
