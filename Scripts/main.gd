extends Control

@onready var BalanceDisplay = %BalanceDisplay
@onready var updateButton = $MainContainer/Sections/TopElements/UpdateButton

var cmd:String
#aoe2de://0/307853820

func _ready():
	%SettingsPanel.loadConfig()
	checkUpdates()

func removeTeamDisplay():
	for node in BalanceDisplay.get_children():
		node.queue_free()

func _extract_version_parts(version_text: String) -> PackedInt32Array:
	var version_regex := RegEx.new()
	version_regex.compile("\\d+(?:\\.\\d+)*")
	var match := version_regex.search(version_text)
	if match == null:
		return PackedInt32Array()

	var version_parts := PackedInt32Array()
	for segment in match.get_string(0).split("."):
		version_parts.append(int(segment))
	return version_parts

func _is_remote_version_newer(remote_tag: String, local_version_text: String) -> bool:
	var remote_parts := _extract_version_parts(remote_tag)
	var local_parts := _extract_version_parts(local_version_text)
	if remote_parts.is_empty() or local_parts.is_empty():
		return false

	var max_size := maxi(remote_parts.size(), local_parts.size())
	for i in range(max_size):
		var remote_part := remote_parts[i] if i < remote_parts.size() else 0
		var local_part := local_parts[i] if i < local_parts.size() else 0
		if remote_part > local_part:
			return true
		if remote_part < local_part:
			return false
	return false

func checkUpdates():
	var answer: Dictionary = await %AoeApi.getLatestVersion()
	if not answer.error and _is_remote_version_newer(answer.version, Global.VERSION):
		updateButton.visible = true


func _on_update_button_pressed():
	updateButton.visible = false
	OS.shell_open(Global.URL_UPDATE)
	pass # Replace with function body.
