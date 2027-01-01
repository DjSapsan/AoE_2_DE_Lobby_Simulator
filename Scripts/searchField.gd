extends LineEdit

const SORT_NONE := 0
const SORT_DESC := -1
const SORT_ASC := 1

@onready var finder = %FindButton
@onready var browser = %Browser
@onready var tabsNode = %TabsNode
@onready var browseHeaders = %BrowseHeaders

var lowerTextCache: String = ""
var currentHeader: Control

var sortButtonActive: Button
var sortDirection: int = SORT_NONE
var hidePasswords := false:
	set(value):
		hidePasswords = value
		browser.passwordHeader.text = "X" if value else ""
		applyFilter()

# made from the code of the check tab, null = show all
var settingsFilter: RegEx:
	set(value):
		settingsFilter = value
		applyFilter()

# [header name, direction], the form in which the config keeps it
var sorting: Array:
	get:
		return [String(currentHeader.name), sortDirection]
	set(value):
		setSorting(browseHeaders.get_node(value[0]), value[1])

# other tabs use the field to jump to a lobby, the filter keeps the browse text
func _on_search_field_text_changed(_new_text: String):
	if tabsNode.current_tab != 0:
		return
	lowerTextCache = _new_text.to_lower()
	browser.applyFilter()

# the password column is replaced by the time while spectating
func filterLobby(lobby: LobbyClass) -> bool:
	if hidePasswords and lobby.password and not lobby.isOngoging:
		return false
	if settingsFilter and not lobby.fits(settingsFilter):
		return false
	return lowerTextCache == "" or lobby.index.contains(lowerTextCache)

func addArrowToTitle(label_text: String) -> String:
	if sortDirection == SORT_NONE:
		return label_text
	elif sortDirection == SORT_DESC:
		return "↓" + label_text
	elif sortDirection == SORT_ASC:
		return "↑" + label_text
	return label_text

func removeArrowsFromTitle(label_text: String) -> String:
	return label_text.trim_prefix("↓").trim_prefix("↑")

func getNextSortDirection(current_direction: int) -> int:
	match current_direction:
		SORT_DESC:
			return SORT_ASC
		SORT_ASC:
			return SORT_NONE
		_:
			return SORT_DESC

func onBrowseHeaderAction(header: Control):
	if header.name == "BrowseFilterPassword":
		hidePasswords = !hidePasswords
		return

	setSorting(header, getNextSortDirection(sortDirection) if header == currentHeader else SORT_DESC)

func setSorting(header: Control, direction: int):
	if currentHeader:
		currentHeader.text = removeArrowsFromTitle(currentHeader.text)
	currentHeader = header
	sortDirection = direction
	header.text = addArrowToTitle(header.text)
	applySort()

func applySort():
	# a hidden header (time in the lobbies mode) doesn't sort
	if not currentHeader or not currentHeader.visible or sortDirection == SORT_NONE:
		applyFilter()
		return

	var active_browser = Global.ACTIVE_BROWSER
	var newOrder = active_browser.get_children()

	match String(currentHeader.name):
		"BrowseFilterTitles":
			newOrder.sort_custom(func(a, b): return sortByTitle(a, b, sortDirection))
		"BrowseFilterPlayers":
			newOrder.sort_custom(func(a, b): return sortByPlayers(a, b, sortDirection))
		"BrowseFilterType":
			newOrder.sort_custom(func(a, b): return sortByType(a, b, sortDirection))
		"BrowseFilterMap":
			newOrder.sort_custom(func(a, b): return sortByMap(a, b, sortDirection))
		"BrowseFilterTime":
			newOrder.sort_custom(func(a, b): return sortByTime(a, b, sortDirection))

	for i in newOrder.size():
		active_browser.move_child(newOrder[i], i)

	applyFilter()

static func sortByTitle(a, b, direction: int) -> bool:
	return direction * (a.associatedLobby.title.casecmp_to(b.associatedLobby.title)) < 0

static func sortByPlayers(a, b, direction: int) -> bool:
	return direction * (a.associatedLobby.totalPlayers - b.associatedLobby.totalPlayers) < 0

static func sortByType(a, b, direction: int) -> bool:
	return direction * (a.associatedLobby.gameModeName.casecmp_to(b.associatedLobby.gameModeName)) < 0

static func sortByMap(a, b, direction: int) -> bool:
	return direction * (str(a.associatedLobby.map).casecmp_to(str(b.associatedLobby.map))) < 0

# by start time, so the order stays right while the shown times tick
static func sortByTime(a, b, direction: int) -> bool:
	return direction * (a.associatedLobby.startgametime - b.associatedLobby.startgametime) < 0

func applyFilter():
	var active_browser = Global.ACTIVE_BROWSER
	if not active_browser:
		return

	for lItem in active_browser.get_children():
		lItem.visible = filterLobby(lItem.associatedLobby)
