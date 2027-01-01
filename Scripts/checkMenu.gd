extends OptionButton

# A dropdown with checkboxes, filled from Tables.SETTINGS by the name of the node. "-" unticks everything

@onready var popup: PopupMenu = get_popup()

var values: Dictionary	# all the values of the setting

# keys of the values that are in the list, the removed ones get unticked
var listed: Array:
	set(value):
		if value == listed:
			return
		listed = value
		clear()
		add_item("-", 0)
		for key in listed:
			add_item(values[key], values.keys().find(key) + 1)
		for i in item_count:
			popup.set_item_as_checkable(i, true)
		letters = letters

# the ticked values as they are in the code: A is the value with id 1, nothing = any
var letters := "":
	set(value):
		letters = ""
		var names := PackedStringArray()
		for i in range(1, item_count):
			var letter := SettingsCode.toLetter(get_item_id(i) - 1)
			popup.set_item_checked(i, letter in value)
			if popup.is_item_checked(i):
				letters += letter
				names.append(get_item_text(i))
		popup.set_item_checked(0, letters == "")
		text = ", ".join(names) if letters else "-"

func _ready() -> void:
	allow_reselect = true	# the last ticked value has to be clickable again
	popup.hide_on_checkable_item_selection = false
	for setting in Tables.SETTINGS.values():
		if setting[0] == name:
			values = setting[1]
	listed = values.keys()
	item_selected.connect(_on_item_selected)

# the button itself allows only one checked item, so all are set again
func _on_item_selected(index: int) -> void:
	var letter := SettingsCode.toLetter(get_item_id(index) - 1)
	if index == 0:
		letters = ""
	elif letter in letters:
		letters = letters.replace(letter, "")
	else:
		letters += letter
