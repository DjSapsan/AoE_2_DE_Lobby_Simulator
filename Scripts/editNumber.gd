extends LineEdit

func _on_text_changed(new_text: String):
	var digits := ""
	for c in new_text:
		if c >= "0" and c <= "9":
			digits += c
	if digits != new_text:
		text = digits
		set_caret_column(text.length())
