extends ScrollContainer

const lobbyItemScene: PackedScene = preload("res://scenes/lobbyItem.tscn")
const BROWSER_ROW_ALPHA_SHADER: Shader = preload("res://styles/browse_item_alpha_stripe.gdshader")

const SHADER_PARAM_ROW_HEIGHT := "row_height_px"
const SHADER_PARAM_VIEWPORT_HEIGHT := "viewport_height_px"
const SHADER_PARAM_SCROLL_OFFSET := "scroll_offset_px"

const LOADING_USEC := 8000	# how long the details and the items may load in each frame

@onready var searchField: LineEdit = %SearchField
@onready var findButton = %FindButton

@onready var lobbiesListNode = $LobbiesListNode
@onready var specListNode = $SpecListNode
@onready var passwordHeader = $"../BrowseHeaders/BrowseFilterPassword"
@onready var timeHeader = $"../BrowseHeaders/BrowseFilterTime"

var stripeMaterial: ShaderMaterial
var waiting = null	# lobbies that still need an item, the last one goes first. null = not collected yet

func _ready() -> void:
	set_process(false)
	_setupBrowserStripeShader()

	var v_scroll_bar := get_v_scroll_bar()
	if v_scroll_bar:
		v_scroll_bar.use_parent_material = false	# the row stripes shader would fade it out
		v_scroll_bar.value_changed.connect(_on_scroll_value_changed)

	resized.connect(_on_browser_resized)

	var clock := Timer.new()
	clock.timeout.connect(refreshSpecTimes)
	add_child(clock)
	clock.start(1.0)

	searchField.onBrowseHeaderAction(timeHeader)	# ongoing matches sort by start, newest first, by default

# drops the items of the lobbies that are gone, the new ones are made in _process
func refreshItems():
	dropItems(lobbiesListNode, Storage.LOBBIES)
	dropItems(specListNode, Storage.SPECS)
	waiting = null
	set_process(true)

func dropItems(list: Control, lobbies: Dictionary):
	for lobbyItem in list.get_children():
		if lobbies.get(lobbyItem.associatedLobby.id) != lobbyItem.associatedLobby:
			lobbyItem.free()

func addItem(lobby: LobbyClass, list: Control):
	var lobbyItem := lobbyItemScene.instantiate()
	lobbyItem.visible = searchField.filterLobby(lobby)
	list.add_child(lobbyItem)
	lobbyItem.associatedLobby = lobby
	lobby.associatedNode = lobbyItem
	lobbyItem.refreshUI()

func showSpecs(isSpec: bool):
	lobbiesListNode.visible = not isSpec
	specListNode.visible = isSpec
	passwordHeader.visible = not isSpec
	timeHeader.visible = isSpec
	refreshItems()
	applySort()

func refreshSpecTimes():
	if not specListNode.is_visible_in_tree():
		return
	var now := int(Time.get_unix_time_from_system())
	for lobbyItem in specListNode.get_children():
		lobbyItem.refreshTime(now)

func applyFilter():
	searchField.applyFilter()

func applySort():
	searchField.applySort()

func _setupBrowserStripeShader() -> void:
	stripeMaterial = ShaderMaterial.new()
	stripeMaterial.shader = BROWSER_ROW_ALPHA_SHADER
	material = stripeMaterial
	_updateStripeShaderUniforms()
	queue_redraw()

func _updateStripeShaderUniforms() -> void:
	if stripeMaterial == null:
		return

	stripeMaterial.set_shader_parameter(SHADER_PARAM_VIEWPORT_HEIGHT, size.y)
	stripeMaterial.set_shader_parameter(SHADER_PARAM_SCROLL_OFFSET, float(scroll_vertical))
	queue_redraw()

func _on_scroll_value_changed(_value: float) -> void:
	_updateStripeShaderUniforms()

func _on_browser_resized() -> void:
	_updateStripeShaderUniforms()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE, true)

# Everything loads over several frames. The lobbies are listed first and get their details later,
# but the settings filter needs the details of all of them before it shows any
func _process(_delta: float) -> void:
	var deadline := Time.get_ticks_usec() + LOADING_USEC
	var steps := [loadDetails, addItems] if searchField.settingsFilter else [addItems, loadDetails]
	for step in steps:
		if not step.call(deadline):
			return
	set_process(false)
	applySort()

# returns whether all are loaded
func loadDetails(deadline: int) -> bool:
	for list in [Storage.LOBBIES, Storage.SPECS]:
		for lobby: LobbyClass in list.values():
			if lobby.loadingLevel != 1:
				continue
			if Time.get_ticks_usec() > deadline:
				return false
			lobby.loadDetails()
			if lobby.associatedNode:
				if not lobby.isOngoging:	# ongoing matches get every listed value in level 1
					lobby.associatedNode.refreshUI()
				lobby.associatedNode.visible = searchField.filterLobby(lobby)
			if lobby == Storage.OPENED_LOBBY:
				findButton.refreshActiveTab()
	return true

# only for the shown list and the lobbies that pass the settings filter, returns whether all are made.
# They are made in the sorted order, so the top of the list is there at once
func addItems(deadline: int) -> bool:
	var isSpec: bool = specListNode.visible
	if waiting == null:
		var lobbies := Storage.SPECS if isSpec else Storage.LOBBIES
		waiting = lobbies.values().filter(func(lobby): return not lobby.associatedNode and searchField.fitsSettings(lobby))
		if searchField.isSorting():
			waiting.sort_custom(searchField.comesFirst)
		waiting.reverse()
	while waiting:
		if Time.get_ticks_usec() > deadline:
			return false
		addItem(waiting.pop_back(), specListNode if isSpec else lobbiesListNode)
	return true
