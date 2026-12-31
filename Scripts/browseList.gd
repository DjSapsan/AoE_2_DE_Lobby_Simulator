extends ScrollContainer

const lobbyItemScene: PackedScene = preload("res://scenes/lobbyItem.tscn")
const BROWSER_ROW_ALPHA_SHADER: Shader = preload("res://styles/browse_item_alpha_stripe.gdshader")

const SHADER_PARAM_ROW_HEIGHT := "row_height_px"
const SHADER_PARAM_VIEWPORT_HEIGHT := "viewport_height_px"
const SHADER_PARAM_SCROLL_OFFSET := "scroll_offset_px"

@onready var searchField: LineEdit = %SearchField
@onready var findButton = %FindButton

@onready var lobbiesListNode = $LobbiesListNode
@onready var specListNode = $SpecListNode
@onready var passwordHeader = $"../BrowseHeaders/BrowseFilterPassword"
@onready var timeHeader = $"../BrowseHeaders/BrowseFilterTime"

var toContinue := false
var stripeMaterial: ShaderMaterial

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

func clearAllLobbiesItems():
	for l in lobbiesListNode.get_children():
		l.queue_free()

func getLobbiesItems():
	return lobbiesListNode.get_children()

# makes the items match the storage and starts loading the details.
# Spectate items are made only while the spectate list is shown.
func refreshItems():
	syncItems(lobbiesListNode, Storage.LOBBIES)	# goes first, started lobbies drop their old items
	if specListNode.visible:
		syncItems(specListNode, Storage.SPECS)
	set_process(true)

func syncItems(list: Control, lobbies: Dictionary):
	var added := false
	for lobbyItem in list.get_children():
		if lobbies.get(lobbyItem.associatedLobby.id) != lobbyItem.associatedLobby:
			lobbyItem.free()
	for lobby in lobbies.values():
		if not lobby.associatedNode:
			addItem(lobby, list)
			added = true
	if added:
		applySort()

func addItem(lobby: LobbyClass, list: Control):
	var lobbyItem := lobbyItemScene.instantiate()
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

#braindead solution to load details over several frames
func _process(_delta: float) -> void:
	var openedLobby: LobbyClass = Storage.OPENED_LOBBY
	var refreshOpenedLobby := false
	var refreshBrowseList := false
	toContinue = false
	for list in [Storage.LOBBIES, Storage.SPECS]:
		for lobby: LobbyClass in list.values():
			if lobby.loadingLevel == 1:
				lobby.loadBasicDetails()
				toContinue = true
			elif lobby.loadingLevel == 2:
				lobby.loadAllDetails()
				if openedLobby and lobby == openedLobby:
					refreshOpenedLobby = true
			else:
				continue
			# ongoing matches get every listed value in level 1
			if lobby.associatedNode and not lobby.isOngoging:
				lobby.associatedNode.refreshUI()
				refreshBrowseList = true
	if refreshOpenedLobby and Storage.OPENED_LOBBY == openedLobby:
		findButton.refreshActiveTab()
	if refreshBrowseList:
		applySort()
	set_process(toContinue)
